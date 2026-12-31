import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/page_models.dart';
import 'theme.dart';
import 'widgets.dart';

/// 概览：系统信息 + CPU / 内存 / 磁盘 / 运行时长 + 插件计数。
class OverviewPage extends StatefulWidget {
  final AppController controller;
  final String serverId;

  const OverviewPage({
    super.key,
    required this.controller,
    required this.serverId,
  });

  @override
  State<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends State<OverviewPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.loadOverview(widget.serverId);
    });
  }

  @override
  void didUpdateWidget(covariant OverviewPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.serverId != widget.serverId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.controller.loadOverview(widget.serverId);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.controller.currentPage<OverviewData>('overview');
    final data = snapshot?.data;
    if (snapshot?.error != null && data == null) {
      return KoreStateBox(
        icon: Icons.error_outline,
        title: '概览加载失败',
        message: '${snapshot!.error}。请检查服务器是否运行，或点下方按钮重试。',
        actionLabel: '重新加载',
        onAction: () => widget.controller.loadOverview(widget.serverId),
      );
    }
    if (data == null) {
      return const KoreStateBox(
        compact: true,
        icon: Icons.hourglass_top_outlined,
        title: '正在加载概览…',
      );
    }
    final m = data.metrics;
    return RefreshIndicator(
      onRefresh: () => widget.controller.loadOverview(widget.serverId),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          KorePageHeader(
            title: '系统概览',
            subtitle:
                'kore ${data.version.isEmpty ? '版本未知' : data.version} · ${data.os} ${data.arch}',
            trailing: IconButton(
              tooltip: '刷新概览',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(
                minWidth: KoreTokens.touch,
                minHeight: KoreTokens.touch,
              ),
              icon: const Icon(Icons.refresh_outlined, size: 20),
              onPressed: () => widget.controller.loadOverview(widget.serverId),
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final cross = constraints.maxWidth >= 600 ? 4 : 2;
              return GridView.count(
                crossAxisCount: cross,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: cross == 4 ? 1.55 : 1.42,
                children: [
                  KoreMetricCard(
                    label: 'CPU',
                    value: '${m.cpuPct.toStringAsFixed(1)}%',
                    caption: m.cores > 0 ? '${m.cores} 核' : '当前占用',
                    progress: clampPercent(m.cpuPct) / 100,
                    accent: KoreTokens.primary(context),
                  ),
                  KoreMetricCard(
                    label: '内存',
                    value: '${m.memPct.toStringAsFixed(1)}%',
                    caption: m.memText.isEmpty
                        ? '占用 ${formatKib(m.rssKib)}'
                        : m.memText,
                    progress: clampPercent(m.memPct) / 100,
                    accent: KoreTokens.info(context),
                  ),
                  KoreMetricCard(
                    label: '磁盘',
                    value: '${m.diskPct.toStringAsFixed(1)}%',
                    caption: m.diskText.isEmpty ? '暂无数据' : m.diskText,
                    progress: clampPercent(m.diskPct) / 100,
                    accent: KoreTokens.success(context),
                  ),
                  KoreMetricCard(
                    label: '已运行',
                    value: formatUptime(m.uptimeSec),
                    caption: '平均负载 ${m.load1.toStringAsFixed(2)}',
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          KoreCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('服务器信息', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 6),
                const Divider(),
                KoreInfoRow(
                  label: '内核',
                  value: data.kernel.isEmpty ? '未知' : data.kernel,
                ),
                KoreInfoRow(
                  label: '已装插件',
                  value:
                      '${data.pluginCount} 个（启用 ${data.enabledPlugins} · 运行 ${data.runningPlugins}）',
                ),
                KoreInfoRow(
                  label: '进程 / 句柄',
                  value: '${m.goroutines} / ${m.fds}',
                ),
              ],
            ),
          ),
          if (snapshot!.notice != null && snapshot.notice!.isNotEmpty) ...[
            const SizedBox(height: 12),
            _NoticeBar(text: snapshot.notice!),
          ],
          if (data.warnings.isNotEmpty) ...[
            const SizedBox(height: 12),
            _NoticeBar(text: data.warnings.join('；')),
          ],
        ],
      ),
    );
  }
}

class _NoticeBar extends StatelessWidget {
  final String text;

  const _NoticeBar({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: KoreTokens.bg2(context),
        borderRadius: BorderRadius.circular(KoreTokens.radiusControl),
        border: Border.all(
          color: KoreTokens.warning(context).withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline,
            size: 16,
            color: KoreTokens.warning(context),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.5,
                color: KoreTokens.text2(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
