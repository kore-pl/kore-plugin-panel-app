import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kore_app/src/core/app_controller.dart';
import 'package:kore_app/src/core/page_models.dart';
import 'package:kore_app/src/core/server_store.dart';
import 'package:kore_app/src/core/session_store.dart';
import 'package:kore_app/src/core/theme_store.dart';
import 'package:kore_app/src/core/web_fallback.dart';
import 'package:kore_app/src/ui/app_root.dart';
import 'package:kore_app/src/ui/login_page.dart';
import 'package:kore_app/src/ui/servers_page.dart';

import 'helpers/fake_transport.dart';

const urlA = 'http://127.0.0.1:8787';
const urlB = 'http://127.0.0.1:8788';

AppController makeController(
  FakeTransport transport, {
  WebFallbackLauncher? webLauncher,
}) => AppController(
  serverStore: MemoryServerStore(),
  sessionStore: MemorySessionStore(),
  themeStore: MemoryThemeStore(),
  transportFactory: (_, {timeout = const Duration(seconds: 15)}) => transport,
  webLauncher: webLauncher,
);

Future<void> addServerViaSheet(
  WidgetTester tester,
  String label,
  String url,
) async {
  final fab = find.byType(FloatingActionButton);
  if (fab.evaluate().isNotEmpty) {
    await tester.tap(fab);
  } else {
    await tester.tap(find.text('添加第一台服务器'));
  }
  await tester.pumpAndSettle();
  final fields = find.byType(TextField);
  await tester.enterText(fields.at(0), label);
  await tester.enterText(fields.at(1), url);
  await tester.tap(find.widgetWithText(FilledButton, '添加服务器'));
  await tester.pumpAndSettle();
}

