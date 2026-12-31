import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/models.dart';
import 'server_form_sheet.dart';
import 'theme.dart';
import 'widgets.dart';

/// 首页：多服务器清单、连接状态、增删改与切换。
class ServersPage extends StatelessWidget {
  final AppController controller;

  const ServersPage({super.key, required this.controller});

  Future<void> _openForm(BuildContext context, {ServerConfig? editing}) async {
    final before = controller.servers.map((item) => item.id).toSet();
    final saved = await showServerForm(
      context,
      controller: controller,
      editing: editing,
    );
    if (!context.mounted || saved != true) return;
    final added = controller.servers
        .where((item) => !before.contains(item.id))
        .firstOrNull;
    if (added != null) await controller.setActiveServer(added.id);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 720;
    final servers = controller.servers;
    final online = servers
        .where((item) => controller.statusOf(item.id) == ServerStatus.online)
        .length;
    final needLogin = servers
        .where(
          (item) => controller.statusOf(item.id) == ServerStatus.needsLogin,
        )
        .length;

    return Scaffold(
      backgroundColor: KoreTokens.bg0(context),
      appBar: AppBar(
        automaticallyImplyLeading: Navigator.canPop(context),
        title: const Text('服务器'),
        actions: [
          if (wide)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: SizedBox(
                width: 160,
                height: KoreTokens.touch,
                child: FilledButton.icon(
                  onPressed: () => _openForm(context),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('添加服务器'),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: wide
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _openForm(context),
              icon: const Icon(Icons.add),
              label: const Text('添加服务器'),
              backgroundColor: KoreTokens.primaryStrong(context),
              foregroundColor: KoreTokens.onPrimary(context),
            ),
      body: SafeArea(
        child: KoreCentered(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              Text('Kore', style: Theme.of(context).textTheme.displaySmall),
              const SizedBox(height: 6),
              Text(
                '多台服务器，一处从容管理。每台独立登录、独立会话。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 20),
              if (servers.isEmpty) ...[
                const SizedBox(height: 48),
                KoreStateBox(
                  icon: Icons.dns_outlined,
                  title: '还没有添加服务器',
                  message: '先添加一台 kore 服务器地址，登录后即可管理插件、监控与日志。',
                  actionLabel: '添加第一台服务器',
                  onAction: () => _openForm(context),
                ),
              ] else ...[
                Text(
                  '共 ${servers.length} 台 · 在线 $online · 需要登录 $needLogin',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView.separated(
                    key: const ValueKey('server-list'),
                    padding: const EdgeInsets.only(bottom: 100),
                    itemCount: servers.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) => _ServerTile(
                      controller: controller,
                      config: servers[index],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ServerTile extends StatelessWidget {
  final AppController controller;
  final ServerConfig config;

  const _ServerTile({required this.controller, required this.config});

  @override
  Widget build(BuildContext context) {
    final status = controller.statusOf(config.id);
    final message = controller.statusMessageOf(config.id);
    final manifestError = controller.runtimeOf(config.id)?.manifestError;
    final isActive = controller.activeServerId == config.id;

    return KoreCard(
      active: isActive,
      onTap: () => controller.setActiveServer(config.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  config.label,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (isActive) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: KoreTokens.accentSoft(context),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '当前',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: KoreTokens.primary(context),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              KoreStatusBadge(status: status),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            config.baseUrl,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: KoreTokens.text3(context)),
          ),
          if (isRemotePlainHttp(config.baseUrl)) ...[
            const SizedBox(height: 10),
            KoreWarningBox(message: remotePlainHttpWarning),
          ],
          if (status == ServerStatus.incompatible && manifestError != null) ...[
            const SizedBox(height: 10),
            Text(
              manifestError,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.5,
                color: KoreTokens.warning(context),
              ),
            ),
          ] else if (message != null && status == ServerStatus.offline) ...[
            const SizedBox(height: 8),
            Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: KoreTokens.text2(context)),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => controller.setActiveServer(config.id),
                child: Text(
                  status == ServerStatus.needsLogin
                      ? '去登录'
                      : (isActive ? '已选中' : '切换'),
                ),
              ),
              IconButton(
                tooltip: '编辑服务器',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(
                  minWidth: KoreTokens.touch,
                  minHeight: KoreTokens.touch,
                ),
                icon: const Icon(Icons.edit_outlined, size: 19),
                onPressed: () => showServerForm(
                  context,
                  controller: controller,
                  editing: config,
                ),
              ),
              IconButton(
                tooltip: '删除服务器',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(
                  minWidth: KoreTokens.touch,
                  minHeight: KoreTokens.touch,
                ),
                icon: Icon(
                  Icons.delete_outline,
                  size: 19,
                  color: KoreTokens.danger(context),
                ),
                onPressed: () async {
                  final ok = await koreConfirm(
                    context,
                    title: '删除「${config.label}」？',
                    message: '将移除这台服务器的记录并清除它的本机登录状态，不会影响其它服务器。',
                    confirmLabel: '删除',
                    danger: true,
                  );
                  if (ok) await controller.deleteServer(config.id);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
