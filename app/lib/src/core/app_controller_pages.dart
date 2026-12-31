part of 'app_controller.dart';

/// 7 页数据加载；每个快照都带 serverId，写入前核对，避免切服务器后串台。
extension AppControllerPages on AppController {
  PageSnapshot<T> _begin<T>(String serverId, String key) {
    final runtime = _runtime[serverId];
    final previous = runtime?.pages[key];
    final snapshot = PageSnapshot<T>(
      serverId: serverId,
      pageKey: key,
      loading: true,
      data: previous is PageSnapshot<T> ? previous.data : null,
    );
    runtime?.pages[key] = snapshot;
    notifyChanged();
    return snapshot;
  }

  void _setData<T>(String serverId, String key, T data, {String? notice}) {
    final runtime = _runtime[serverId];
    final current = runtime?.pages[key];
    if (runtime == null || current == null || current.serverId != serverId) {
      return;
    }
    runtime.pages[key] = PageSnapshot<T>(
      serverId: serverId,
      pageKey: key,
      data: data,
      notice: notice,
    );
    notifyChanged();
  }

  Future<void> _fail<T>(String serverId, String key, KoreApiError error) async {
    if (error.isUnauthorized) {
      await _markNeedsLogin(serverId, message: '会话已过期，请重新登录');
      return;
    }
    final runtime = _runtime[serverId];
    final current = runtime?.pages[key];
    if (runtime == null || current == null || current.serverId != serverId) {
      return;
    }
    runtime.pages[key] = PageSnapshot<T>(
      serverId: serverId,
      pageKey: key,
      error: error.userMessage,
    );
    notifyChanged();
  }

  Future<void> loadOverview(String serverId) async {
    final runtime = _runtime[serverId];
    if (runtime?.session == null) return;
    _begin<OverviewData>(serverId, 'overview');
    try {
      final api = apiFor(serverId);
      final info = await api.systemInfo();
      final warnings = <String>[];
      List<PluginItem> plugins = const [];
      try {
        plugins = await api.plugins();
      } on KoreApiError catch (error) {
        warnings.add('插件列表暂不可用：${error.userMessage}');
      }
      SystemMetrics metrics = const SystemMetrics();
      try {
        metrics = SystemMetrics.fromKernel(await api.systemMetrics());
      } on KoreApiError catch (error) {
        warnings.add('系统指标暂不可用：${error.userMessage}');
      }
      _setData(
        serverId,
        'overview',
        OverviewData(
          version: jsonText(info, 'version'),
          os: jsonText(info, 'os'),
          arch: jsonText(info, 'arch'),
          kernel: jsonText(info, 'kernel'),
          pluginCount: plugins.length,
          enabledPlugins: plugins.where((item) => item.enabled).length,
          runningPlugins: plugins.where((item) => item.isRunning).length,
          metrics: metrics,
          warnings: warnings,
        ),
      );
    } on KoreApiError catch (error) {
      await _fail<OverviewData>(serverId, 'overview', error);
    } on StateError {
      // 服务器已在请求期间删除。
    }
  }

  Future<void> loadPlugins(String serverId) async {
    if (_runtime[serverId]?.session == null) return;
    _begin<List<PluginItem>>(serverId, 'plugins');
    try {
      _setData(serverId, 'plugins', await apiFor(serverId).plugins());
    } on KoreApiError catch (error) {
      await _fail<List<PluginItem>>(serverId, 'plugins', error);
    } on StateError {
      // 服务器已在请求期间删除，忽略过期结果。
    }
  }

  Future<void> togglePlugin(
    String serverId,
    String pluginId,
    bool enabled,
  ) async {
    if (_runtime[serverId]?.session == null) return;
    _begin<List<PluginItem>>(serverId, 'plugins');
    try {
      await apiFor(serverId).setPluginEnabled(pluginId, enabled);
      await loadPlugins(serverId);
    } on KoreApiError catch (error) {
      await _fail<List<PluginItem>>(serverId, 'plugins', error);
    } on StateError {
      // 服务器已在请求期间删除，忽略过期结果。
    }
  }

  Future<void> loadStore(String serverId) async {
    if (_runtime[serverId]?.session == null) return;
    _begin<List<StoreItem>>(serverId, 'store');
    try {
      _setData(serverId, 'store', await apiFor(serverId).storePlugins());
    } on KoreApiError catch (error) {
      await _fail<List<StoreItem>>(serverId, 'store', error);
    } on StateError {
      // 服务器已在请求期间删除，忽略过期结果。
    }
  }

