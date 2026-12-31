import 'models.dart';

/// 已安装插件的一行（GET /api/v1/plugins）。
class PluginItem {
  final String id;
  final String name;
  final String version;
  final String latestVersion;
  final String state;
  final bool enabled;
  final bool updateAvailable;
  final bool requiresRoot;

  const PluginItem({
    required this.id,
    required this.name,
    required this.version,
    required this.latestVersion,
    required this.state,
    required this.enabled,
    required this.updateAvailable,
    required this.requiresRoot,
  });

  factory PluginItem.fromJson(Map<String, dynamic> json) => PluginItem(
    id: jsonText(json, 'id'),
    name: jsonText(json, 'name').isEmpty
        ? jsonText(json, 'id')
        : jsonText(json, 'name'),
    version: jsonText(json, 'version'),
    latestVersion: jsonText(json, 'latest_version'),
    state: jsonText(json, 'state'),
    enabled: jsonBool(json, 'enabled'),
    updateAvailable: jsonBool(json, 'update_available'),
    requiresRoot:
        jsonBool(json, 'requires_root') ||
        asList(json['root_actions']).isNotEmpty,
  );

  bool get isRunning =>
      state == 'ready' || state == 'starting' || state == 'draining';
}

/// 商店索引条目（GET /api/v1/store/plugins）。
class StoreItem {
  final String id;
  final String name;
  final String version;
  final String depthLevel;
  final int sizeBytes;
  final String installedVersion;

  const StoreItem({
    required this.id,
    required this.name,
    required this.version,
    required this.depthLevel,
    required this.sizeBytes,
    required this.installedVersion,
  });

  bool get installed => installedVersion.isNotEmpty;
  bool get hasUpdate => installed && installedVersion != version;
}

/// 系统指标（GET /api/v1/system/metrics 与 monitor.system 合并后的显式模型）。
class SystemMetrics {
  final double cpuPct;
  final double memPct;
  final String memText;
  final double diskPct;
  final String diskText;
  final double load1;
  final double load5;
  final double load15;
  final int uptimeSec;
  final int cores;
  final int rssKib;
  final int goroutines;
  final int fds;

  const SystemMetrics({
    this.cpuPct = 0,
    this.memPct = 0,
    this.memText = '',
    this.diskPct = 0,
    this.diskText = '',
    this.load1 = 0,
    this.load5 = 0,
    this.load15 = 0,
    this.uptimeSec = 0,
    this.cores = 0,
    this.rssKib = 0,
    this.goroutines = 0,
    this.fds = 0,
  });

  static SystemMetrics fromKernel(Map<String, dynamic> json) {
    final used = jsonInt(json, 'disk_used_kib');
    final total = jsonInt(json, 'disk_total_kib');
    final diskPct = total == 0 ? 0.0 : used / total * 100.0;
    return SystemMetrics(
      cpuPct: jsonDouble(json, 'cpu_pct'),
      rssKib: jsonInt(json, 'rss_kib'),
      memText: '占用 ${formatKib(jsonInt(json, 'rss_kib'))}',
      diskPct: diskPct,
      diskText: '${formatKib(used)} / ${formatKib(total)}',
      load1: jsonDouble(json, 'load1'),
      uptimeSec: jsonInt(json, 'uptime_sec'),
      goroutines: jsonInt(json, 'goroutines'),
      fds: jsonInt(json, 'fds'),
    );
  }

  SystemMetrics mergePlugin(Map<String, dynamic> json) {
    final cpu = asMap(json['cpu']);
    final memory = asMap(json['memory']);
    final load = asMap(json['load']);
    final uptime = asMap(json['uptime']);
    final disks = asList(json['disks']);
    Map<String, dynamic>? disk;
    for (final item in disks) {
      final map = asMap(item);
      if (jsonText(map, 'mount') == '/') {
        disk = map;
        break;
      }
    }
    disk ??= disks.isEmpty ? null : asMap(disks.first);
    final usedHuman = jsonText(memory, 'used_human');
    final totalHuman = jsonText(memory, 'total_human');
    return copyWith(
      cpuPct: jsonDouble(cpu, 'usage_percent') > 0
          ? jsonDouble(cpu, 'usage_percent')
          : cpuPct,
      memPct: jsonDouble(memory, 'used_percent'),
      memText: usedHuman.isEmpty ? memText : '$usedHuman / $totalHuman',
      diskPct: disk == null ? diskPct : jsonDouble(disk, 'used_percent'),
      diskText: disk == null || jsonText(disk, 'used_human').isEmpty
          ? diskText
          : '${jsonText(disk, 'used_human')} / ${jsonText(disk, 'total_human')}',
      load1: jsonDouble(load, 'load1') > 0 ? jsonDouble(load, 'load1') : load1,
      load5: jsonDouble(load, 'load5'),
      load15: jsonDouble(load, 'load15'),
      uptimeSec: jsonInt(uptime, 'uptime_s') > 0
          ? jsonInt(uptime, 'uptime_s')
          : uptimeSec,
      cores: jsonInt(cpu, 'cores'),
    );
  }

