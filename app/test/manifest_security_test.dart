import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:kore_app/src/core/app_controller.dart';
import 'package:kore_app/src/core/contract_hashes.dart';
import 'package:kore_app/src/core/kore_api.dart';
import 'package:kore_app/src/core/models.dart';
import 'package:kore_app/src/core/server_store.dart';
import 'package:kore_app/src/core/session_store.dart';
import 'package:kore_app/src/core/theme_store.dart';

import 'helpers/fake_transport.dart';

const urlA = 'http://127.0.0.1:8787';
const urlB = 'http://127.0.0.1:8788';

AppController makeController({
  required KoreTransport transport,
  MemorySessionStore? sessions,
}) => AppController(
  serverStore: MemoryServerStore(
    initial: [
      const ServerConfig(id: 'a', label: '主机 A', baseUrl: urlA),
      const ServerConfig(id: 'b', label: '主机 B', baseUrl: urlB),
    ],
    activeId: 'a',
  ),
  sessionStore: sessions ?? MemorySessionStore(),
  themeStore: MemoryThemeStore(),
  transportFactory: (_, {timeout = const Duration(seconds: 15)}) => transport,
);

void main() {
  test('manifest 契约哈希不符或缺失 → 仅该机 incompatible', () async {
    for (final overrides in [
      {'tokens_hash': 'tampered'},
      {'messages_hash': 'tampered'},
      {'subset_hash': ''},
    ]) {
      final transport = FakeTransport();
      installServerRoutes(transport, urlA, sid: 'sid-A', csrf: 'csrf-A');
      installServerRoutes(transport, urlB, sid: 'sid-B', csrf: 'csrf-B');
      final original = transport
          .handlers['POST $urlA/api/v1/invoke/panel-app/panel-app.manifest']!;
      transport.on('POST', '$urlA/api/v1/invoke/panel-app/panel-app.manifest', (
        request,
      ) {
        final response = original(request);
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        body.addAll(overrides);
        return jsonResponse(200, body);
      });
      final sessions = MemorySessionStore();
      await sessions.save(
        ServerSession(
          origin: originOf(urlA),
          sessionCookie: 'sid-A',
          csrfCookie: 'csrf-A',
          username: 'admin',
          savedAtEpochSec: 1,
        ),
      );
      await sessions.save(
        ServerSession(
          origin: originOf(urlB),
          sessionCookie: 'sid-B',
          csrfCookie: 'csrf-B',
          username: 'admin',
          savedAtEpochSec: 1,
        ),
      );
      final controller = makeController(
        transport: transport,
        sessions: sessions,
      );
      await controller.bootstrap();
      expect(
        controller.statusOf('a'),
        ServerStatus.incompatible,
        reason: '$overrides',
      );
      expect(
        controller.runtimeOf('a')?.manifestError,
        contains('请升级 App 或服务器面板插件（panel-app）'),
      );
      expect(controller.statusOf('b'), ServerStatus.online);
    }
  });

  test('manifest unsupported[] 超限 → incompatible 且不崩溃', () async {
    final transport = FakeTransport();
    installServerRoutes(transport, urlA, sid: 'sid-A', csrf: 'csrf-A');
    installServerRoutes(transport, urlB, sid: 'sid-B', csrf: 'csrf-B');
    final original = transport
        .handlers['POST $urlA/api/v1/invoke/panel-app/panel-app.manifest']!;
    transport.on('POST', '$urlA/api/v1/invoke/panel-app/panel-app.manifest', (
      request,
    ) {
      final response = original(request);
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      body['unsupported'] = [
        for (var i = 0; i < maxUnsupportedPages + 1; i++)
          {
            'id': 'p$i',
            'title_fallback': '页$i',
            'reason_text': ['原因'],
            'web_path': '#/p$i',
          },
      ];
      return jsonResponse(200, body);
    });
    final sessions = MemorySessionStore();
    await sessions.save(
      ServerSession(
        origin: originOf(urlA),
        sessionCookie: 'sid-A',
        csrfCookie: 'csrf-A',
        username: 'admin',
        savedAtEpochSec: 1,
      ),
    );
    final controller = makeController(transport: transport, sessions: sessions);
    await controller.bootstrap();
    expect(controller.statusOf('a'), ServerStatus.incompatible);
    expect(
      controller.runtimeOf('a')?.manifestError,
      contains('服务器下发的面板契约数据异常'),
    );
    expect(controller.statusOf('b'), ServerStatus.needsLogin);
  });

  test('P2-1 重复地址更新失败不清除原会话', () async {
    final transport = FakeTransport();
    installServerRoutes(transport, urlA, sid: 'sid-A', csrf: 'csrf-A');
    installServerRoutes(transport, urlB, sid: 'sid-B', csrf: 'csrf-B');
    final sessions = MemorySessionStore();
    await sessions.save(
      ServerSession(
        origin: originOf(urlA),
        sessionCookie: 'sid-A',
        csrfCookie: 'csrf-A',
        username: 'admin',
        savedAtEpochSec: 1,
      ),
    );
    final controller = makeController(transport: transport, sessions: sessions);
    await controller.bootstrap();
    await expectLater(
      controller.updateServer('a', baseUrl: urlB),
      throwsA(isA<FormatException>()),
    );
    expect((await sessions.load(originOf(urlA)))?.sessionCookie, 'sid-A');
    expect(controller.runtimeOf('a')?.session?.sessionCookie, 'sid-A');
  });

  test('预置 IPv6 回环条目 bootstrap 不崩溃', () async {
    const ipv6 = 'http://[::1]:8787';
    final transport = FakeTransport();
    installServerRoutes(transport, ipv6, sid: 'sid-v6', csrf: 'csrf-v6');
    final sessions = MemorySessionStore();
    await sessions.save(
      ServerSession(
        origin: originOf(ipv6),
        sessionCookie: 'sid-v6',
        csrfCookie: 'csrf-v6',
        username: 'admin',
        savedAtEpochSec: 1,
      ),
    );
    final controller = AppController(
      serverStore: MemoryServerStore(
        initial: [const ServerConfig(id: 'v6', label: 'IPv6', baseUrl: ipv6)],
      ),
      sessionStore: sessions,
      themeStore: MemoryThemeStore(),
      transportFactory: (_, {timeout = const Duration(seconds: 15)}) =>
          transport,
    );
    await controller.bootstrap();
    expect(controller.statusOf('v6'), ServerStatus.online);
  });

  test('切换/删除期间在途请求不串台', () async {
    final transport = FakeTransport();
    installServerRoutes(transport, urlA, sid: 'sid-A', csrf: 'csrf-A');
    installServerRoutes(transport, urlB, sid: 'sid-B', csrf: 'csrf-B');
    final slow = _SlowOnceTransport(transport);
    final sessions = MemorySessionStore();
    await sessions.save(
      ServerSession(
        origin: originOf(urlA),
        sessionCookie: 'sid-A',
        csrfCookie: 'csrf-A',
        username: 'admin',
        savedAtEpochSec: 1,
      ),
    );
    final controller = makeController(transport: slow, sessions: sessions);
    await controller.bootstrap();
    slow.arm(urlA);
    final pending = controller.loadOverview('a');
    await controller.deleteServer('a');
    await pending;
    expect(controller.servers.map((item) => item.id), ['b']);
    expect(controller.runtimeOf('a'), isNull);
    expect(controller.runtimeOf('b')?.pages, isEmpty);
  });
}

class _SlowOnceTransport implements KoreTransport {
  final KoreTransport inner;
  String? _slowPrefix;

  _SlowOnceTransport(this.inner);

  void arm(String prefix) => _slowPrefix = prefix;

  @override
  Future<KoreResponse> send(
    String method,
    String url,
    Map<String, String> headers, [
    String? body,
  ]) async {
    final slow = _slowPrefix != null && url.startsWith(_slowPrefix!);
    _slowPrefix = null;
    if (slow) await Future<void>.delayed(const Duration(milliseconds: 30));
    return inner.send(method, url, headers, body);
  }
}