  Future<void> loadMonitor(String serverId) async {
    if (_runtime[serverId]?.session == null) return;
    _begin<MonitorData>(serverId, 'monitor');
    try {
      final api = apiFor(serverId);
      final kernel = await api.systemMetrics();
      var metrics = SystemMetrics.fromKernel(kernel);
      final notes = <String>[];
      Map<String, dynamic> plugin = {};
      try {
        plugin = await api.monitorSystem();
        metrics = metrics.mergePlugin(plugin);
      } on KoreApiError catch (error) {
        notes.add('monitor 插件暂不可用：${error.userMessage}');
      }
      final history = asMap(plugin['history']);
      _setData(
        serverId,
        'monitor',
        MonitorData(
          metrics: metrics,
          cpuHistory: _numbers(history['cpu_percent']),
          memHistory: _numbers(history['memory_percent']),
          note: notes.isEmpty ? '数据来源：系统指标 + monitor 插件' : notes.join('；'),
        ),
      );
    } on KoreApiError catch (error) {
      await _fail<MonitorData>(serverId, 'monitor', error);
    } on StateError {
      // 服务器已在请求期间删除，忽略过期结果。
    }
  }

  Future<void> loadLogs(
    String serverId, {
    String? source,
    int lines = 80,
  }) async {
    if (_runtime[serverId]?.session == null) return;
    _begin<LogsData>(serverId, 'logs');
    try {
      final api = apiFor(serverId);
      final installed = await api.plugins();
      final ready = installed.any((item) => item.id == 'logs' && item.enabled);
      if (!ready) {
        _setData(
          serverId,
          'logs',
          const LogsData(
            pluginReady: false,
            sources: [],
            lines: [],
            note: 'logs 插件未安装或未启用，请先在「插件」页启用或安装后再查看日志',
          ),
        );
        return;
      }
      final sources = await api.logsSources();
      final selected =
          source != null && sources.any((item) => item.name == source)
          ? source
          : (sources.isEmpty ? '' : sources.first.name);
      final rows = selected.isEmpty
          ? <LogLine>[]
          : await api.logsTail(selected, lines);
      _setData(
        serverId,
        'logs',
        LogsData(
          pluginReady: true,
          sources: sources,
          lines: rows,
          selectedSource: selected,
          note: sources.isEmpty
              ? '暂未发现可读取的日志来源'
              : '已读取 $selected 的最近 ${rows.length} 行',
        ),
      );
    } on KoreApiError catch (error) {
      await _fail<LogsData>(serverId, 'logs', error);
    } on StateError {
      // 服务器已在请求期间删除，忽略过期结果。
    }
  }

  Future<void> loadHealth(String serverId) async {
    if (_runtime[serverId]?.session == null) return;
    _begin<HealthData>(serverId, 'health');
    try {
      final api = apiFor(serverId);
      final info = await api.systemInfo();
      final warnings = asList(info['warnings'])
          .map((e) => e.toString())
          .toList();
      final demotion = asMap(info['demotion']);
      final supervisor = asMap(info['supervisor']);
      List<PluginItem> plugins = const [];
      try {
        plugins = await api.plugins();
      } on KoreApiError catch (error) {
        warnings.add('插件摘要不可用：${error.userMessage}');
      }
      final cgroup = jsonText(info, 'cgroup_mode');
      final selinux = jsonText(info, 'selinux');
      _setData(
        serverId,
        'health',
        HealthData(
          version: jsonText(info, 'version'),
          osText:
              '${jsonText(info, 'os')} ${jsonText(info, 'os_version')} / ${jsonText(info, 'arch')}'
                  .trim(),
          kernel: jsonText(info, 'kernel'),
          cgroupText:
              '${cgroup.isEmpty ? '未知' : cgroup} · 委派${jsonBool(info, 'delegation') ? '可写' : '不可写'}',
          securityText:
              'SELinux ${selinux.isEmpty ? '未知' : selinux} · systemd ${jsonBool(info, 'systemd') ? '可用' : '不可用'}',
          demotionText: jsonBool(demotion, 'enabled') ? '已生效' : '未生效（降级运行）',
          supervisorText:
              '常驻 ${jsonInt(supervisor, 'resident')} / 上限 ${jsonInt(supervisor, 'resident_max')}',
          pluginsText:
              '共 ${plugins.length} · 启用 ${plugins.where((p) => p.enabled).length} · 异常 ${plugins.where((p) => !p.isRunning && p.enabled).length}',
          warnings: warnings,
        ),
      );
    } on KoreApiError catch (error) {
      await _fail<HealthData>(serverId, 'health', error);
    } on StateError {
      // 服务器已在请求期间删除，忽略过期结果。
    }
  }

  Future<void> loadSettings(String serverId) async {
    if (_runtime[serverId]?.session == null) return;
    _begin<SettingsData>(serverId, 'settings');
    try {
      final value = await apiFor(serverId).session();
      _setData(
        serverId,
        'settings',
        SettingsData(
          authenticated: jsonBool(value, 'authenticated'),
          username: _runtime[serverId]?.session?.username ?? '',
          expiresAt: jsonText(value, 'expires_at'),
        ),
      );
    } on KoreApiError catch (error) {
      await _fail<SettingsData>(serverId, 'settings', error);
    } on StateError {
      // 服务器已在请求期间删除，忽略过期结果。
    }
  }
}

List<double> _numbers(dynamic raw) =>
    asList(raw).map((item) => item is num ? item.toDouble() : 0.0).toList();
