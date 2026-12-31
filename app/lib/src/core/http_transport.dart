import 'package:http/http.dart' as http;

import 'models.dart';

/// HTTP 响应投影：transport 可注入，测试用假响应无需真实网络。
class KoreResponse {
  final int statusCode;
  final String body;
  final Map<String, String> headers;
  final List<String> setCookies;

  KoreResponse({
    required this.statusCode,
    this.body = '',
    Map<String, String>? headers,
    List<String>? setCookies,
  }) : headers = headers ?? const <String, String>{},
       setCookies = setCookies != null
           ? List<String>.from(setCookies)
           : splitSetCookies(
               headers == null ? '' : (headers['set-cookie'] ?? ''),
             ) {
    if (this.setCookies.isEmpty && headers != null) {
      final combined = headers.entries
          .where((entry) => entry.key.toLowerCase() == 'set-cookie')
          .map((entry) => entry.value)
          .join(', ');
      this.setCookies.addAll(splitSetCookies(combined));
    }
  }

  String? header(String name) {
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == name.toLowerCase()) return entry.value;
    }
    return null;
  }

  int? get retryAfter => parseRetryAfter(header('Retry-After'));
}

/// 拆开可能合并成一句的多个 Set-Cookie，但不被 Expires 的逗号切开。
List<String> splitSetCookies(String raw) {
  if (raw.trim().isEmpty) return <String>[];
  return raw
      .split(RegExp(r',(?=\s*[A-Za-z0-9_.-]+=)'))
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();
}

int? parseRetryAfter(String? raw) {
  final value = raw?.trim();
  if (value == null || value.isEmpty) return null;
  return int.tryParse(value);
}

/// 解析一条 Set-Cookie，返回 (name, value, deleted)。
({String name, String value, bool deleted})? parseSetCookie(String raw) {
  final first = raw.split(';').first.trim();
  final eq = first.indexOf('=');
  if (eq <= 0) return null;
  final name = first.substring(0, eq).trim();
  final value = first.substring(eq + 1).trim();
  if (name.isEmpty) return null;
  final lower = raw.toLowerCase();
  final deleted = value.isEmpty || lower.contains('max-age=0');
  return (name: name, value: value, deleted: deleted);
}

/// 可注入 HTTP 传输层。每台服务器各持独立传输通道，绝不共享全局 cookie jar。
abstract class KoreTransport {
  Future<KoreResponse> send(
    String method,
    String url,
    Map<String, String> headers, [
    String? body,
  ]);
}

/// package:http 实现；超时与客户端可注入，便于单元测试控制。
class HttpTransport implements KoreTransport {
  static const int maxResponseBytes = 4 * 1024 * 1024;

  final http.Client _client;
  final Duration timeout;

  HttpTransport({
    http.Client? client,
    this.timeout = const Duration(seconds: 15),
  }) : _client = client ?? http.Client();

  @override
  Future<KoreResponse> send(
    String method,
    String url,
    Map<String, String> headers, [
    String? body,
  ]) async {
    // 禁止 http 自动重定向：避免 Cookie / X-Kore-CSRF 被转发到异源地址。
    final request = http.Request(method, Uri.parse(url))
      ..followRedirects = false;
    request.headers.addAll(headers);
    if (body != null) request.body = body;
    final streamed = await _client.send(request).timeout(timeout);
    return _readBounded(streamed);
  }

  /// 流式读取并按总字节上限 4 MiB 截断，避免异常大响应造成 OOM。
  Future<KoreResponse> _readBounded(http.StreamedResponse streamed) async {
    const tooLarge = KoreApiError(
      code: 'E_PROTOCOL',
      message: '服务器响应过大（超过 4 MiB 上限），请检查服务器状态或联系管理员',
      status: 0,
    );
    final headerLength = int.tryParse(
      streamed.headers['content-length'] ?? '',
    );
    final declared = streamed.contentLength;
    if ((declared != null && declared > maxResponseBytes) ||
        (headerLength != null && headerLength > maxResponseBytes)) {
      throw tooLarge;
    }
    final bytes = <int>[];
    var total = 0;
    await for (final chunk in streamed.stream) {
      total += chunk.length;
      if (total > maxResponseBytes) throw tooLarge;
      bytes.addAll(chunk);
    }
    final bounded = http.StreamedResponse(
      Stream<List<int>>.value(bytes),
      streamed.statusCode,
      headers: streamed.headers,
      contentLength: bytes.length,
      reasonPhrase: streamed.reasonPhrase,
      isRedirect: streamed.isRedirect,
      persistentConnection: streamed.persistentConnection,
    );
    final response = await http.Response.fromStream(bounded).timeout(timeout);
    return KoreResponse(
      statusCode: response.statusCode,
      body: response.body,
      headers: response.headers,
    );
  }
}
