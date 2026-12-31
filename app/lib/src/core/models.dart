import 'unsupported_page.dart';

export 'unsupported_page.dart';

/// 服务器连接状态：每台服务器独立维护，互不波及。
enum ServerStatus { checking, online, needsLogin, offline, incompatible }

extension ServerStatusText on ServerStatus {
  String get label => switch (this) {
    ServerStatus.checking => '检测中',
    ServerStatus.online => '在线',
    ServerStatus.needsLogin => '需要登录',
    ServerStatus.offline => '离线',
    ServerStatus.incompatible => '版本不兼容',
  };
}

/// 把地址归一成完整 origin `scheme://host[:port]`，尾部不带 `/`。
/// 只接受 http(s) 根地址，不允许路径、账号口令、参数或片段；长度上限 512。
String normalizeBaseUrl(String raw) {
  final text = raw.trim();
  if (text.isEmpty) {
    throw const FormatException('请输入服务器地址，例如 http://127.0.0.1:8787');
  }
  if (text.length > 512) {
    throw const FormatException('服务器地址不能超过 512 个字符，请检查后重试');
  }
  Uri uri;
  try {
    uri = Uri.parse(text);
  } catch (_) {
    throw const FormatException('服务器地址格式不正确，请输入 http:// 或 https:// 开头的地址');
  }
  final scheme = uri.scheme.toLowerCase();
  if ((scheme != 'http' && scheme != 'https') ||
      !uri.hasAuthority ||
      uri.host.isEmpty) {
    throw const FormatException(
      '服务器地址必须以 http:// 或 https:// 开头并包含主机名，例如 http://127.0.0.1:8787',
    );
  }
  final path = uri.path.replaceAll(RegExp(r'/+$'), '');
  final host = uri.host.toLowerCase();
  if (host.contains('%') || host.codeUnits.any((code) => code > 0x7f)) {
    throw const FormatException('域名请使用 ASCII 或 punycode 形式（如 xn--…）');
  }
  if (uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      path.isNotEmpty) {
    throw const FormatException(
      '请填服务器根地址，如 https://kore.example.com，不要带路径、参数或账号口令',
    );
  }
  final port = uri.hasPort && uri.port != (scheme == 'https' ? 443 : 80)
      ? ':${uri.port}'
      : '';
  return '$scheme://${_hostText(host)}$port';
}

/// 会话分区键：按规范化 origin（scheme + host + port）隔离，绝不跨服务器复用。
String originOf(String baseUrl) {
  try {
    return normalizeBaseUrl(baseUrl);
  } on FormatException {
    return '';
  }
}

String _hostText(String host) => host.contains(':') ? '[$host]' : host;

/// 一台已保存的服务器。
class ServerConfig {
  final String id;
  final String label;
  final String baseUrl;

  const ServerConfig({
    required this.id,
    required this.label,
    required this.baseUrl,
  });

  String get origin => originOf(baseUrl);

  ServerConfig copyWith({String? label, String? baseUrl}) => ServerConfig(
    id: id,
    label: label ?? this.label,
    baseUrl: baseUrl ?? this.baseUrl,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'baseUrl': baseUrl,
  };

  factory ServerConfig.fromJson(Map<String, dynamic> json) => ServerConfig(
    id: json['id'] as String? ?? '',
    label: json['label'] as String? ?? '',
    baseUrl: json['baseUrl'] as String? ?? '',
  );

  static String? validateId(String raw) {
    final value = raw.trim();
    if (value.isEmpty || value.length > 32) {
      return '编号需为 1–32 位小写字母、数字或短横线';
    }
    if (!RegExp(r'^[a-z0-9]$').hasMatch(value) &&
        !RegExp(r'^[a-z0-9][a-z0-9-]*[a-z0-9]$').hasMatch(value)) {
      return '编号只能用小写字母、数字或中间的短横线';
    }
    return null;
  }

  static String? validateLabel(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return '请给这台服务器起个名字';
    if (value.length > 64) return '名称不能超过 64 个字符';
    return null;
  }

