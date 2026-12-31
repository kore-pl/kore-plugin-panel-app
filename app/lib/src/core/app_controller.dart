import 'package:flutter/material.dart';

import 'kore_api.dart';
import 'models.dart';
import 'page_models.dart';
import 'server_store.dart';
import 'session_store.dart';
import 'theme_store.dart';

part 'app_controller_pages.dart';

typedef TransportFactory = KoreTransport Function(
  String baseUrl, {
  Duration timeout,
});

KoreTransport _defaultTransport(
  String baseUrl, {
  Duration timeout = const Duration(seconds: 15),
}) => HttpTransport(timeout: timeout);

/// 多服务器控制器：所有状态按 serverId 分区，切换服务器不改其它服务器状态。
class AppController extends ChangeNotifier {
  final ServerStore serverStore;
  final SessionStore sessionStore;
  final ThemeStore themeStore;
  final TransportFactory transportFactory;

  List<ServerConfig> servers = const [];
  String? activeServerId;
  ThemeMode themeMode = ThemeMode.dark;
  bool bootstrapped = false;
  bool showServerList = false;

  final Map<String, ServerRuntime> _runtime = {};

  AppController({
    required this.serverStore,
    required this.sessionStore,
    ThemeStore? themeStore,
    TransportFactory? transportFactory,
  }) : themeStore = themeStore ?? MemoryThemeStore(),
       transportFactory = transportFactory ?? _defaultTransport;

  ServerRuntime? runtimeOf(String serverId) => _runtime[serverId];

  ServerConfig? configOf(String serverId) {
    for (final item in servers) {
      if (item.id == serverId) return item;
    }
    return null;
  }

  ServerConfig? get activeConfig => configOf(activeServerId ?? '');

  ServerRuntime? get activeRuntime => runtimeOf(activeServerId ?? '');

  ServerStatus statusOf(String serverId) =>
      _runtime[serverId]?.status ?? ServerStatus.checking;

  String? statusMessageOf(String serverId) => _runtime[serverId]?.statusMessage;

  PageSnapshot<T>? currentPage<T>(String pageKey) {
    final id = activeServerId;
    if (id == null) return null;
    final value = _runtime[id]?.pages[pageKey];
    return value is PageSnapshot<T> ? value : null;
  }

  KoreApi apiFor(
    String serverId, {
    Duration timeout = const Duration(seconds: 15),
    ServerSession? session,
  }) {
    final config = configOf(serverId);
    if (config == null) throw StateError('找不到服务器 $serverId');
    final effectiveSession = session ?? _runtime[serverId]?.session;
    return KoreApi(
      config.baseUrl,
      transport: transportFactory(config.baseUrl, timeout: timeout),
      session: effectiveSession,
    );
  }

  /// 启动：读清单与会话，并行探测每台服务器（单台 4 秒超时，不互相阻塞）。
  Future<void> bootstrap() async {
    servers = await serverStore.loadServers();
    final savedActive = await serverStore.loadActiveId();
    activeServerId ??= servers.any((item) => item.id == savedActive)
        ? savedActive
        : (servers.isEmpty ? null : servers.first.id);
    themeMode = await themeStore.load() ?? ThemeMode.dark;
    _runtime.clear();
    for (final server in servers) {
      _runtime[server.id] = ServerRuntime(serverId: server.id);
    }
    bootstrapped = true;
    notifyListeners();

    await Future.wait(
      servers.map((server) async {
        final session = await sessionStore.load(server.origin);
        final runtime = _runtime[server.id];
        if (session != null &&
            runtime != null &&
            session.origin == server.origin) {
          runtime.session = session;
        }
      }),
    );
    notifyListeners();

    await Future.wait(servers.map((server) => _probe(server.id)));
  }

  /// 单台探测：200 → 在线；401 → 仅该台需要登录；网络/超时 → 离线。
  Future<void> _probe(String serverId) async {
    final config = configOf(serverId);
    final runtime = _runtime[serverId];
    if (config == null || runtime == null) return;
    runtime.status = ServerStatus.checking;
    runtime.statusMessage = null;
    notifyListeners();
    try {
      final api = apiFor(
        serverId,
        timeout: const Duration(seconds: 4),
        session: runtime.session,
      );
      await api.systemInfo();
      if (_runtime[serverId] == null) return;
      runtime.status = ServerStatus.online;
      if (runtime.session != null) {
        await loadManifest(serverId, quiet: true);
      }
    } on KoreApiError catch (error) {
      if (_runtime[serverId] == null) return;
      if (error.isUnauthorized) {
        await _markNeedsLogin(serverId, message: '会话已过期，请重新登录');
      } else {
        runtime.status = ServerStatus.offline;
        runtime.statusMessage = error.userMessage;
        notifyListeners();
      }
    }
  }