  SystemMetrics copyWith({
    double? cpuPct,
    double? memPct,
    String? memText,
    double? diskPct,
    String? diskText,
    double? load1,
    double? load5,
    double? load15,
    int? uptimeSec,
    int? cores,
    int? rssKib,
    int? goroutines,
    int? fds,
  }) => SystemMetrics(
    cpuPct: cpuPct ?? this.cpuPct,
    memPct: memPct ?? this.memPct,
    memText: memText ?? this.memText,
    diskPct: diskPct ?? this.diskPct,
    diskText: diskText ?? this.diskText,
    load1: load1 ?? this.load1,
    load5: load5 ?? this.load5,
    load15: load15 ?? this.load15,
    uptimeSec: uptimeSec ?? this.uptimeSec,
    cores: cores ?? this.cores,
    rssKib: rssKib ?? this.rssKib,
    goroutines: goroutines ?? this.goroutines,
    fds: fds ?? this.fds,
  );
}

/// 概览页聚合数据。
class OverviewData {
  final String version;
  final String os;
  final String arch;
  final String kernel;
  final int pluginCount;
  final int enabledPlugins;
  final int runningPlugins;
  final SystemMetrics metrics;
  final List<String> warnings;

  const OverviewData({
    required this.version,
    required this.os,
    required this.arch,
    required this.kernel,
    required this.pluginCount,
    required this.enabledPlugins,
    required this.runningPlugins,
    required this.metrics,
    this.warnings = const [],
  });
}

/// 监控页数据。
class MonitorData {
  final SystemMetrics metrics;
  final List<double> cpuHistory;
  final List<double> memHistory;
  final String note;

  const MonitorData({
    required this.metrics,
    this.cpuHistory = const [],
    this.memHistory = const [],
    this.note = '',
  });
}

/// 日志来源与尾部行。
class LogSource {
  final String name;
  final String file;
  final String type;
  final bool readable;
  final int sizeBytes;

  const LogSource({
    required this.name,
    required this.file,
    required this.type,
    required this.readable,
    required this.sizeBytes,
  });

  factory LogSource.fromJson(Map<String, dynamic> json) => LogSource(
    name: jsonText(json, 'name'),
    file: jsonText(json, 'file'),
    type: jsonText(json, 'type'),
    readable: jsonBool(json, 'readable'),
    sizeBytes: jsonInt(json, 'size_bytes'),
  );
}

class LogLine {
  final String text;
  final String time;
  final String level;

  const LogLine({required this.text, required this.time, required this.level});

  factory LogLine.fromJson(Map<String, dynamic> json) => LogLine(
    text: jsonText(json, 'text'),
    time: jsonText(json, 'time'),
    level: jsonText(json, 'level'),
  );
}

class LogsData {
  final bool pluginReady;
  final List<LogSource> sources;
  final List<LogLine> lines;
  final String note;
  final String? selectedSource;

  const LogsData({
    required this.pluginReady,
    required this.sources,
    required this.lines,
    this.note = '',
    this.selectedSource,
  });
}

/// 健康页摘要。
class HealthData {
  final String version;
  final String osText;
  final String kernel;
  final String cgroupText;
  final String securityText;
  final String demotionText;
  final String supervisorText;
  final String pluginsText;
  final List<String> warnings;

  const HealthData({
    required this.version,
    required this.osText,
    required this.kernel,
    required this.cgroupText,
    required this.securityText,
    required this.demotionText,
    required this.supervisorText,
    required this.pluginsText,
    this.warnings = const [],
  });
}

/// 设置页的服务器会话信息（不含凭据）。
class SettingsData {
  final bool authenticated;
  final String username;
  final String expiresAt;

  const SettingsData({
    required this.authenticated,
    required this.username,
    required this.expiresAt,
  });
}

/// 把 KiB 压成可读容量。
String formatKib(int kib) {
  if (kib <= 0) return '0 B';
  if (kib < 1024) return '$kib KiB';
  final mib = kib / 1024;
  if (mib < 1024) return '${mib.toStringAsFixed(1)} MiB';
  return '${(mib / 1024).toStringAsFixed(2)} GiB';
}

/// 把运行秒数压成可读时长。
String formatUptime(int seconds) {
  if (seconds <= 0) return '未知';
  final days = seconds ~/ 86400;
  final hours = (seconds % 86400) ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  if (days > 0) return '$days 天 $hours 小时';
  if (hours > 0) return '$hours 小时 $minutes 分';
  if (minutes > 0) return '$minutes 分钟';
  return '$seconds 秒';
}

/// 按 0–100 钳制百分比。
double clampPercent(double value) =>
    value < 0 ? 0 : (value > 100 ? 100 : value);
