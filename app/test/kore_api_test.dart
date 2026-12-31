import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kore_app/src/core/app_controller.dart';
import 'package:kore_app/src/core/kore_api.dart';
import 'package:kore_app/src/core/models.dart';

const base = 'http://127.0.0.1:8787';

http.Response res(
  int status,
  Object body, {
  Map<String, String> headers = const {},
}) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8', ...headers},
);

final captchaBody = {
  'captcha_id': 'cap-9',
  'image': 'data:image/png;base64,iVBORw0KGgo=',
  'text_question': '3 + 4',
  'expires_in': 90,
};

void main() {
  test('登录成功吸收 Set-Cookie，写请求自动带 Cookie 与 X-Kore-CSRF', () async {
    final seen = <http.Request>[];
    final client = MockClient((request) async {
      seen.add(request);
      if (request.url.path == '/api/v1/auth/login') {
        return res(
          200,
          {'authenticated': true},
          headers: {
            'set-cookie': 'kore_session=s-1; Path=/; HttpOnly, kore_csrf=c-1; Path=/; SameSite=Strict',
          },
        );
      }
      if (request.url.path == '/api/v1/plugins/echo/disable') {
        return res(200, {'ok': true});
      }
      return res(404, {'code': 'E_NOT_FOUND', 'message': '不存在'});
    });
    final api = KoreApi('$base/', transport: HttpTransport(client: client));
    final result = await api.login('admin', 'secret');
    expect(result.kind, LoginKind.success);
    expect(api.sessionCookie, 's-1');
    expect(api.csrfCookie, 'c-1');

    await api.setPluginEnabled('echo', false);
    final write = seen.last;
    expect(write.headers['cookie'], 'kore_session=s-1; kore_csrf=c-1');
    expect(write.headers['x-kore-csrf'], 'c-1');
    expect(write.body, '{}');
    expect(api.sessionSnapshot('admin')?.origin, base);
  });

  test('428 E_CAPTCHA_REQUIRED 返回挑战并拉验证码', () async {
    final client = MockClient((request) async {
      if (request.url.path == '/api/v1/auth/login') {
        return res(428, {
          'code': 'E_CAPTCHA_REQUIRED',
          'message': '请先完成图形验证码',
          'hint': '看不清请点换一张',
        });
      }
      return res(200, captchaBody);
    });
    final api = KoreApi(base, transport: HttpTransport(client: client));
    final result = await api.login('admin', 'secret');
    expect(result.kind, LoginKind.captchaRequired);
    expect(result.captcha?.id, 'cap-9');
    expect(result.captcha?.question, '3 + 4');
    expect(result.message, contains('看不清请点换一张'));
  });

  test('401 E_CAPTCHA_INVALID 刷新验证码', () async {
    var captchaCalls = 0;
    final client = MockClient((request) async {
      if (request.url.path == '/api/v1/auth/login') {
        return res(401, {'code': 'E_CAPTCHA_INVALID', 'message': '验证码不对或已过期'});
      }
      captchaCalls++;
      return res(200, captchaBody);
    });
    final api = KoreApi(base, transport: HttpTransport(client: client));
    final result = await api.login(
      'admin',
      'secret',
      captchaId: 'cap-old',
      captchaAnswer: '1',
    );
    expect(result.kind, LoginKind.captchaInvalid);
    expect(captchaCalls, 1);
    expect(result.captcha?.id, 'cap-9');
  });

  test('401 含「验证码」文案展开挑战，纯口令错误回 credentials', () async {
    final captchaClient = MockClient((request) async {
      if (request.url.path == '/api/v1/auth/login') {
        return res(401, {'code': 'E_UNAUTHORIZED', 'message': '密码错误，请输入右侧验证码'});
      }
      return res(200, captchaBody);
    });
    final first = await KoreApi(
      base,
      transport: HttpTransport(client: captchaClient),
    ).login('admin', 'wrong');
    expect(first.kind, LoginKind.captchaRequired);
    expect(first.captcha?.id, 'cap-9');

    final credClient = MockClient(
      (_) async => res(401, {'code': 'E_UNAUTHORIZED', 'message': '账号或口令错误'}),
    );
    final second = await KoreApi(
      base,
      transport: HttpTransport(client: credClient),
    ).login('admin', 'wrong');
    expect(second.kind, LoginKind.credentials);
  });

  test('428 E_2FA_REQUIRED / 401 E_2FA_INVALID 分流', () async {
    final requireClient = MockClient(
      (_) async =>
          res(428, {'code': 'E_2FA_REQUIRED', 'message': '请输入认证器上的 6 位验证码'}),
    );
    expect(
      (await KoreApi(
        base,
        transport: HttpTransport(client: requireClient),
      ).login('admin', 'ok')).kind,
      LoginKind.otpRequired,
    );

    final invalidClient = MockClient(
      (_) async => res(401, {'code': 'E_2FA_INVALID', 'message': '两步验证码不正确'}),
    );
    expect(
      (await KoreApi(
        base,
        transport: HttpTransport(client: invalidClient),
      ).login('admin', 'ok', otp: '000000')).kind,
      LoginKind.otpInvalid,
    );
  });

  test('429 解析 Retry-After 且不自动重试', () async {
    var count = 0;
    final client = MockClient((_) async {
      count++;
      return res(
        429,
        {'code': 'E_RATELIMIT', 'message': '尝试太频繁'},
        headers: {'Retry-After': '17'},
      );
    });
    final result = await KoreApi(
      base,
      transport: HttpTransport(client: client),
    ).login('admin', 'wrong');
    expect(result.kind, LoginKind.rateLimited);
    expect(result.retryAfter, 17);
    expect(count, 1);
  });

  test('错误体 detail/hint 完整保留，非 JSON 响应转 E_PROTOCOL', () async {
    final client = MockClient(
      (_) async => res(403, {
        'code': 'E_FORBIDDEN',
        'message': '无权操作',
        'detail': {'reason': 'policy'},
        'hint': '请联系管理员',
      }),
    );
    await expectLater(
      KoreApi(base, transport: HttpTransport(client: client)).systemInfo(),
      throwsA(
        isA<KoreApiError>()
            .having((e) => e.status, 'status', 403)
            .having((e) => e.userMessage, 'userMessage', contains('请联系管理员'))
            .having((e) => e.detail, 'detail', contains('policy')),
      ),
    );

    final htmlClient = MockClient(
      (_) async => http.Response(
        '<html>oops</html>',
        200,
        headers: {'content-type': 'text/html'},
      ),
    );
    await expectLater(
      KoreApi(base, transport: HttpTransport(client: htmlClient)).systemInfo(),
      throwsA(isA<KoreApiError>().having((e) => e.code, 'code', 'E_PROTOCOL')),
    );
  });

  test('manifest 契约校验与版本比较', () {
    expect(AppController.versionAtLeast('1.0.0', '0.9.0'), isTrue);
    expect(AppController.versionAtLeast('1.0.0', '1.0.0'), isTrue);
    expect(AppController.versionAtLeast('1.0.0', '1.1.0'), isFalse);
    expect(AppController.versionAtLeast('1.0.0', ''), isTrue);
    expect(KoreApi.uiContract, 'panel.ui.v1');
    expect(KoreApi.currentVersion, '0.1.1');
  });

  test('3xx 不跟随重定向，也不把 Cookie / CSRF 发往异源', () async {
    final seen = <http.Request>[];
    final client = MockClient((request) async {
      seen.add(request);
      return res(
        302,
        {'message': 'moved'},
        headers: {
          'location': 'https://evil.example/steal',
          'set-cookie': 'kore_session=leak; Path=/',
        },
      );
    });
    final api = KoreApi(
      base,
      transport: HttpTransport(client: client),
      session: ServerSession(
        origin: base,
        sessionCookie: 'secret-session',
        csrfCookie: 'secret-csrf',
        username: 'admin',
        savedAtEpochSec: 1,
      ),
    );
    await expectLater(
      api.systemInfo(),
      throwsA(
        isA<KoreApiError>()
            .having((e) => e.code, 'code', 'E_REDIRECT')
            .having((e) => e.status, 'status', 302)
            .having((e) => e.userMessage, 'message', contains('不自动跟随重定向')),
      ),
    );
    expect(seen, hasLength(1));
    expect(seen.single.url.toString(), startsWith(base));
    KoreApiError? thrown;
    try {
      await api.systemInfo();
    } on KoreApiError catch (error) {
      thrown = error;
    }
    expect(thrown, isNotNull);
    expect(thrown.toString(), isNot(contains('secret-session')));
    expect(thrown.toString(), isNot(contains('secret-csrf')));
    expect(thrown.toString(), isNot(contains('evil.example')));
    expect(api.sessionCookie, 'secret-session');
  });

  test('响应体超过 4 MiB（Content-Length 或流式）→ E_PROTOCOL', () async {
    final declaredClient = MockClient(
      (_) async => http.Response(
        '{}',
        200,
        headers: {
          'content-length': '${HttpTransport.maxResponseBytes + 1}',
          'content-type': 'application/json; charset=utf-8',
        },
      ),
    );
    await expectLater(
      KoreApi(
        base,
        transport: HttpTransport(client: declaredClient),
      ).systemInfo(),
      throwsA(
        isA<KoreApiError>()
            .having((e) => e.code, 'code', 'E_PROTOCOL')
            .having((e) => e.message, 'message', contains('4 MiB')),
      ),
    );

    final chunks = List<List<int>>.generate(
      9,
      (_) => List<int>.filled(512 * 1024, 0x61),
    );
    final streamClient = MockClient.streaming(
      (_, _) async => http.StreamedResponse(
        Stream<List<int>>.fromIterable(chunks),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ),
    );
    await expectLater(
      KoreApi(
        base,
        transport: HttpTransport(client: streamClient),
      ).systemInfo(),
      throwsA(
        isA<KoreApiError>()
            .having((e) => e.code, 'code', 'E_PROTOCOL')
            .having((e) => e.message, 'message', contains('4 MiB')),
      ),
    );
  });
}
