import 'package:flutter_test/flutter_test.dart';

import 'package:kore_app/src/core/app_controller.dart';
import 'package:kore_app/src/core/kore_api.dart';
import 'package:kore_app/src/core/models.dart';
import 'package:kore_app/src/core/page_models.dart';
import 'package:kore_app/src/core/server_store.dart';
import 'package:kore_app/src/core/session_store.dart';
import 'package:kore_app/src/core/theme_store.dart';

import 'helpers/fake_transport.dart';

const urlA = 'http://127.0.0.1:8787';
const urlB = 'http://127.0.0.1:8788';

AppController makeController({
  required KoreTransport transport,
  List<ServerConfig>? servers,
  String? activeId,
  MemorySessionStore? sessions,
}) => AppController(
  serverStore: MemoryServerStore(
    initial:
        servers ??
        [
          const ServerConfig(id: 'a', label: '主机 A', baseUrl: urlA),
          const ServerConfig(id: 'b', label: '主机 B', baseUrl: urlB),
        ],
    activeId: activeId ?? 'a',
  ),
  sessionStore: sessions ?? MemorySessionStore(),
  themeStore: MemoryThemeStore(),
  transportFactory: (_, {timeout = const Duration(seconds: 15)}) => transport,
);

void main() {
  test('两台服务器登录 Cookie 严格隔离，切换 active 不改其它状态', () async {
    final transport = FakeTransport();
    installServerRoutes(
      transport,
      urlA,
      sid: 'sid-A',
      csrf: 'csrf-A',
      version: '0.2.0',
    );
    installServerRoutes(
      transport,
      urlB,
      sid: 'sid-B',
      csrf: 'csrf-B',
      version: '0.2.1',
    );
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
    final controller = makeController(transport: transport, sessions: sessions);
    await controller.bootstrap();

    expect(controller.statusOf('a'), ServerStatus.online);
    expect(controller.statusOf('b'), ServerStatus.online);
    expect(controller.activeServerId, 'a');

    await controller.loadOverview('a');
    await controller.loadOverview('b');
    final infoCalls = transport.callsTo('/api/v1/system/info');
    expect(infoCalls.length, greaterThanOrEqualTo(2));
    for (final call in infoCalls) {
      if (call.url.startsWith(urlA)) {
        expect(call.cookie, 'kore_session=sid-A; kore_csrf=csrf-A');
      } else {
        expect(call.cookie, 'kore_session=sid-B; kore_csrf=csrf-B');
      }
    }

    final snapshotA = controller.currentPage<OverviewData>('overview');
    final runtimeA = controller.runtimeOf('a');
    await controller.setActiveServer('b');
    expect(controller.activeServerId, 'b');
    expect(controller.runtimeOf('a'), same(runtimeA));
    expect(
      controller.currentPage<OverviewData>('overview')?.data?.version,
      '0.2.1',
    );
    expect(snapshotA?.data?.version, '0.2.0');
    expect(controller.statusOf('a'), ServerStatus.online);
  });

  test('一台 401 只让该服务器过期，另一台继续可用', () async {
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
    await sessions.save(
      ServerSession(
        origin: originOf(urlB),
        sessionCookie: 'sid-B',
        csrfCookie: 'csrf-B',
        username: 'admin',
        savedAtEpochSec: 1,
      ),
    );
    final controller = makeController(transport: transport, sessions: sessions);
    await controller.bootstrap();

    transport.on(
      'GET',
      '$urlA/api/v1/system/info',
      (_) => errorResponse(401, 'E_UNAUTHORIZED', '会话无效'),
    );
    await controller.refreshServer('a');

    expect(controller.statusOf('a'), ServerStatus.needsLogin);
    expect(controller.runtimeOf('a')?.session, isNull);
    expect(await sessions.load(originOf(urlA)), isNull);
    expect(controller.statusOf('b'), ServerStatus.online);
    expect((await sessions.load(originOf(urlB)))?.sessionCookie, 'sid-B');
    await controller.loadOverview('b');
    expect(controller.runtimeOf('b')?.pages['overview']?.error, isNull);
    expect(
      controller.runtimeOf('b')?.pages['overview']?.data,
      isA<OverviewData>(),
    );
  });

  test('删除服务器只清其会话；登录流程按 origin 存会话并拉 manifest', () async {
    final transport = FakeTransport();
    installServerRoutes(
      transport,
      urlA,
      sid: 'sid-A',
      csrf: 'csrf-A',
      requireCaptcha: true,
    );
    installServerRoutes(transport, urlB, sid: 'sid-B', csrf: 'csrf-B');
    final sessions = MemorySessionStore();
    await sessions.save(
      ServerSession(
        origin: originOf(urlB),
        sessionCookie: 'sid-B',
        csrfCookie: 'csrf-B',
        username: 'admin',
        savedAtEpochSec: 1,
      ),
    );
    final controller = makeController(transport: transport, sessions: sessions);
    await controller.bootstrap();

    final challenge = await controller.login('a', 'admin', 'secret');
    expect(challenge.kind, LoginKind.captchaRequired);
    expect(challenge.captcha?.id, 'cap-1');
    expect(controller.statusOf('a'), ServerStatus.needsLogin);

    final ok = await controller.login(
      'a',
      'admin',
      'secret',
      captchaId: 'cap-1',
      captchaAnswer: '7',
    );
    expect(ok.kind, LoginKind.success);
    expect(controller.statusOf('a'), ServerStatus.online);
    expect(controller.runtimeOf('a')?.manifest?.uiContract, 'panel.ui.v1');
    expect((await sessions.load(originOf(urlA)))?.sessionCookie, 'sid-A');

    await controller.deleteServer('a');
    expect(await sessions.load(originOf(urlA)), isNull);
    expect((await sessions.load(originOf(urlB)))?.sessionCookie, 'sid-B');
    expect(controller.servers.map((item) => item.id), ['b']);
  });

  test('插件未装或契约不符 → incompatible 且提示明确', () async {
    final transport = FakeTransport();
    installServerRoutes(
      transport,
      urlA,
      sid: 'sid-A',
      csrf: 'csrf-A',
      panelAppInstalled: false,
    );
    installServerRoutes(
      transport,
      urlB,
      sid: 'sid-B',
      csrf: 'csrf-B',
      uiContract: 'panel.ui.v2',
    );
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
    final controller = makeController(transport: transport, sessions: sessions);
    await controller.bootstrap();

    expect(controller.statusOf('a'), ServerStatus.incompatible);
    expect(
      controller.runtimeOf('a')?.manifestError,
      contains('未安装或未启用 App 面板插件'),
    );
    expect(controller.runtimeOf('a')?.manifestError, contains('kored install'));
    expect(
      controller.runtimeOf('a')?.manifestError,
      contains('>=0.1.20 <0.3.0'),
    );
    expect(controller.statusOf('b'), ServerStatus.incompatible);
    expect(controller.runtimeOf('b')?.manifestError, contains('契约不兼容'));
  });

  test('7 页数据均可按 serverId 加载，401 只影响该服务器', () async {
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

    await controller.loadOverview('a');
    await controller.loadPlugins('a');
    await controller.loadStore('a');
    await controller.loadMonitor('a');
    await controller.loadLogs('a');
    await controller.loadHealth('a');
    await controller.loadSettings('a');
    for (final key in [
      'overview',
      'plugins',
      'store',
      'monitor',
      'logs',
      'health',
      'settings',
    ]) {
      expect(controller.runtimeOf('a')?.pages[key]?.error, isNull, reason: key);
      expect(controller.runtimeOf('a')?.pages[key]?.serverId, 'a');
    }
    expect(controller.runtimeOf('b')?.pages, isEmpty);
  });
}
