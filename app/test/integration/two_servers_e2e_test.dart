import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:kore_app/src/core/app_controller.dart';
import 'package:kore_app/src/core/kore_api.dart';
import 'package:kore_app/src/core/models.dart';
import 'package:kore_app/src/core/server_store.dart';
import 'package:kore_app/src/core/session_store.dart';
import 'package:kore_app/src/core/theme_store.dart';

import '../helpers/fake_transport.dart';

class _Target {
  final String label;
  final String baseUrl;
  final String username;
  final String password;

  const _Target(this.label, this.baseUrl, this.username, this.password);
}

/// 在真实 HttpTransport 外记录请求头，用于断言两台服务器的 Cookie 严格隔离。
class _RecordingTransport implements KoreTransport {
  final HttpTransport _inner;
  final List<CapturedRequest> calls = [];

  _RecordingTransport(Duration timeout)
    : _inner = HttpTransport(timeout: timeout);

  @override
  Future<KoreResponse> send(
    String method,
    String url,
    Map<String, String> headers, [
    String? body,
  ]) async {
    calls.add(CapturedRequest(method, url, Map.unmodifiable(headers), body));
    return _inner.send(method, url, headers, body);
  }

  List<CapturedRequest> callsTo(String path) =>
      calls.where((item) => item.url.endsWith(path)).toList();
}

List<_Target> _readTargets() {
  final raw = Platform.environment['KORE_APP_E2E_SERVERS'];
  if (raw == null || raw.trim().isEmpty) return const [];
  return raw
      .split(';')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .map((part) {
        final fields = part.split('|');
        if (fields.length != 4) {
          throw FormatException(
            'KORE_APP_E2E_SERVERS 每项须为 label|baseUrl|username|password',
          );
        }
        return _Target(
          fields[0].trim(),
          fields[1].trim(),
          fields[2].trim(),
          fields[3],
        );
      })
      .toList();
}

void main() {
  final targets = _readTargets();
  final enabled = targets.length >= 2;

  test(
    '两台真实 kored：登录、manifest、会话隔离与切换',
    () async {
      final controllers = <String, _RecordingTransport>{};
      final controller = AppController(
        serverStore: MemoryServerStore(
          initial: [
            ServerConfig(
              id: 'e2e-a',
              label: targets[0].label,
              baseUrl: targets[0].baseUrl,
            ),
            ServerConfig(
              id: 'e2e-b',
              label: targets[1].label,
              baseUrl: targets[1].baseUrl,
            ),
          ],
          activeId: 'e2e-a',
        ),
        sessionStore: MemorySessionStore(),
        themeStore: MemoryThemeStore(),
        transportFactory: (baseUrl, {timeout = const Duration(seconds: 15)}) {
          final recorder = _RecordingTransport(timeout);
          controllers[baseUrl] = recorder;
          return recorder;
        },
      );
      await controller.bootstrap();

      for (final (index, id) in ['e2e-a', 'e2e-b'].indexed) {
        final target = targets[index];
        final result = await controller.login(
          id,
          target.username,
          target.password,
        );
        expect(
          result.kind,
          LoginKind.success,
          reason: '${target.label}: ${result.message}',
        );
        expect(
          controller.runtimeOf(id)?.manifest?.uiContract,
          KoreApi.uiContract,
        );
        expect(controller.statusOf(id), ServerStatus.online);
      }

      await controller.loadOverview('e2e-a');
      await controller.loadOverview('e2e-b');
      for (final entry in controllers.entries) {
        final sid = controller
            .runtimeOf(
              originOf(entry.key) == originOf(targets[0].baseUrl)
                  ? 'e2e-a'
                  : 'e2e-b',
            )
            ?.session
            ?.sessionCookie;
        expect(sid, isNotNull);
        final infoCalls = entry.value.callsTo('/api/v1/system/info');
        expect(infoCalls, isNotEmpty);
        for (final call in infoCalls) {
          expect(call.cookie, contains('kore_session=$sid'));
        }
      }

      final overviewB = controller.runtimeOf('e2e-b')?.pages['overview'];
      await controller.setActiveServer('e2e-a');
      expect(controller.runtimeOf('e2e-b')?.pages['overview'], same(overviewB));
      expect(controller.statusOf('e2e-b'), ServerStatus.online);

      await controller.logout('e2e-a');
      expect(controller.statusOf('e2e-a'), ServerStatus.needsLogin);
      expect(controller.statusOf('e2e-b'), ServerStatus.online);
      await controller.loadOverview('e2e-b');
      expect(controller.runtimeOf('e2e-b')?.pages['overview']?.error, isNull);
    },
    skip: !enabled,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
