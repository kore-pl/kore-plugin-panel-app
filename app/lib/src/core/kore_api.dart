import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'page_models.dart';

part 'kore_api_pages.dart';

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
    final request = http.Request(method, Uri.parse(url));
    request.headers.addAll(headers);
    if (body != null) request.body = body;
    final streamed = await _client.send(request).timeout(timeout);
    final response = await http.Response.fromStream(streamed).timeout(timeout);
    return KoreResponse(
      statusCode: response.statusCode,
      body: response.body,
      headers: response.headers,
    );
  }
}

/// 单台服务器的 API 客户端：cookie、CSRF、错误归一化与全部端点都在这里。
class KoreApi {
  static const String uiContract = 'panel.ui.v1';
  static const String currentVersion = '0.1.0';
  static const String cookieSession = 'kore_session';
  static const String cookieCsrf = 'kore_csrf';
  static const String csrfHeader = 'X-Kore-CSRF';

  final String baseUrl;
  final KoreTransport transport;
  final String appVersion;
  final Map<String, String> _cookies = {};

  KoreApi(
    String baseUrl, {
    KoreTransport? transport,
    ServerSession? session,
    this.appVersion = currentVersion,
  }) : baseUrl = normalizeBaseUrl(baseUrl),
       transport = transport ?? HttpTransport() {
    if (session != null) setSession(session);
  }

  String get origin => originOf(baseUrl);
  String? get sessionCookie => _cookies[cookieSession];
  String? get csrfCookie => _cookies[cookieCsrf];

  void setSession(ServerSession session) {
    if (session.origin != origin) {
      throw ArgumentError('会话 origin 与服务器不匹配，已拒绝跨服务器复用');
    }
    _cookies.clear();
    if (session.sessionCookie.isNotEmpty) {
      _cookies[cookieSession] = session.sessionCookie;
    }
    if (session.csrfCookie.isNotEmpty) {
      _cookies[cookieCsrf] = session.csrfCookie;
    }
  }

  void clearCookies() => _cookies.clear();

  /// 登录成功后导出会话快照；缺 cookie 时返回 null（不写半截会话）。
  ServerSession? sessionSnapshot(String username) {
    final sid = sessionCookie;
    final csrf = csrfCookie;
    if (sid == null || sid.isEmpty || csrf == null || csrf.isEmpty) return null;
    return ServerSession(
      origin: origin,
      sessionCookie: sid,
      csrfCookie: csrf,
      username: username,
      savedAtEpochSec: DateTime.now().millisecondsSinceEpoch ~/ 1000,
    );
  }

  String? _cookieHeader() => _cookies.isEmpty
      ? null
      : _cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');

  void _absorbCookies(KoreResponse response) {
    for (final raw in response.setCookies) {
      final parsed = parseSetCookie(raw);
      if (parsed == null) continue;
      if (parsed.deleted) {
        _cookies.remove(parsed.name);
      } else {
        _cookies[parsed.name] = parsed.value;
      }
    }
  }

  /// 统一请求入口：拼 URL、带 cookie 与写请求 CSRF、吸收 Set-Cookie、归一化错误。
  Future<dynamic> sendJson(
    String method,
    String path, {
    Object? body,
    bool csrf = true,
    bool authEndpoint = false,
  }) async {
    final headers = <String, String>{'Accept': 'application/json'};
    final cookie = _cookieHeader();
    if (cookie != null) headers['Cookie'] = cookie;
    if (csrf) {
      final token = _cookies[cookieCsrf];
      if (token != null && token.isNotEmpty) headers[csrfHeader] = token;
    }
    String? encoded;
    if (body != null) {
      // 显式声明 UTF-8，中文账号/口令才不会被 package:http 按 latin1 编码拒绝。
      headers['Content-Type'] = 'application/json; charset=utf-8';
      encoded = jsonEncode(body);
    }
    final url = '$baseUrl$path';
    late final KoreResponse response;
    try {
      response = await transport.send(method, url, headers, encoded);
    } on TimeoutException {
      throw const KoreApiError(
        code: 'E_TIMEOUT',
        message: '请求超时：服务器没有在限定时间内响应，请检查服务器负载或网络后重试',
        status: 0,
      );
    } on SocketException catch (error) {
      throw KoreApiError(
        code: 'E_NETWORK',
        message: '无法连接到服务器：$error。请确认地址正确、kore 正在运行，且本机可访问该地址。',
        status: 0,
      );
    } catch (error) {
      throw KoreApiError(
        code: 'E_NETWORK',
        message: '无法连接到服务器：$error。请检查网络或服务器地址后重试。',
        status: 0,
      );
    }
    _absorbCookies(response);
    final status = response.statusCode;
    if (status < 200 || status >= 300) {
      // 仅对业务接口 401 清本机 cookie；登录challenge的 401 不碰 cookie。
      if (status == 401 && !authEndpoint) _cookies.clear();
      throw _parseError(response);
    }
    final raw = response.body.trim();
    if (raw.isEmpty) return null;
    try {
      return jsonDecode(raw);
    } catch (error) {
      throw KoreApiError(
        code: 'E_PROTOCOL',
        message: '服务器返回了无法解析的响应（HTTP $status）：$error',
        status: status,
        detail: raw.length > 200 ? raw.substring(0, 200) : raw,
      );
    }
  }

