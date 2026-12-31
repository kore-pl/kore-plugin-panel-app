import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// 服务器清单存储抽象；CRUD 校验在基类里统一，便于注入与测试。
abstract class ServerStore {
  static const String serversKey = 'kore.servers.v1';
  static const String activeKey = 'kore.activeServer.v1';
  static const int maxServers = 20;

  Future<List<ServerConfig>> loadServers();
  Future<void> saveServers(List<ServerConfig> servers);
  Future<String?> loadActiveId();
  Future<void> saveActiveId(String? id);

  /// 新增一台服务器；返回更新后的完整清单。
  Future<List<ServerConfig>> add(ServerConfig config) async {
    final servers = await loadServers();
    final idError = ServerConfig.validateId(config.id);
    if (idError != null) throw FormatException(idError);
    final labelError = ServerConfig.validateLabel(config.label);
    if (labelError != null) throw FormatException(labelError);
    final urlError = ServerConfig.validateBaseUrl(config.baseUrl);
    if (urlError != null) throw FormatException(urlError);
    if (servers.length >= maxServers) {
      throw FormatException('最多可添加 $maxServers 台服务器，请先删除不再使用的服务器');
    }
    final normalized = normalizeBaseUrl(config.baseUrl);
    if (servers.any((item) => item.id == config.id)) {
      throw const FormatException('这个编号已被使用，请换一个编号');
    }
    if (servers.any((item) => originOf(item.baseUrl) == originOf(normalized))) {
      throw const FormatException('该服务器地址已在列表中，请直接编辑已有服务器');
    }
    final next = [
      ...servers,
      ServerConfig(
        id: config.id,
        label: config.label.trim(),
        baseUrl: normalized,
      ),
    ];
    await saveServers(next);
    return next;
  }

  /// 编辑名称或地址；地址变化时不允许与另一台重复。
  Future<List<ServerConfig>> update(
    String id, {
    String? label,
    String? baseUrl,
  }) async {
    final servers = await loadServers();
    final index = servers.indexWhere((item) => item.id == id);
    if (index < 0) throw const FormatException('找不到这台服务器，请刷新列表后重试');
    final nextLabel = label == null ? servers[index].label : label.trim();
    final labelError = ServerConfig.validateLabel(nextLabel);
    if (labelError != null) throw FormatException(labelError);
    final normalized = baseUrl == null
        ? servers[index].baseUrl
        : normalizeBaseUrl(baseUrl);
    final urlError = ServerConfig.validateBaseUrl(normalized);
    if (urlError != null) throw FormatException(urlError);
    if (servers.any(
      (item) => item.id != id && originOf(item.baseUrl) == originOf(normalized),
    )) {
      throw const FormatException('该服务器地址已属于另一台服务器，请填写其它地址');
    }
    final next = List<ServerConfig>.from(servers);
    next[index] = ServerConfig(id: id, label: nextLabel, baseUrl: normalized);
    await saveServers(next);
    return next;
  }

  /// 删除服务器；会话由上层按 origin 单独清除。
  Future<List<ServerConfig>> remove(String id) async {
    final servers = await loadServers();
    final next = servers.where((item) => item.id != id).toList();
    if (next.length == servers.length) {
      throw const FormatException('找不到这台服务器，请刷新列表后重试');
    }
    await saveServers(next);
    final active = await loadActiveId();
    if (active == id) {
      await saveActiveId(next.isEmpty ? null : next.first.id);
    }
    return next;
  }

  /// 激活服务器；id 必须存在于清单。
  Future<String?> setActive(String? id) async {
    if (id == null) {
      await saveActiveId(null);
      return null;
    }
    final servers = await loadServers();
    if (!servers.any((item) => item.id == id)) {
      throw const FormatException('找不到这台服务器，请先添加后再切换');
    }
    await saveActiveId(id);
    return id;
  }

  /// 生成不冲突的简短编号（s1…s20）。
  static String nextId(Iterable<ServerConfig> servers) {
    for (var i = 1; i <= maxServers; i++) {
      final candidate = 's$i';
      if (!servers.any((item) => item.id == candidate)) return candidate;
    }
    return 'server';
  }
}

/// SharedPreferences 实现；JSON 损坏时按空清单处理，不让启动卡死。
class SharedPrefsServerStore extends ServerStore {
  final SharedPreferences _prefs;

  SharedPrefsServerStore(this._prefs);

  static Future<SharedPrefsServerStore> create() async =>
      SharedPrefsServerStore(await SharedPreferences.getInstance());

  @override
  Future<List<ServerConfig>> loadServers() async {
    final raw = _prefs.getString(ServerStore.serversKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ServerConfig.fromJson)
          // 损坏条目（非法 origin / 编号 / 名称）在启动时自愈剔除，避免探测崩溃。
          .where(
            (item) =>
                ServerConfig.validateId(item.id) == null &&
                ServerConfig.validateLabel(item.label) == null &&
                ServerConfig.validateBaseUrl(item.baseUrl) == null &&
                originOf(item.baseUrl).isNotEmpty,
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> saveServers(List<ServerConfig> servers) async {
    final raw = jsonEncode(servers.map((item) => item.toJson()).toList());
    await _prefs.setString(ServerStore.serversKey, raw);
  }

  @override
  Future<String?> loadActiveId() async =>
      _prefs.getString(ServerStore.activeKey);

  @override
  Future<void> saveActiveId(String? id) async {
    if (id == null) {
      await _prefs.remove(ServerStore.activeKey);
    } else {
      await _prefs.setString(ServerStore.activeKey, id);
    }
  }
}

/// 内存实现（控件测试 / E2E 注入）。
class MemoryServerStore extends ServerStore {
  List<ServerConfig> _servers;
  String? _activeId;

  MemoryServerStore({List<ServerConfig>? initial, this._activeId})
    : _servers = List<ServerConfig>.from(initial ?? const []);

  @override
  Future<List<ServerConfig>> loadServers() async => List.unmodifiable(_servers);

  @override
  Future<void> saveServers(List<ServerConfig> servers) async =>
      _servers = List<ServerConfig>.from(servers);

  @override
  Future<String?> loadActiveId() async => _activeId;

  @override
  Future<void> saveActiveId(String? id) async => _activeId = id;
}