  Future<void> refreshServer(String serverId) async {
    await _probe(serverId);
    final runtime = _runtime[serverId];
    if (runtime != null &&
        runtime.status == ServerStatus.online &&
        runtime.session != null) {
      await loadManifest(serverId, quiet: true);
    }
  }

  /// 添加服务器：校验在 ServerStore，添加后立即探测。
  Future<ServerConfig> addServer(String label, String baseUrl) async {
    final id = ServerStore.nextId(servers);
    final config = ServerConfig(id: id, label: label, baseUrl: baseUrl);
    servers = await serverStore.add(config);
    final created = servers.firstWhere((item) => item.id == id);
    _runtime[id] = ServerRuntime(serverId: id);
    activeServerId ??= await serverStore.setActive(id);
    notifyListeners();
    await _probe(id);
    return created;
  }

  /// 编辑服务器：地址变化时清掉旧 origin 的会话，绝不把旧 cookie 带到新地址。
  Future<void> updateServer(String id, {String? label, String? baseUrl}) async {
    final old = configOf(id);
    if (old == null) return;
    final newUrl = baseUrl == null ? null : normalizeBaseUrl(baseUrl);
    final originChanged = newUrl != null && originOf(newUrl) != old.origin;
    if (originChanged) {
      await sessionStore.clear(old.origin);
      _runtime[id]?.session = null;
      _runtime[id]?.clearPages();
    }
    servers = await serverStore.update(id, label: label, baseUrl: baseUrl);
    notifyListeners();
    await _probe(id);
  }

  /// 删除服务器并清除其会话；其它服务器不受影响。
  Future<void> deleteServer(String id) async {
    final config = configOf(id);
    if (config == null) return;
    servers = await serverStore.remove(id);
    await sessionStore.clear(config.origin);
    _runtime.remove(id);
    activeServerId = await serverStore.loadActiveId();
    if (activeServerId != null &&
        !servers.any((item) => item.id == activeServerId)) {
      activeServerId = servers.isEmpty ? null : servers.first.id;
      await serverStore.setActive(activeServerId);
    }
    notifyListeners();
  }

  /// 显式回到服务器列表（不改动任何服务器的会话或状态）。
  void openServerList() {
    showServerList = true;
    notifyListeners();
  }

  Future<void> setActiveServer(String id) async {
    if (!servers.any((item) => item.id == id)) return;
    activeServerId = await serverStore.setActive(id);
    showServerList = false;
    notifyListeners();
    final runtime = _runtime[id];
    if (runtime != null && runtime.status == ServerStatus.checking) {
      await _probe(id);
    }
  }

  /// 登录：成功写按 origin 分区的安全存储、置在线并拉 manifest。
  Future<LoginResult> login(
    String serverId,
    String username,
    String password, {
    String captchaId = '',
    String captchaAnswer = '',
    String otp = '',
  }) async {
    final runtime = _runtime[serverId];
    if (configOf(serverId) == null || runtime == null) {
      return LoginResult.failed('找不到这台服务器，请返回列表重新选择');
    }
    runtime.status = ServerStatus.checking;
    notifyListeners();
    final api = apiFor(serverId);
    final result = await api.login(
      username,
      password,
      captchaId: captchaId,
      captchaAnswer: captchaAnswer,
      otp: otp,
    );
    if (!result.isSuccess) {
      runtime.status = ServerStatus.needsLogin;
      runtime.statusMessage = result.message.isEmpty
          ? '请重新输入账号口令'
          : result.message;
      notifyListeners();
      return result;
    }
    final snapshot = api.sessionSnapshot(username);
    if (snapshot == null) {
      runtime.status = ServerStatus.needsLogin;
      runtime.statusMessage = '服务器未下发会话凭据，请再试一次';
      notifyListeners();
      return LoginResult.failed('服务器未下发会话凭据，请再试一次');
    }
    await sessionStore.save(snapshot);
    runtime.session = snapshot;
    runtime.status = ServerStatus.online;
    runtime.statusMessage = null;
    runtime.clearPages();
    notifyListeners();
    await loadManifest(serverId);
    return result;
  }

