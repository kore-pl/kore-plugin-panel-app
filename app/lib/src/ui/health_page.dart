import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/page_models.dart';
import 'home_shell.dart';
import 'theme.dart';
import 'widgets.dart';

/// 系统体检：system/info + plugins 的运行摘要与告警。
class HealthPage extends StatefulWidget {
  final AppController controller;
  final String serverId;

  const HealthPage({
    super.key,
    required this.controller,
    required this.serverId,
  });

  @override
  State<HealthPage> createState() => _HealthPageState();
}

class _HealthPageState extends State<HealthPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.loadHealth(widget.serverId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.controller.currentPage<HealthData>('health');
    final data = snapshot?.data;
    return KoreSubPage(
      title: '系统体检',
      actions: [
        IconButton(
          tooltip: '重新体检',
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(
            minWidth: KoreTokens.touch,
            minHeight: KoreTokens.touch,
          ),
          icon: const Icon(Icons.refresh_outlined, size: 20),
          onPressed: () => widget.controller.loadHealth(widget.serverId),
        ),
      ],
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (snapshot?.error != null && data == null)
            KoreStateBox(
              icon: Icons.error_outline,
              title: '体检信息加载失败',
              message: '${snapshot!.error}。请检查服务器连接后重试。',
              actionLabel: '重新加载',
              onAction: () => widget.controller.loadHealth(widget.serverId),
            )
          else if (data == null)
            const KoreStateBox(
              compact: true,
              icon: Icons.hourglass_top_outlined,
              title: '正在生成体检摘要…',
            )
          else ...[
            KoreCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        size: 20,
                        color: KoreTokens.success(context),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'kore ${data.version}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Divider(),
                  KoreInfoRow(label: '系统', value: data.osText),
                  KoreInfoRow(
                    label: '内核',
                    value: data.kernel.isEmpty ? '未知' : data.kernel,
                  ),
                  KoreInfoRow(label: '资源组', value: data.cgroupText),
                  KoreInfoRow(label: '安全模块', value: data.securityText),
                  KoreInfoRow(label: '权限降级', value: data.demotionText),
                  KoreInfoRow(label: '调度', value: data.supervisorText),
                  KoreInfoRow(label: '插件', value: data.pluginsText),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (data.warnings.isEmpty)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: KoreTokens.accentSoft(context),
                  borderRadius: BorderRadius.circular(KoreTokens.radiusControl),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      size: 18,
                      color: KoreTokens.success(context),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '未发现服务器返回的异常提示。',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              )
            else
              KoreCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('需要留意', style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 8),
                    ...data.warnings.map(
                      (warning) => Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.warning_amber_outlined,
                              size: 16,
                              color: KoreTokens.warning(context),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                warning,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.5,
                                  color: KoreTokens.text2(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
