import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kore_app/src/core/app_controller.dart';
import 'package:kore_app/src/core/models.dart';
import 'package:kore_app/src/core/server_store.dart';
import 'package:kore_app/src/core/session_store.dart';
import 'package:kore_app/src/core/theme_store.dart';
import 'package:kore_app/src/ui/app_root.dart';
import 'package:kore_app/src/ui/theme.dart';

import '../helpers/fake_transport.dart';

const urlA = 'http://127.0.0.1:8787';
const urlB = 'http://127.0.0.1:8788';

const sizes = {'390': Size(390, 844), '1440': Size(1440, 900)};

String? fontPath;

/// 加载同时覆盖拉丁与中文的字体；找不到时跳过 golden 并打印明确提示。
Future<void> loadChineseFont() async {
  final envFont = Platform.environment['KORE_APP_TEST_FONT'];
  final home = Platform.environment['HOME'] ?? '/home/pt';
  final candidates = <String>[
    if (envFont != null && envFont.isNotEmpty) envFont,
    '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc',
    '/usr/share/fonts/truetype/sarasa/SarasaUiSC-Regular.ttf',
    '$home/.local/share/fonts/sarasa/SarasaUiSC-Regular.ttf',
  ];
  for (final path in candidates) {
    final file = File(path);
    if (!await file.exists()) continue;
    try {
      final bytes = await file.readAsBytes();
      final loader = FontLoader('KoreSans')
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
      fontPath = path;
      KoreTokens.fontFamily = 'KoreSans';
      return;
    } catch (error) {
      // ignore: avoid_print
      print('字体 $path 加载失败：$error，尝试下一个候选');
    }
  }
  // ignore: avoid_print
  print(
    '未找到同时包含拉丁与中文的字体：请设置 KORE_APP_TEST_FONT 指向 NotoSansCJK / Sarasa 等完整字体；golden 测试跳过',
  );
}

