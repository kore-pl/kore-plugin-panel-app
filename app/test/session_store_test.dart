import 'package:flutter_test/flutter_test.dart';

import 'package:kore_app/src/core/kore_api.dart';
import 'package:kore_app/src/core/models.dart';
import 'package:kore_app/src/core/session_store.dart';

ServerSession sessionFor(String origin, String sid, String csrf) =>
    ServerSession(
      origin: origin,
      sessionCookie: sid,
      csrfCookie: csrf,
      username: 'admin',
      savedAtEpochSec: 1700000000,
    );

void main() {
  test('会话键按规范化 origin 分区，不跨服务器复用', () async {
    final store = MemorySessionStore();
    final a = sessionFor('http://127.0.0.1:8787', 'sid-A', 'csrf-A');
    final b = sessionFor('http://127.0.0.1:8788', 'sid-B', 'csrf-B');
    await store.save(a);
    await store.save(b);

    expect(
      sessionKey('http://127.0.0.1:8787'),
      'kore.session.v1.http://127.0.0.1:8787',
    );
    expect(store.rawKeys.keys, hasLength(2));
    expect(
      (await store.load('HTTP://127.0.0.1:8787/'))?.sessionCookie,
      'sid-A',
    );
    expect((await store.load('http://127.0.0.1:8788'))?.sessionCookie, 'sid-B');
    expect((await store.load('http://127.0.0.1:8789')), isNull);

    await store.clear('http://127.0.0.1:8787');
    expect(await store.load('http://127.0.0.1:8787'), isNull);
    expect((await store.load('http://127.0.0.1:8788'))?.sessionCookie, 'sid-B');
  });

  test('同一 origin 的端口与默认端口归一', () {
    expect(originOf('HTTPS://Example.COM:443/a/'), 'https://example.com');
    expect(originOf('http://example.com:80'), 'http://example.com');
    expect(originOf('http://example.com:8080/'), 'http://example.com:8080');
  });

  test('KoreApi 拒绝跨 origin 注入会话', () {
    final api = KoreApi(
      'http://127.0.0.1:8787',
      transport: FakeNoopTransport(),
    );
    expect(
      () => api.setSession(
        sessionFor('http://127.0.0.1:8788', 'sid-B', 'csrf-B'),
      ),
      throwsArgumentError,
    );
    api.setSession(sessionFor('http://127.0.0.1:8787', 'sid-A', 'csrf-A'));
    expect(api.sessionCookie, 'sid-A');
    expect(api.csrfCookie, 'csrf-A');
    expect(api.sessionSnapshot('admin')?.username, 'admin');
    api.clearCookies();
    expect(api.sessionSnapshot('admin'), isNull);
  });
}

class FakeNoopTransport implements KoreTransport {
  @override
  Future<KoreResponse> send(
    String method,
    String url,
    Map<String, String> headers, [
    String? body,
  ]) async => KoreResponse(statusCode: 200, body: '{}');
}