  static String? validateBaseUrl(String raw) {
    try {
      normalizeBaseUrl(raw);
      return null;
    } on FormatException catch (error) {
      return error.message;
    }
  }
}

/// 单台服务器的登录会话；只含 cookie 与显示用账号，不含口令或 OTP。
class ServerSession {
  final String origin;
  final String sessionCookie;
  final String csrfCookie;
  final String username;
  final int savedAtEpochSec;

  const ServerSession({
    required this.origin,
    required this.sessionCookie,
    required this.csrfCookie,
    required this.username,
    required this.savedAtEpochSec,
  });

  Map<String, dynamic> toJson() => {
    'origin': origin,
    'sessionCookie': sessionCookie,
    'csrfCookie': csrfCookie,
    'username': username,
    'savedAtEpochSec': savedAtEpochSec,
  };

  factory ServerSession.fromJson(Map<String, dynamic> json) => ServerSession(
    origin: json['origin'] as String? ?? '',
    sessionCookie: json['sessionCookie'] as String? ?? '',
    csrfCookie: json['csrfCookie'] as String? ?? '',
    username: json['username'] as String? ?? '',
    savedAtEpochSec: (json['savedAtEpochSec'] as num?)?.toInt() ?? 0,
  );
}

/// 图形验证码挑战（data:image/png;base64,... 与文本题备选）。
class CaptchaChallenge {
  final String id;
  final String image;
  final String question;
  final int expiresIn;

  const CaptchaChallenge({
    required this.id,
    required this.image,
    required this.question,
    required this.expiresIn,
  });

  bool get hasImage => image.startsWith('data:image/');
  bool get hasQuestion => question.trim().isNotEmpty;
}

enum LoginKind {
  success,
  captchaRequired,
  captchaInvalid,
  otpRequired,
  otpInvalid,
  rateLimited,
  credentials,
  failed,
}

/// 显式登录结果：每种挑战 / 限速 / 失败都带「怎么办」文案。
class LoginResult {
  final LoginKind kind;
  final String message;
  final CaptchaChallenge? captcha;
  final int retryAfter;

  const LoginResult({
    required this.kind,
    this.message = '',
    this.captcha,
    this.retryAfter = 0,
  });

  factory LoginResult.success({required String username}) =>
      LoginResult(kind: LoginKind.success, message: '已连接 $username');
  factory LoginResult.captchaRequired(
    String message,
    CaptchaChallenge captcha,
  ) => LoginResult(
    kind: LoginKind.captchaRequired,
    message: message,
    captcha: captcha,
  );
  factory LoginResult.captchaInvalid(
    String message,
    CaptchaChallenge captcha,
  ) => LoginResult(
    kind: LoginKind.captchaInvalid,
    message: message,
    captcha: captcha,
  );
  factory LoginResult.otpRequired(String message) =>
      LoginResult(kind: LoginKind.otpRequired, message: message);
  factory LoginResult.otpInvalid(String message) =>
      LoginResult(kind: LoginKind.otpInvalid, message: message);
  factory LoginResult.rateLimited(String message, int retryAfter) =>
      LoginResult(
        kind: LoginKind.rateLimited,
        message: message,
        retryAfter: retryAfter < 1 ? 5 : retryAfter,
      );
  factory LoginResult.credentials(String message) =>
      LoginResult(kind: LoginKind.credentials, message: message);
  factory LoginResult.failed(String message) =>
      LoginResult(kind: LoginKind.failed, message: message);

  bool get isSuccess => kind == LoginKind.success;
  bool get needsCaptcha =>
      kind == LoginKind.captchaRequired || kind == LoginKind.captchaInvalid;
  bool get needsOtp =>
      kind == LoginKind.otpRequired || kind == LoginKind.otpInvalid;
}

/// 归一化 API 错误：HTTP 状态、业务 code、提示与 Retry-After 都不丢。
class KoreApiError implements Exception {
  final String code;
  final String message;
  final int status;
  final String detail;
  final String hint;
  final int? retryAfter;

