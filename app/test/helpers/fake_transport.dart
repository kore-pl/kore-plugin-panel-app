import 'dart:convert';

import 'package:kore_app/src/core/kore_api.dart';

/// 一次被拦截的请求快照，用于断言 Cookie / CSRF 与请求体。
class CapturedRequest {
  final String method;
  final String url;
  final Map<String, String> headers;
  final String? body;

  const CapturedRequest(this.method, this.url, this.headers, [this.body]);

  String? header(String name) {
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == name.toLowerCase()) return entry.value;
    }
    return null;
  }

  String? get cookie => header('Cookie');
  String? get csrf => header('X-Kore-CSRF');

  Map<String, dynamic> get jsonBody {
    if (body == null || body!.isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(body!);
    return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
  }
}

typedef FakeHandler = KoreResponse Function(CapturedRequest request);

/// 可注入 transport：按 "METHOD url" 精确匹配，并记录全部调用。
class FakeTransport implements KoreTransport {
  final Map<String, FakeHandler> handlers;
  final List<CapturedRequest> calls = [];
  FakeHandler fallback;

  FakeTransport({Map<String, FakeHandler>? handlers, FakeHandler? fallback})
    : handlers = handlers ?? <String, FakeHandler>{},
      fallback =
          fallback ??
          ((request) =>
              jsonResponse(404, {'code': 'HTTP_404', 'message': '接口不存在'}));

  void on(String method, String url, FakeHandler handler) =>
      handlers['$method $url'] = handler;

  @override
  Future<KoreResponse> send(
    String method,
    String url,
    Map<String, String> headers, [
    String? body,
  ]) async {
    final request = CapturedRequest(
      method,
      url,
      Map.unmodifiable(headers),
      body,
    );
    calls.add(request);
    final handler = handlers['$method $url'] ?? fallback;
    return handler(request);
  }

  List<CapturedRequest> callsTo(String path) =>
      calls.where((item) => item.url.endsWith(path)).toList();
}

KoreResponse jsonResponse(
  int status,
  Object body, {
  List<String> setCookies = const [],
  Map<String, String>? headers,
}) => KoreResponse(
  statusCode: status,
  body: jsonEncode(body),
  headers: headers,
  setCookies: setCookies.isEmpty ? null : setCookies,
);

KoreResponse errorResponse(
  int status,
  String code,
  String message, {
  String hint = '',
  String? retryAfter,
}) => KoreResponse(
  statusCode: status,
  body: jsonEncode({'code': code, 'message': message, 'hint': hint}),
  headers: retryAfter == null ? null : {'Retry-After': retryAfter},
);

/// 标准成功登录响应：下发会话与 CSRF cookie。
KoreResponse loginOk({String sid = 'sid-1', String csrf = 'csrf-1'}) =>
    jsonResponse(
      200,
      {'authenticated': true, 'expires_at': '2027-01-01T00:00:00Z'},
      setCookies: [
        'kore_session=$sid; Path=/; HttpOnly; SameSite=Strict',
        'kore_csrf=$csrf; Path=/; SameSite=Strict',
      ],
    );