  /// 加载并校验 panel-app.manifest；未装插件 → incompatible。
  Future<bool> loadManifest(String serverId, {bool quiet = false}) async {
    final config = configOf(serverId);
    final runtime = _runtime[serverId];
    if (config == null || runtime == null || runtime.session == null) {
      return false;
    }
    try {
      final api = apiFor(serverId, session: runtime.session);
      final manifest = await api.manifest();
      if (manifest.uiContract != KoreApi.uiContract) {
        runtime.status = ServerStatus.incompatible;
        runtime.manifestError =
            '面板契约不兼容：服务器提供 ${manifest.uiContract.isEmpty ? '（未声明）' : manifest.uiContract}，本客户端实现 ${KoreApi.uiContract}。请升级 App 或服务器插件。';
        notifyListeners();
        return false;
      }
      if (!_versionAtLeast(api.appVersion, manifest.minClientVersion)) {
        runtime.status = ServerStatus.incompatible;
        runtime.manifestError =
            'App 版本过低：插件要求 ≥ ${manifest.minClientVersion}，当前 ${api.appVersion}。请升级 App 后重试。';
        notifyListeners();
        return false;
      }
      runtime.manifest = manifest;
      runtime.manifestError = null;
      runtime.status = ServerStatus.online;
      runtime.statusMessage = null;
      notifyListeners();
      return true;
    } on KoreApiError catch (error) {
      if (error.isUnauthorized) {
        await _markNeedsLogin(serverId, message: '会话已过期，请重新登录');
        return false;
      }
      final missing =
          error.isNotFound ||
          error.status == 501 ||
          error.code == 'E_UNSUPPORTED' ||
          error.code == 'E_METHOD_NOT_FOUND' ||
          error.message.contains('panel-app');
      if (missing) {
        runtime.status = ServerStatus.incompatible;
        runtime.manifestError = '该服务器未安装 App 面板插件（panel-app），请先在服务器上安装';
        runtime.statusMessage = runtime.manifestError;
      } else if (!quiet) {
        runtime.manifestError = error.userMessage;
      }
      notifyListeners();
      return false;
    }
  }

  /// 只让这一台会话过期，绝不影响其它服务器。
  Future<void> _markNeedsLogin(
    String serverId, {
    String message = '请登录后再继续',
  }) async {
    final config = configOf(serverId);
    final runtime = _runtime[serverId];
    if (config == null || runtime == null) return;
    runtime.session = null;
    runtime.status = ServerStatus.needsLogin;
    runtime.statusMessage = message;
    runtime.manifest = null;
    runtime.clearPages();
    await sessionStore.clear(config.origin);
    notifyListeners();
  }

  Future<void> logout(String serverId) async {
    final config = configOf(serverId);
    final runtime = _runtime[serverId];
    if (config == null || runtime == null) return;
    try {
      final api = apiFor(serverId, session: runtime.session);
      await api.logout();
    } on KoreApiError catch (error) {
      runtime.statusMessage = '已清除本机登录状态（服务器退出提示：${error.userMessage}）';
    }
    await _markNeedsLogin(
      serverId,
      message: runtime.statusMessage ?? '已退出登录，重新登录后可继续',
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    await themeStore.save(mode);
    notifyListeners();
  }

  /// 供同库扩展通知界面刷新（ChangeNotifier.notifyListeners 为受保护成员）。
  void notifyChanged() => notifyListeners();

  /// 语义化版本比较：candidate >= minimum；缺最低版本时不拦。
  static bool versionAtLeast(String candidate, String minimum) =>
      _versionAtLeast(candidate, minimum);
}

bool _versionAtLeast(String candidate, String minimum) {
  (int, int, int)? parse(String raw) {
    final core = raw.trim().split('-').first;
    final parts = core.split('.');
    final major = int.tryParse(parts.first);
    if (major == null) return null;
    final minor = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    final patch = parts.length > 2 ? int.tryParse(parts[2]) ?? 0 : 0;
    return (major, minor, patch);
  }

  final min = parse(minimum);
  if (min == null) return true;
  final cur = parse(candidate);
  if (cur == null) return false;
  if (cur.$1 != min.$1) return cur.$1 > min.$1;
  if (cur.$2 != min.$2) return cur.$2 > min.$2;
  return cur.$3 >= min.$3;
}