  const KoreApiError({
    required this.code,
    required this.message,
    required this.status,
    this.detail = '',
    this.hint = '',
    this.retryAfter,
  });

  bool get isUnauthorized => status == 401;
  bool get isNotFound => status == 404;

  String get userMessage => hint.isEmpty ? message : '$message（$hint）';

  @override
  String toString() => '$code($status): $message';
}

/// panel-app.manifest 的契约摘要。
class ManifestInfo {
  final String uiContract;
  final String minClientVersion;
  final List<String> pages;
  final List<UnsupportedPage> unsupported;
  final List<SupportedActivity> supportedActivities;
  final String tokensHash;
  final String messagesHash;
  final String subsetHash;

  const ManifestInfo({
    required this.uiContract,
    required this.minClientVersion,
    required this.pages,
    required this.unsupported,
    this.supportedActivities = const [],
    this.tokensHash = '',
    this.messagesHash = '',
    this.subsetHash = '',
  });

  factory ManifestInfo.fromJson(Map<String, dynamic> json) => ManifestInfo(
    uiContract: json['ui_contract'] as String? ?? '',
    minClientVersion: json['min_client_version'] as String? ?? '',
    pages:
        (json['pages'] as List<dynamic>?)
            ?.map(
              (e) => e is String
                  ? e
                  : (e is Map ? (e['id'] as String? ?? '') : ''),
            )
            .where((e) => e.isNotEmpty)
            .toList() ??
        const [],
    unsupported: asList(json['unsupported'])
        .map((e) => UnsupportedPage.fromJson(asMap(e)))
        .toList(),
    supportedActivities: asList(json['supported_activities'])
        .map((e) => SupportedActivity.fromJson(asMap(e)))
        .toList(),
    tokensHash: json['tokens_hash'] as String? ?? '',
    messagesHash: json['messages_hash'] as String? ?? '',
    subsetHash: json['subset_hash'] as String? ?? '',
  );
}

/// 单页快照：结果始终带 serverId，防止切换服务器后串台。
class PageSnapshot<T> {
  final String serverId;
  final String pageKey;
  final bool loading;
  final T? data;
  final String? error;
  final String? notice;

  const PageSnapshot({
    required this.serverId,
    required this.pageKey,
    this.loading = false,
    this.data,
    this.error,
    this.notice,
  });

  PageSnapshot<T> copyWith({
    bool? loading,
    T? data,
    String? error,
    String? notice,
    bool clearData = false,
    bool clearError = false,
    bool clearNotice = false,
  }) => PageSnapshot<T>(
    serverId: serverId,
    pageKey: pageKey,
    loading: loading ?? this.loading,
    data: clearData ? null : (data ?? this.data),
    error: clearError ? null : (error ?? this.error),
    notice: clearNotice ? null : (notice ?? this.notice),
  );
}

/// 一台服务器的运行态：状态、会话、契约与各页数据均按 id 分区。
class ServerRuntime {
  final String serverId;
  ServerStatus status;
  String? statusMessage;
  ServerSession? session;
  ManifestInfo? manifest;
  String? manifestError;
  final Map<String, PageSnapshot<dynamic>> pages = {};

  ServerRuntime({required this.serverId, this.status = ServerStatus.checking});

  void clearPages() => pages.clear();
}

/// 安全的 JSON 字符串字段读取。
String jsonText(Map<String, dynamic> json, String key) =>
    json[key] is String ? json[key] as String : '';

bool jsonBool(Map<String, dynamic> json, String key) => json[key] == true;

int jsonInt(Map<String, dynamic> json, String key) =>
    (json[key] as num?)?.toInt() ?? 0;

double jsonDouble(Map<String, dynamic> json, String key) =>
    (json[key] as num?)?.toDouble() ?? 0.0;

Map<String, dynamic> asMap(dynamic value) =>
    value is Map<String, dynamic> ? value : <String, dynamic>{};

List<dynamic> asList(dynamic value) =>
    value is List<dynamic> ? value : const [];