void prepareView(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('空态 → 添加两台 → 分别登录 → 切回第一台无需重登', (tester) async {
    prepareView(tester);
    final transport = FakeTransport();
    installServerRoutes(transport, urlA, sid: 'sid-A', csrf: 'csrf-A');
    installServerRoutes(transport, urlB, sid: 'sid-B', csrf: 'csrf-B');
    final controller = makeController(transport);
    await tester.pumpWidget(KoreAppRoot(controller: controller));
    await tester.pumpAndSettle();

    expect(find.byType(ServersPage), findsOneWidget);
    expect(find.text('还没有添加服务器'), findsOneWidget);

    await addServerViaSheet(tester, '主机 A', urlA);
    expect(find.text('登录服务器'), findsOneWidget);
    expect(find.text('主机 A'), findsOneWidget);

    await tester.tap(find.text('返回服务器列表'));
    await tester.pumpAndSettle();
    expect(find.text('需要登录'), findsWidgets);

    await addServerViaSheet(tester, '主机 B', urlB);
    expect(find.text('主机 B'), findsOneWidget);
    await tester.tap(find.text('返回服务器列表'));
    await tester.pumpAndSettle();
    expect(find.text('主机 A'), findsWidgets);
    expect(find.text('主机 B'), findsWidgets);

    // 登录第一台。
    await tester.tap(find.widgetWithText(TextButton, '去登录').first);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('login-password')),
      'secret',
    );
    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();
    expect(find.text('系统概览'), findsOneWidget);
    expect(find.text('在线'), findsOneWidget);

    // 切到第二台并登录。
    await tester.tap(find.byTooltip('切换服务器'));
    await tester.pumpAndSettle();
    expect(find.text('主机 A'), findsWidgets);
    await tester.tap(find.widgetWithText(TextButton, '去登录').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('login-password')),
      'secret',
    );
    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();
    expect(find.text('系统概览'), findsOneWidget);

    // 切回第一台：无需重登。
    await tester.tap(find.byTooltip('切换服务器'));
    await tester.pumpAndSettle();
    expect(find.text('在线'), findsNWidgets(2));
    await tester.tap(find.widgetWithText(TextButton, '切换').first);
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsNothing);
    expect(find.text('系统概览'), findsOneWidget);
    expect(controller.activeServerId, controller.servers.first.id);

    // 「更多」入口展示日志、健康、设置。
    await tester.tap(find.text('更多'));
    await tester.pumpAndSettle();
    expect(find.text('日志'), findsOneWidget);
    expect(find.text('系统体检'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
  });

  testWidgets('登录页按服务器要求渲染验证码与两步验证', (tester) async {
    prepareView(tester);
    final transport = FakeTransport();
    installServerRoutes(
      transport,
      urlA,
      sid: 'sid-A',
      csrf: 'csrf-A',
      requireCaptcha: true,
      requireOtp: true,
    );
    final controller = makeController(transport);
    await controller.addServer('主机 A', urlA);
    controller.openServerList();
    await tester.pumpWidget(KoreAppRoot(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '去登录'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('login-password')),
      'secret',
    );
    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('login-captcha')), findsOneWidget);
    expect(find.text('换一张'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('login-captcha')), '7');
    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('login-otp')), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('login-otp')), '123456');
    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();
    expect(find.text('系统概览'), findsOneWidget);
  });

  testWidgets('429 显示倒计时且不自动重试', (tester) async {
    prepareView(tester);
    final transport = FakeTransport();
    installServerRoutes(transport, urlA, sid: 'sid-A', csrf: 'csrf-A');
    transport.on(
      'POST',
      '$urlA/api/v1/auth/login',
      (_) =>
          errorResponse(429, 'E_RATELIMIT', '尝试太频繁，请 2 秒后再试', retryAfter: '2'),
    );
    final controller = makeController(transport);
    await controller.addServer('主机 A', urlA);
    controller.openServerList();
    await tester.pumpWidget(KoreAppRoot(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '去登录'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('login-password')),
      'secret',
    );
    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.textContaining('请等待'), findsOneWidget);
    final submit = tester.widget<FilledButton>(
      find.byKey(const ValueKey('login-submit')),
    );
    expect(submit.onPressed, isNull);
    expect(transport.callsTo('/api/v1/auth/login'), hasLength(1));

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(transport.callsTo('/api/v1/auth/login'), hasLength(1));
  });

  testWidgets('各页面 loading / 空 / 错误态有明确下一步', (tester) async {
    prepareView(tester);
    final transport = FakeTransport();
    installServerRoutes(transport, urlA, sid: 'sid-A', csrf: 'csrf-A');
    final controller = makeController(transport);
    await controller.addServer('主机 A', urlA);
    await tester.pumpWidget(KoreAppRoot(controller: controller));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('login-password')),
      'secret',
    );
    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();
    expect(find.text('系统概览'), findsOneWidget);
    final serverId = controller.activeServerId!;

    // 插件页错误态：后端返回 500。
    transport.on(
      'GET',
      '$urlA/api/v1/plugins',
      (_) => errorResponse(500, 'E_INTERNAL', '服务器读取插件列表失败'),
    );
    await tester.tap(find.text('插件'));
    await tester.pumpAndSettle();
    expect(find.text('插件列表加载失败'), findsOneWidget);
    expect(find.text('重新加载'), findsOneWidget);

    // 恢复后端后，日志页能正常识别插件就绪。
    installServerRoutes(transport, urlA, sid: 'sid-A', csrf: 'csrf-A');
    await controller.loadLogs(serverId);
    expect(controller.currentPage<LogsData>('logs')?.data?.pluginReady, isTrue);
  });

  Future<void> enterUnsupportedPage(
    WidgetTester tester,
    WebFallbackLauncher launcher,
  ) async {
    final transport = FakeTransport();
    installServerRoutes(transport, urlA, sid: 'sid-A', csrf: 'csrf-A');
    final controller = makeController(transport, webLauncher: launcher);
    await controller.addServer('主机 A', urlA);
    await tester.pumpWidget(KoreAppRoot(controller: controller));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('login-password')),
      'secret',
    );
    await tester.tap(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('未支持的页面'));
    await tester.pumpAndSettle();
  }

  testWidgets('未支持的页面显示原因并安全打开同源 Web 面板', (tester) async {
    prepareView(tester);
    final opened = <Uri>[];
    final copied = <String>[];
    final launcher = WebFallbackLauncher(
      opener: (uri) async {
        opened.add(uri);
        return true;
      },
      clipboard: (text) async {
        copied.add(text);
      },
    );
    await enterUnsupportedPage(tester, launcher);

    expect(find.text('网站'), findsOneWidget);
    expect(find.textContaining('需要富文本 / 代码编辑器'), findsOneWidget);
    expect(find.text('该链接不受支持'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('web-open-sites')));
    await tester.pumpAndSettle();
    expect(opened.single.toString(), '$urlA/#/sites/sites?section=sites');
    expect(copied, isEmpty);
  });

  testWidgets('浏览器打开失败时复制链接并提示', (tester) async {
    prepareView(tester);
    final copied = <String>[];
    final launcher = WebFallbackLauncher(
      opener: (_) async => false,
      clipboard: (text) async {
        copied.add(text);
      },
    );
    await enterUnsupportedPage(tester, launcher);

    await tester.tap(find.byKey(const ValueKey('web-open-sites')));
    await tester.pumpAndSettle();
    expect(copied.single, '$urlA/#/sites/sites?section=sites');
    expect(find.text('无法打开浏览器，已复制链接'), findsOneWidget);
  });
}
