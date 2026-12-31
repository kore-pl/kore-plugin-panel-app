import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/kore_api.dart';
import 'health_page.dart';
import 'logs_page.dart';
import 'settings_page.dart';
import 'unsupported_pages_page.dart';
import 'theme.dart';
import 'widgets.dart';

/// 「更多」：日志、健康、设置及服务器相关操作。
class MorePage extends StatelessWidget {
  final AppController controller;
  final String serverId;
  final void Function(Widget page) onOpenSubPage;
  final VoidCallback onOpenServers;
  final Future<void> Function() onLogout;

  const MorePage({
    super.key,
    required this.controller,
    required this.serverId,
    required this.onOpenSubPage,
    required this.onOpenServers,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final config = controller.configOf(serverId);
    final username = controller.runtimeOf(serverId)?.session?.username ?? '未登录';
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        KorePageHeader(
          title: '更多',
          subtitle: '${config?.label ?? '当前服务器'} · $username',
        ),
        const SizedBox(height: 16),
        KoreCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.article_outlined, size: 21),
                title: const Text('日志'),
                subtitle: const Text('选择来源并查看最近的日志行'),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () => onOpenSubPage(
                  LogsPage(controller: controller, serverId: serverId),
                ),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.health_and_safety_outlined, size: 21),
                title: const Text('系统体检'),
                subtitle: const Text('系统信息、资源组与插件健康摘要'),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () => onOpenSubPage(
                  HealthPage(controller: controller, serverId: serverId),
                ),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.tune_outlined, size: 21),
                title: const Text('设置'),
                subtitle: const Text('账号信息、深浅主题与退出登录'),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () => onOpenSubPage(
                  SettingsPage(
                    controller: controller,
                    serverId: serverId,
                    onOpenServers: onOpenServers,
                    onLogout: onLogout,
                  ),
                ),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.open_in_new, size: 21),
                title: const Text('未支持的页面'),
                subtitle: const Text('查看原因并在系统浏览器打开 Web 面板'),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () => onOpenSubPage(
                  UnsupportedPagesPage(
                    controller: controller,
                    serverId: serverId,
                    onNeedLogin: onOpenServers,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        KoreCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.dns_outlined, size: 21),
                title: const Text('服务器管理'),
                subtitle: const Text('添加、编辑、删除服务器'),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: onOpenServers,
              ),
              const Divider(),
              ListTile(
                leading: Icon(
                  Icons.logout_outlined,
                  size: 21,
                  color: KoreTokens.danger(context),
                ),
                title: Text(
                  '退出登录',
                  style: TextStyle(color: KoreTokens.danger(context)),
                ),
                subtitle: const Text('仅清除当前服务器会话，不影响其它服务器'),
                onTap: onLogout,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: KoreTokens.bg1(context),
            borderRadius: BorderRadius.circular(KoreTokens.radiusContainer),
            border: Border.all(color: KoreTokens.border2(context)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline,
                size: 17,
                color: KoreTokens.text3(context),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  'App ${KoreApi.currentVersion} · v1 支持 7 页；其余 38 页的原因与 Web 面板入口请见「未支持的页面」。',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