/// 给两台服务器提供完整 7 页与 panel-app.manifest 的假后端。
void installServerRoutes(
  FakeTransport transport,
  String baseUrl, {
  String sid = 'sid-1',
  String csrf = 'csrf-1',
  String version = '0.2.0',
  String uiContract = 'panel.ui.v1',
  String minClientVersion = '0.1.0',
  String tokensHash =
      '32dabe3a11f4c09e7221bfb5db028315f3c3c5aec32e377d385385197d675999',
  String messagesHash =
      'a494981625a1a97f49b6a5d3559796d4e636946a9568a1b0f745b63036fd7e22',
  String subsetHash =
      '4216c8862318677b4de8cc1fb5399c6a9adcaa4dc7b6ce611c4d27073b1b4ea0',
  bool panelAppInstalled = true,
  bool logsEnabled = true,
  bool monitorEnabled = true,
  bool requireCaptcha = false,
  bool requireOtp = false,
}) {
  final expectedCookie = 'kore_session=$sid; kore_csrf=$csrf';
  KoreResponse? guard(CapturedRequest request) {
    if (request.cookie != expectedCookie) {
      return errorResponse(401, 'E_UNAUTHORIZED', '会话无效');
    }
    return null;
  }

  transport.on('POST', '$baseUrl/api/v1/auth/login', (request) {
    final body = request.jsonBody;
    if (requireCaptcha &&
        (body['captcha_id'] != 'cap-1' || body['captcha_answer'] != '7')) {
      return errorResponse(428, 'E_CAPTCHA_REQUIRED', '需要先完成图形验证码');
    }
    if (requireOtp && body['otp'] != '123456') {
      return errorResponse(428, 'E_2FA_REQUIRED', '请输入认证器上的 6 位验证码');
    }
    return loginOk(sid: sid, csrf: csrf);
  });
  transport.on(
    'GET',
    '$baseUrl/api/v1/auth/captcha',
    (_) => jsonResponse(200, {
      'captcha_id': 'cap-1',
      'image': 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/3k0AAAAASUVORK5CYII=',
      'text_question': '',
      'expires_in': 120,
    }),
  );
  transport.on(
    'POST',
    '$baseUrl/api/v1/auth/logout',
    (_) => jsonResponse(
      200,
      {'authenticated': false},
      setCookies: ['kore_session=; Max-Age=0', 'kore_csrf=; Max-Age=0'],
    ),
  );
  transport.on(
    'GET',
    '$baseUrl/api/v1/auth/session',
    (request) =>
        guard(request) ??
        jsonResponse(200, {
          'authenticated': true,
          'expires_at': '2027-01-01T00:00:00Z',
        }),
  );
  transport.on(
    'GET',
    '$baseUrl/api/v1/system/info',
    (request) =>
        guard(request) ??
        jsonResponse(200, {
          'version': version,
          'os': 'Linux',
          'os_version': '6.8',
          'arch': 'x86_64',
          'kernel': '6.8.0',
          'delegation': true,
          'systemd': true,
          'selinux': 'disabled',
          'cgroup_mode': 'v2',
          'demotion': {'enabled': true},
          'supervisor': {'resident': 2, 'resident_max': 3},
          'warnings': [],
        }),
  );
  transport.on(
    'GET',
    '$baseUrl/api/v1/system/metrics',
    (request) =>
        guard(request) ??
        jsonResponse(200, {
          'cpu_pct': 12.5,
          'rss_kib': 204800,
          'disk_used_kib': 10485760,
          'disk_total_kib': 52428800,
          'load1': 0.32,
          'uptime_sec': 86400,
          'goroutines': 18,
          'fds': 42,
        }),
  );
  transport.on(
    'GET',
    '$baseUrl/api/v1/plugins',
    (request) =>
        guard(request) ??
        jsonResponse(200, {
          'plugins': [
            {
              'id': 'echo',
              'name': 'Echo',
              'version': '0.1.7',
              'enabled': true,
              'state': 'ready',
            },
            if (logsEnabled)
              {
                'id': 'logs',
                'name': '日志',
                'version': '0.2.0',
                'enabled': true,
                'state': 'ready',
              },
            if (monitorEnabled)
              {
                'id': 'monitor',
                'name': '监控',
                'version': '0.2.0',
                'enabled': true,
                'state': 'ready',
              },
          ],
        }),
  );
  transport.on(
    'POST',
    '$baseUrl/api/v1/plugins/echo/disable',
    (request) => guard(request) ?? jsonResponse(200, {'ok': true}),
  );
  transport.on(
    'POST',
    '$baseUrl/api/v1/plugins/echo/enable',
    (request) => guard(request) ?? jsonResponse(200, {'ok': true}),
  );
  transport.on(
    'GET',
    '$baseUrl/api/v1/store/plugins',
    (request) =>
        guard(request) ??
        jsonResponse(200, {
          'plugins': [
            {
              'id': 'echo',
              'name': 'Echo',
              'version': '0.1.7',
              'size_bytes': 409600,
            },
            {
              'id': 'dns',
              'name': 'DNS',
              'version': '0.3.0',
              'size_bytes': 819200,
            },
          ],
        }),
  );
  transport.on('POST', '$baseUrl/api/v1/invoke/panel-app/panel-app.manifest', (
    request,
  ) {
    final denied = guard(request);
    if (denied != null) return denied;
    if (!panelAppInstalled) {
      return errorResponse(404, 'E_NOT_FOUND', '插件 panel-app 不存在');
    }
    return jsonResponse(200, {
      'ui_contract': uiContract,
      'api_contract': 'kore.plugin.v1',
      'min_client_version': minClientVersion,
      'pages': [
        'dashboard',
        'plugins',
        'store',
        'monitor',
        'logs',
        'settings',
        'health',
      ],
      'supported_activities': [
        {'id': 'login', 'title': '登录', 'note': '复用标准 kore 登录'},
        {'id': 'servers', 'title': '多服务器管理', 'note': '清单只存设备本地'},
      ],
      'unsupported': [
        {
          'id': 'sites',
          'title_key': 'nav.sites',
          'title_fallback': '网站',
          'reasons': ['rich-editor', 'multi-step-destructive'],
          'reason_text': ['需要富文本 / 代码编辑器', '需要多步破坏性操作确认链'],
          'web_path': '#/sites/sites?section=sites',
        },
        {
          'id': 'unsafe',
          'title_key': 'nav.unsafe',
          'title_fallback': '异常链接',
          'reasons': ['mobile-pages'],
          'reason_text': ['移动端 v1 未做该页面'],
          'web_path': '//evil.example/steal',
        },
      ],
      'tokens_hash': tokensHash,
      'messages_hash': messagesHash,
      'subset_hash': subsetHash,
    });
  });
  transport.on(
    'POST',
    '$baseUrl/api/v1/invoke/monitor/monitor.system',
    (request) =>
        guard(request) ??
        jsonResponse(200, {
          'cpu': {'usage_percent': 12.5, 'cores': 4},
          'memory': {
            'used_percent': 38.0,
            'used_human': '1.2 GiB',
            'total_human': '3.2 GiB',
          },
          'load': {'load1': 0.32, 'load5': 0.28, 'load15': 0.21},
          'uptime': {'uptime_s': 86400},
          'history': {
            'cpu_percent': [8.0, 10.0, 12.5],
            'memory_percent': [30.0, 35.0, 38.0],
          },
        }),
  );
  transport.on(
    'POST',
    '$baseUrl/api/v1/invoke/logs/logs.sources',
    (request) =>
        guard(request) ??
        jsonResponse(200, {
          'sources': [
            {
              'name': 'kored',
              'file': '/var/log/kore/kored.log',
              'type': 'file',
              'readable': true,
              'size_bytes': 1024,
            },
          ],
        }),
  );
  transport.on(
    'POST',
    '$baseUrl/api/v1/invoke/logs/logs.tail',
    (request) =>
        guard(request) ??
        jsonResponse(200, {
          'source': 'kored',
          'entries': [
            {
              'text': 'kored started',
              'time': '2026-12-31T10:00:00Z',
              'level': 'info',
            },
          ],
        }),
  );
  transport.on(
    'GET',
    '$baseUrl/api/v1/unauthorized',
    (_) => errorResponse(401, 'E_UNAUTHORIZED', '会话无效'),
  );
}