/// 加载 MaterialIcons，避免 golden 中编辑 / 删除 / 导航图标显示为方框。
Future<void> loadMaterialIcons() async {
  Uint8List? bytes;
  try {
    bytes = (await rootBundle.load('fonts/MaterialIcons-Regular.otf')).buffer
        .asUint8List();
  } catch (_) {
    // 测试资源包未包含字体时改用 Flutter SDK 文件。
  }
  if (bytes == null) {
    final flutterRoot = Platform.environment['FLUTTER_ROOT'];
    final candidates = <String>[
      if (flutterRoot != null && flutterRoot.isNotEmpty)
        '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      '/opt/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      '/home/kore/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ];
    for (final path in candidates) {
      final file = File(path);
      if (!await file.exists()) continue;
      bytes = await file.readAsBytes();
      break;
    }
  }
  if (bytes == null) {
    // ignore: avoid_print
    print('未找到 MaterialIcons 字体，golden 中的图标可能显示为方框');
    return;
  }
  final loader = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

AppController makeController(
  FakeTransport transport, {
  List<ServerConfig>? servers,
}) => AppController(
  serverStore: MemoryServerStore(initial: servers),
  sessionStore: MemorySessionStore(),
  themeStore: MemoryThemeStore(initial: ThemeMode.dark),
  transportFactory: (_, {timeout = const Duration(seconds: 15)}) => transport,
);

Future<ServerSession> saved(String origin, String sid, String csrf) async =>
    ServerSession(
      origin: origin,
      sessionCookie: sid,
      csrfCookie: csrf,
      username: 'admin',
      savedAtEpochSec: 1700000000,
    );

void setSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void goldenTest(
  String name,
  Size size,
  Future<void> Function(WidgetTester tester) prepare,
) {
  testWidgets(name, (tester) async {
    setSize(tester, size);
    await prepare(tester);
    // 页面 initState 的 postFrame 回调会再触发一次加载，先推进一帧再 settle。
    await tester.pump();
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(KoreAppRoot),
      matchesGoldenFile('goldens/$name.png'),
    );
  }, skip: fontPath == null);
}

Future<void> main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await loadChineseFont();
  await loadMaterialIcons();

  for (final entry in sizes.entries) {
    final tag = entry.key;
    final size = entry.value;

    goldenTest('servers-empty-$tag', size, (tester) async {
      final controller = makeController(FakeTransport());
      await controller.bootstrap();
      await tester.pumpWidget(KoreAppRoot(controller: controller));
    });

    goldenTest('servers-data-$tag', size, (tester) async {
      final transport = FakeTransport();
      installServerRoutes(transport, urlA, sid: 'sid-A', csrf: 'csrf-A');
      installServerRoutes(transport, urlB, sid: 'sid-B', csrf: 'csrf-B');
      final sessions = MemorySessionStore();
      await sessions.save(await saved(originOf(urlA), 'sid-A', 'csrf-A'));
      final primed = AppController(
        serverStore: MemoryServerStore(
          initial: [
            const ServerConfig(id: 'a', label: '家里主机', baseUrl: urlA),
            const ServerConfig(id: 'b', label: '机房服务器', baseUrl: urlB),
          ],
        ),
        sessionStore: sessions,
        themeStore: MemoryThemeStore(initial: ThemeMode.dark),
        transportFactory: (_, {timeout = const Duration(seconds: 15)}) =>
            transport,
      );
      await primed.bootstrap();
      primed.openServerList();
      await tester.pumpWidget(KoreAppRoot(controller: primed));
    });

    goldenTest('login-$tag', size, (tester) async {
      final transport = FakeTransport();
      installServerRoutes(
        transport,
        urlA,
        sid: 'sid-A',
        csrf: 'csrf-A',
        requireCaptcha: true,
        requireOtp: true,
      );
      final controller = makeController(
        transport,
        servers: [const ServerConfig(id: 'a', label: '家里主机', baseUrl: urlA)],
      );
      await controller.bootstrap();
      await tester.pumpWidget(KoreAppRoot(controller: controller));
      await tester.enterText(
        find.byKey(const ValueKey('login-password')),
        'not-a-real-password',
      );
      await tester.tap(find.byKey(const ValueKey('login-submit')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('login-captcha')), '7');
      await tester.tap(find.byKey(const ValueKey('login-submit')));
      await tester.pumpAndSettle();
    });

    goldenTest('overview-$tag', size, (tester) async {
      final transport = FakeTransport();
      installServerRoutes(transport, urlA, sid: 'sid-A', csrf: 'csrf-A');
      final sessions = MemorySessionStore();
      await sessions.save(await saved(originOf(urlA), 'sid-A', 'csrf-A'));
      final controller = AppController(
        serverStore: MemoryServerStore(
          initial: [const ServerConfig(id: 'a', label: '家里主机', baseUrl: urlA)],
        ),
        sessionStore: sessions,
        themeStore: MemoryThemeStore(initial: ThemeMode.dark),
        transportFactory: (_, {timeout = const Duration(seconds: 15)}) =>
            transport,
      );
      await controller.bootstrap();
      await tester.pumpWidget(KoreAppRoot(controller: controller));
      await tester.pumpAndSettle();
      await controller.loadOverview('a');
      await tester.pump();
    });

    goldenTest('more-$tag', size, (tester) async {
      final transport = FakeTransport();
      installServerRoutes(transport, urlA, sid: 'sid-A', csrf: 'csrf-A');
      final sessions = MemorySessionStore();
      await sessions.save(await saved(originOf(urlA), 'sid-A', 'csrf-A'));
      final controller = AppController(
        serverStore: MemoryServerStore(
          initial: [const ServerConfig(id: 'a', label: '家里主机', baseUrl: urlA)],
        ),
        sessionStore: sessions,
        themeStore: MemoryThemeStore(initial: ThemeMode.dark),
        transportFactory: (_, {timeout = const Duration(seconds: 15)}) =>
            transport,
      );
      await controller.bootstrap();
      await tester.pumpWidget(KoreAppRoot(controller: controller));
      await tester.pumpAndSettle();
      await tester.tap(find.text('更多'));
    });
  }
}
