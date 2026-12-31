import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:kore_app/src/core/kore_api.dart';
import 'package:kore_app/src/core/models.dart';

/// 真实 HTTP 302 端到端：A 跳 B 时绝不跟随，也不把 Cookie 发给异源 B。
void main() {
  test('真实 HTTP 302 不跟随重定向、不泄露 Cookie，正常 Set-Cookie 仍吸收', () async {
    final bHits = <HttpRequest>[];
    final serverB = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    serverB.listen((request) {
      bHits.add(request);
      request.response.statusCode = 200;
      request.response.write('{}');
      request.response.close();
    });

    final aHits = <HttpRequest>[];
    final serverA = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    serverA.listen((request) {
      aHits.add(request);
      if (request.uri.path == '/api/v1/system/info') {
        request.response.statusCode = 302;
        request.response.headers.set(
          'Location',
          'http://127.0.0.1:${serverB.port}/steal',
        );
        request.response.close();
        return;
      }
      request.response.statusCode = 200;
      request.response.headers.contentType = ContentType.json;
      request.response.headers.add(
        'Set-Cookie',
        'kore_session=ok; Path=/; HttpOnly',
      );
      request.response.headers.add('Set-Cookie', 'kore_csrf=csrf; Path=/');
      request.response.write('{"authenticated":true}');
      request.response.close();
    });

    addTearDown(() async {
      await serverA.close(force: true);
      await serverB.close(force: true);
    });

    final base = 'http://127.0.0.1:${serverA.port}';
    final api = KoreApi(
      base,
      session: ServerSession(
        origin: base,
        sessionCookie: 'sid-1',
        csrfCookie: 'csrf-1',
        username: 'admin',
        savedAtEpochSec: 1,
      ),
    );

    await expectLater(
      api.systemInfo(),
      throwsA(
        isA<KoreApiError>()
            .having((e) => e.code, 'code', 'E_REDIRECT')
            .having((e) => e.status, 'status', 302),
      ),
    );
    expect(bHits, isEmpty);
    expect(aHits, hasLength(1));
    expect(
      aHits.single.headers.value('cookie'),
      contains('kore_session=sid-1'),
    );
    expect(api.sessionCookie, 'sid-1');
    expect(api.csrfCookie, 'csrf-1');

    await api.postEmpty('/api/v1/auth/logout');
    expect(api.sessionCookie, 'ok');
    expect(api.csrfCookie, 'csrf');
  });
}
