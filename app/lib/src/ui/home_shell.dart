import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/models.dart';
import 'monitor_page.dart';
import 'more_page.dart';
import 'overview_page.dart';
import 'plugins_page.dart';
import 'servers_page.dart';
import 'store_page.dart';
import 'theme.dart';
import 'widgets.dart';

/// 主壳：顶栏服务器状态 + 5 项底部导航；其余页面在「更多」中进入。
class HomeShell extends StatefulWidget {
  final AppController controller;

  const HomeShell({super.key, required this.controller});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  String? _lastServerId;

  void _openServers(BuildContext context) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    widget.controller.openServerList();
  }

  void _openSubPage(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  Future<void> _logout(BuildContext context) async {
    final id = widget.controller.activeServerId;
    if (id == null) return;
    final ok = await koreConfirm(
      context,
      title: '退出当前服务器？',
      message: '仅清除这台服务器的本机登录状态，其它服务器继续保留。',
      confirmLabel: '退出登录',
    );
    if (ok && context.mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      await widget.controller.logout(id);
    }
  }

  Future<void> _reloadCurrent(String serverId) async {
    switch (_tab) {
      case 0:
        await widget.controller.loadOverview(serverId);
      case 1:
        await widget.controller.loadPlugins(serverId);
      case 2:
        await widget.controller.loadStore(serverId);
      case 3:
        await widget.controller.loadMonitor(serverId);
      default:
        await widget.controller.refreshServer(serverId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.controller.activeConfig;
    final serverId = widget.controller.activeServerId;
    if (config == null || serverId == null) {
      return ServersPage(controller: widget.controller);
    }
    if (_lastServerId != null && _lastServerId != serverId) {
      _tab = 0;
    }
    _lastServerId = serverId;
    final runtime = widget.controller.runtimeOf(serverId);
    final status = runtime?.status ?? ServerStatus.checking;

    return Scaffold(
      backgroundColor: KoreTokens.bg0(context),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              config.label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: KoreTokens.text1(context),
              ),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                KoreStatusBadge(status: status),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 180),
                  child: Text(
                    config.baseUrl,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: KoreTokens.text3(context),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '刷新当前页',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(
              minWidth: KoreTokens.touch,
              minHeight: KoreTokens.touch,
            ),
            icon: const Icon(Icons.refresh_outlined, size: 20),
            onPressed: () => _reloadCurrent(serverId),
          ),
          IconButton(
            tooltip: '切换服务器',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(
              minWidth: KoreTokens.touch,
              minHeight: KoreTokens.touch,
            ),
            icon: const Icon(Icons.dns_outlined, size: 20),
            onPressed: () => _openServers(context),
          ),
        ],
      ),
      // Scaffold 给 bottomNavigationBar 的是宽松高度约束：Center 必须 heightFactor=1
      // 才能按内容收缩，否则会撑满屏幕把 body 压成 0 高。
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: KoreTokens.border2(context))),
          ),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: KoreTokens.maxContentWidth,
              ),
              child: NavigationBar(
                selectedIndex: _tab,
                onDestinationSelected: (index) => setState(() => _tab = index),
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.space_dashboard_outlined),
                    selectedIcon: Icon(Icons.space_dashboard),
                    label: '概览',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.extension_outlined),
                    selectedIcon: Icon(Icons.extension),
                    label: '插件',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.storefront_outlined),
                    selectedIcon: Icon(Icons.storefront),
                    label: '商店',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.monitor_heart_outlined),
                    selectedIcon: Icon(Icons.monitor_heart),
                    label: '监控',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.more_horiz),
                    selectedIcon: Icon(Icons.more_horiz),
                    label: '更多',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (status != ServerStatus.online)
              _StatusBanner(
                controller: widget.controller,
                serverId: serverId,
                status: status,
                message: runtime?.statusMessage ?? runtime?.manifestError,
                onSwitch: () => _openServers(context),
              ),
            Expanded(
              child: status != ServerStatus.online
                  ? KoreStateBox(
                      icon: status == ServerStatus.incompatible
                          ? Icons.extension_outlined
                          : Icons.cloud_off_outlined,
                      title: status == ServerStatus.incompatible
                          ? 'App 面板插件未就绪'
                          : (status == ServerStatus.checking
                                ? '正在检测服务器…'
                                : '暂时无法连接'),
                      message:
                          runtime?.manifestError ??
                          runtime?.statusMessage ??
                          '请确认服务器地址与网络后重试，或切换到其它服务器。',
                      actionLabel: '重新检测',
                      onAction: () => widget.controller.refreshServer(serverId),
                    )
                  : _buildTab(context, serverId),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTab(BuildContext context, String serverId) {
    switch (_tab) {
      case 0:
        return OverviewPage(controller: widget.controller, serverId: serverId);
      case 1:
        return PluginsPage(controller: widget.controller, serverId: serverId);
      case 2:
        return StorePage(controller: widget.controller, serverId: serverId);
      case 3:
        return MonitorPage(controller: widget.controller, serverId: serverId);
      default:
        return MorePage(
          controller: widget.controller,
          serverId: serverId,
          onOpenSubPage: (page) => _openSubPage(context, page),
          onOpenServers: () => _openServers(context),
          onLogout: () => _logout(context),
        );
    }
  }
}

class _StatusBanner extends StatelessWidget {
  final AppController controller;
  final String serverId;
  final ServerStatus status;
  final String? message;
  final VoidCallback onSwitch;

  const _StatusBanner({
    required this.controller,
    required this.serverId,
    required this.status,
    required this.message,
    required this.onSwitch,
  });

  @override
  Widget build(BuildContext context) {
    final color = statusColor(context, status);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
      color: KoreTokens.bg2(context),
      child: KoreCentered(
        padding: EdgeInsets.zero,
        child: Row(
          children: [
            Icon(Icons.info_outline, size: 16, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message ??
                    (status == ServerStatus.checking
                        ? '正在检测服务器与登录状态…'
                        : '服务器当前不可用'),
                style: TextStyle(
                  fontSize: 12.5,
                  color: KoreTokens.text1(context),
                ),
              ),
            ),
            TextButton(
              onPressed: () => controller.refreshServer(serverId),
              child: const Text('重试'),
            ),
            TextButton(onPressed: onSwitch, child: const Text('切换')),
          ],
        ),
      ),
    );
  }
}

/// 子页面统一外壳：返回 + 标题 + 居中内容区。
class KoreSubPage extends StatelessWidget {
  final String title;
  final Widget child;
  final List<Widget>? actions;

  const KoreSubPage({
    super.key,
    required this.title,
    required this.child,
    this.actions,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KoreTokens.bg0(context),
      appBar: AppBar(title: Text(title), actions: actions),
      body: SafeArea(child: KoreCentered(child: child)),
    );
  }
}
