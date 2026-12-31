part of 'kore_api.dart';

/// 7 页子集与 panel-app 契约所需的全部 API 端点。
extension KoreApiPages on KoreApi {
  /// 当前会话是否有效：{authenticated, expires_at}。
  Future<Map<String, dynamic>> session() async =>
      asMap(await get('/api/v1/auth/session'));

  /// 登出：无论服务端结果如何都清掉本服务器 cookie。
  Future<void> logout() async {
    try {
      await postEmpty('/api/v1/auth/logout');
    } finally {
      clearCookies();
    }
  }

  /// 系统与版本信息。
  Future<Map<String, dynamic>> systemInfo() async =>
      asMap(await get('/api/v1/system/info'));

  /// 已安装插件清单。
  Future<List<PluginItem>> plugins() async {
    final value = asMap(await get('/api/v1/plugins'));
    return asList(value['plugins'])
        .map((item) => PluginItem.fromJson(asMap(item)))
        .toList();
  }

  /// 启用或停用插件（写操作，调用方先确认）。
  Future<void> setPluginEnabled(String id, bool enabled) async {
    await postJson('/api/v1/plugins/$id/${enabled ? 'enable' : 'disable'}');
  }

  /// 商店插件索引 + 已安装标记；v1 只读，不提供安装入口。
  Future<List<StoreItem>> storePlugins() async {
    final index = asMap(await get('/api/v1/store/plugins'));
    final installed = await plugins();
    return asList(index['plugins']).map((item) {
      final row = asMap(item);
      final id = jsonText(row, 'id');
      final local = installed.where((plugin) => plugin.id == id).firstOrNull;
      return StoreItem(
        id: id,
        name: jsonText(row, 'name').isEmpty ? id : jsonText(row, 'name'),
        version: jsonText(row, 'version'),
        depthLevel: jsonText(row, 'depth_level'),
        sizeBytes: jsonInt(row, 'size_bytes'),
        installedVersion: local?.version ?? '',
      );
    }).toList();
  }

  /// 内核系统指标。
  Future<Map<String, dynamic>> systemMetrics() async =>
      asMap(await get('/api/v1/system/metrics'));

  /// 调用插件方法；fullMethod 已带插件域前缀，如 panel-app.manifest。
  Future<dynamic> invoke(
    String plugin,
    String fullMethod, [
    Map<String, dynamic>? body,
  ]) => postJson(
    '/api/v1/invoke/$plugin/$fullMethod',
    body ?? <String, dynamic>{},
  );

  /// App 面板插件契约。
  Future<ManifestInfo> manifest() async => ManifestInfo.fromJson(
    asMap(await invoke('panel-app', 'panel-app.manifest')),
  );

  /// 监控插件系统详情（含历史曲线）。
  Future<Map<String, dynamic>> monitorSystem({int historyPoints = 60}) async =>
      asMap(
        await invoke('monitor', 'monitor.system', {
          'history_points': historyPoints,
        }),
      );

  /// 日志来源列表；调用前先确认 logs 插件已装且启用。
  Future<List<LogSource>> logsSources() async {
    final value = asMap(await invoke('logs', 'logs.sources'));
    return asList(value['sources'])
        .map((item) => LogSource.fromJson(asMap(item)))
        .toList();
  }

  /// 读取指定来源的尾部日志。
  Future<List<LogLine>> logsTail(
    String source,
    int lines, {
    String keyword = '',
  }) async {
    final value = asMap(
      await invoke('logs', 'logs.tail', {
        'source': source,
        'lines': lines,
        'keyword': keyword,
      }),
    );
    return asList(value['entries'])
        .map((item) => LogLine.fromJson(asMap(item)))
        .toList();
  }
}
