import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/page_models.dart';
import 'theme.dart';
import 'widgets.dart';

/// 监控：系统指标与 monitor 插件历史曲线（只读 + 手动刷新）。
class MonitorPage extends StatefulWidget {
  final AppController controller;
  final String serverId;

  const MonitorPage({
    super.key,
    required this.controller,
    required this.serverId,
  });

  @override
  State<MonitorPage> createState() => _MonitorPageState();
}

class _MonitorPageState extends State<MonitorPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.loadMonitor(widget.serverId);
    });
  }

  @override
  void didUpdateWidget(covariant MonitorPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.serverId != widget.serverId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.controller.loadMonitor(widget.serverId);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.controller.currentPage<MonitorData>('monitor');
    final data = snapshot?.data;
    if (snapshot?.error != null && data == null) {
      return KoreStateBox(
        icon: Icons.error_outline,
        title: '监控数据加载失败',
        message: '${snapshot!.error}。请检查服务器连接后重试。',
        actionLabel: '重新加载',
        onAction: () => widget.controller.loadMonitor(widget.serverId),
      );
    }
    if (data == null) {
      return const KoreStateBox(
        compact: true,
        icon: Icons.hourglass_top_outlined,
        title: '正在加载监控…',
      );
    }
    final m = data.metrics;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        KorePageHeader(
          title: '系统监控',
          subtitle:
              '平均负载 ${m.load1.toStringAsFixed(2)} / ${m.load5.toStringAsFixed(2)} / ${m.load15.toStringAsFixed(2)}',
          trailing: IconButton(
            tooltip: '刷新监控',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(
              minWidth: KoreTokens.touch,
              minHeight: KoreTokens.touch,
            ),
            icon: const Icon(Icons.refresh_outlined, size: 20),
            onPressed: () => widget.controller.loadMonitor(widget.serverId),
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final cross = constraints.maxWidth >= 600 ? 3 : 2;
            return GridView.count(
              crossAxisCount: cross,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.5,
              children: [
                KoreMetricCard(
                  label: 'CPU 使用率',
                  value: '${m.cpuPct.toStringAsFixed(1)}%',
                  caption: m.cores > 0 ? '${m.cores} 核' : '实时',
                  progress: clampPercent(m.cpuPct) / 100,
                  accent: KoreTokens.primary(context),
                ),
                KoreMetricCard(
                  label: '内存使用率',
                  value: '${m.memPct.toStringAsFixed(1)}%',
                  caption: m.memText.isEmpty
                      ? '占用 ${formatKib(m.rssKib)}'
                      : m.memText,
                  progress: clampPercent(m.memPct) / 100,
                  accent: KoreTokens.info(context),
                ),
                KoreMetricCard(
                  label: '磁盘使用率',
                  value: '${m.diskPct.toStringAsFixed(1)}%',
                  caption: m.diskText.isEmpty ? '暂无数据' : m.diskText,
                  progress: clampPercent(m.diskPct) / 100,
                  accent: KoreTokens.success(context),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        if (data.cpuHistory.isNotEmpty || data.memHistory.isNotEmpty)
          KoreCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('CPU 历史趋势', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 12),
                SizedBox(
                  height: 96,
                  child: CustomPaint(
                    painter: _Sparkline(
                      values: data.cpuHistory,
                      color: KoreTokens.primary(context),
                    ),
                  ),
                ),
                if (data.memHistory.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text('内存历史趋势', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 96,
                    child: CustomPaint(
                      painter: _Sparkline(
                        values: data.memHistory,
                        color: KoreTokens.info(context),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          )
        else
          KoreStateBox(
            compact: true,
            icon: Icons.show_chart_outlined,
            title: '暂无历史曲线',
            message: 'monitor 插件未安装或未返回历史数据；上方实时指标仍可正常查看。',
          ),
        if (data.note.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(data.note, style: Theme.of(context).textTheme.bodySmall),
        ],
      ],
    );
  }
}

/// 轻量趋势线：按 0–100 归一化，不引图表依赖。
class _Sparkline extends CustomPainter {
  final List<double> values;
  final Color color;

  _Sparkline({required this.values, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final capped = values.length > 60
        ? values.sublist(values.length - 60)
        : values;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final points = <Offset>[];
    for (var i = 0; i < capped.length; i++) {
      final x = i / (capped.length - 1) * size.width;
      final y = size.height - (clampPercent(capped[i]) / 100) * size.height;
      points.add(Offset(x, y));
    }
    canvas.drawPath(Path()..addPolygon(points, false), paint);
  }

  @override
  bool shouldRepaint(covariant _Sparkline oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}