  Future<dynamic> get(String path) => sendJson('GET', path);
  Future<dynamic> postJson(String path, [Object? body]) =>
      sendJson('POST', path, body: body ?? <String, dynamic>{});
  Future<dynamic> postEmpty(String path) => sendJson('POST', path, csrf: false);

  KoreApiError _parseError(KoreResponse response) {
    final status = response.statusCode;
    Map<String, dynamic> body = {};
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) body = decoded;
    } catch (_) {
      // 非 JSON 响应按状态码兜底，detail 保留原文便于排查。
    }
    final code = jsonText(body, 'code');
    final message = jsonText(body, 'message');
    return KoreApiError(
      code: code.isEmpty ? 'HTTP_$status' : code,
      message: message.isEmpty ? _fallback(status) : message,
      status: status,
      detail: detailText(body['detail']),
      hint: jsonText(body, 'hint'),
      retryAfter: response.retryAfter,
    );
  }

  static String _fallback(int status) {
    switch (status) {
      case 400:
        return '请求参数不正确，请检查后重试';
      case 401:
        return '未登录或会话已过期，请重新登录';
      case 403:
        return '没有权限执行该操作，请联系服务器管理员';
      case 404:
        return '接口不存在或资源已删除';
      case 408:
        return '请求超时，请稍后重试';
      case 428:
        return '需要先完成额外验证（验证码或两步验证）';
      case 429:
        return '操作太频繁，请稍后再试';
      default:
        if (status >= 500) return '服务器内部错误，请稍后重试或查看服务器日志';
        return '请求失败，请稍后重试';
    }
  }

  /// 取一张新验证码；失败返回可操作提示，不抛裸异常。
  Future<CaptchaChallenge?> captcha() async {
    try {
      final value = await get('/api/v1/auth/captcha');
      final body = asMap(value);
      return CaptchaChallenge(
        id: jsonText(body, 'captcha_id'),
        image: jsonText(body, 'image'),
        question: jsonText(body, 'text_question'),
        expiresIn: jsonInt(body, 'expires_in'),
      );
    } on KoreApiError {
      return null;
    }
  }

  /// 标准登录：把 200 / 428 / 401 / 429 映射为显式结果。
  Future<LoginResult> login(
    String username,
    String password, {
    String captchaId = '',
    String captchaAnswer = '',
    String otp = '',
  }) async {
    try {
      await sendJson(
        'POST',
        '/api/v1/auth/login',
        body: {
          'username': username,
          'password': password,
          'otp': otp,
          'captcha_id': captchaId,
          'captcha_answer': captchaAnswer,
        },
        csrf: false,
        authEndpoint: true,
      );
      return LoginResult.success(username: username);
    } on KoreApiError catch (error) {
      return _classifyLoginError(error);
    }
  }

  Future<LoginResult> _classifyLoginError(KoreApiError error) async {
    final message = error.userMessage;
    switch (error.code) {
      case 'E_CAPTCHA_REQUIRED':
        return _withCaptcha(LoginKind.captchaRequired, message);
      case 'E_CAPTCHA_INVALID':
        return _withCaptcha(LoginKind.captchaInvalid, message);
      case 'E_2FA_REQUIRED':
        return LoginResult.otpRequired(message);
      case 'E_2FA_INVALID':
        return LoginResult.otpInvalid(message);
    }
    if (error.status == 429) {
      return LoginResult.rateLimited(
        error.retryAfter == null ? message : '尝试太频繁：请 ${error.retryAfter} 秒后再试',
        error.retryAfter ?? 5,
      );
    }
    if (error.status == 401) {
      // kore 侧首次口令错误文案含「验证码」，此时应展开验证码挑战。
      if (message.contains('验证码')) {
        return _withCaptcha(LoginKind.captchaRequired, message);
      }
      return LoginResult.credentials(message);
    }
    return LoginResult.failed(message);
  }

  Future<LoginResult> _withCaptcha(LoginKind kind, String message) async {
    final challenge = await captcha();
    if (challenge == null || (challenge.id.isEmpty && !challenge.hasQuestion)) {
      return LoginResult.failed('$message；验证码加载失败，请检查网络后点「换一张」重试');
    }
    return LoginResult(kind: kind, message: message, captcha: challenge);
  }
}
