import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/kore_api.dart';
import '../core/page_models.dart';
import 'home_shell.dart';
import 'theme.dart';
import 'widgets.dart';

/// 设置：当前服务器与账号、外观主题、服务器管理与退出登录。
class SettingsPage extends StatefulWidget {
  final AppController controller;
  final String serverId;
  final VoidCallback onOpenServers;
  final Future<void> Function() onLogout;

  const SettingsPage({
    super.key,
    required this.controller,
    required this.serverId,
    required this.onOpenServers,
    required this.onLogout,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.loadSettings(widget.serverId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.controller.configOf(widget.serverId);
    final snapshot = widget.controller.currentPage<SettingsData>('settings');
    final data = snapshot?.data;
    final theme = widget.controller.themeMode;

    return KoreSubPage(
      title: '设置',
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          KoreCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('当前服务器', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 6),
                const Divider(),
                KoreInfoRow(
                  label: 'App 版本',
                  value: 'Kore ${KoreApi.currentVersion}',
                ),
                KoreInfoRow(label: '名称', value: config?.label ?? '未知'),
                KoreInfoRow(label: '地址', value: config?.baseUrl ?? '未知'),
                KoreInfoRow(
                  label: '账号',
                  value: data?.username.isNotEmpty == true
                      ? data!.username
                      : (widget.controller
                                .runtimeOf(widget.serverId)
                                ?.session
                                ?.username ??
                            '未登录'),
                ),
                if (data?.expiresAt.isNotEmpty == true)
                  KoreInfoRow(label: '会话到期', value: data!.expiresAt),
                if (snapshot?.error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '会话信息读取失败：${snapshot!.error}',
                      style: TextStyle(
                        fontSize: 12,
                        color: KoreTokens.warning(context),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          KoreCard(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '外观',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                const SizedBox(height: 4),
                for (final option in [
                  (ThemeMode.dark, '深色', Icons.dark_mode_outlined),
                  (ThemeMode.light, '浅色', Icons.light_mode_outlined),
                  (ThemeMode.system, '跟随系统', Icons.brightness_auto_outlined),
                ])
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      option.$3,
                      size: 20,
                      color: theme == option.$1
                          ? KoreTokens.primary(context)
                          : KoreTokens.text2(context),
                    ),
                    title: Text(option.$2),
                    trailing: theme == option.$1
                        ? Icon(
                            Icons.check,
                            size: 20,
                            color: KoreTokens.primary(context),
                          )
                        : const SizedBox(width: 20),
                    onTap: () => widget.controller.setThemeMode(option.$1),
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
                  leading: const Icon(Icons.dns_outlined, size: 20),
                  title: const Text('服务器管理'),
                  subtitle: const Text('添加、编辑、删除与切换服务器'),
                  trailing: const Icon(Icons.chevron_right, size: 18),
                  onTap: widget.onOpenServers,
                ),
                const Divider(),
                ListTile(
                  leading: Icon(
                    Icons.logout_outlined,
                    size: 20,
                    color: KoreTokens.danger(context),
                  ),
                  title: Text(
                    '退出当前服务器',
                    style: TextStyle(color: KoreTokens.danger(context)),
                  ),
                  subtitle: const Text('只清除这一台的本机登录状态'),
                  onTap: widget.onLogout,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '登录凭据按服务器地址分区保存在设备安全存储中；App 不保存口令，也不做证书固定。',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
