import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/page_models.dart';
import 'theme.dart';
import 'widgets.dart';

/// 已装插件：列表摘要 + 启用/停用（写操作先确认）。
class PluginsPage extends StatefulWidget {
  final AppController controller;
  final String serverId;

  const PluginsPage({
    super.key,
    required this.controller,
    required this.serverId,
  });

  @override
  State<PluginsPage> createState() => _PluginsPageState();
}

class _PluginsPageState extends State<PluginsPage> {
  final _filter = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.loadPlugins(widget.serverId);
    });
  }

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant PluginsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.serverId != widget.serverId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.controller.loadPlugins(widget.serverId);
      });
    }
  }

  Future<void> _toggle(PluginItem item) async {
    final action = item.enabled ? '停用' : '启用';
    final ok = await koreConfirm(
      context,
      title: '确认$action「${item.name}」？',
      message: item.enabled
          ? '停用后该插件提供的功能将暂时不可用，之后可以在这里重新启用。'
          : '启用后该插件会为当前服务器提供对应能力。',
      confirmLabel: '确认$action',
    );
    if (ok) {
      await widget.controller.togglePlugin(
        widget.serverId,
        item.id,
        !item.enabled,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.controller.currentPage<List<PluginItem>>('plugins');
    final items = snapshot?.data ?? const <PluginItem>[];
    final query = _filter.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? items
        : items
              .where(
                (item) =>
                    item.name.toLowerCase().contains(query) ||
                    item.id.toLowerCase().contains(query),
              )
              .toList();
    final enabled = items.where((item) => item.enabled).length;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        KorePageHeader(
          title: '已装插件',
          subtitle: items.isEmpty ? null : '共 ${items.length} 个 · 启用 $enabled',
          trailing: IconButton(
            tooltip: '刷新插件',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(
              minWidth: KoreTokens.touch,
              minHeight: KoreTokens.touch,
            ),
            icon: const Icon(Icons.refresh_outlined, size: 20),
            onPressed: () => widget.controller.loadPlugins(widget.serverId),
          ),
        ),
        const SizedBox(height: 14),
        if (snapshot?.error != null && items.isEmpty)
          KoreStateBox(
            icon: Icons.error_outline,
            title: '插件列表加载失败',
            message: '${snapshot!.error}。请检查服务器连接后重试。',
            actionLabel: '重新加载',
            onAction: () => widget.controller.loadPlugins(widget.serverId),
          )
        else if (snapshot?.data == null)
          const KoreStateBox(
            compact: true,
            icon: Icons.hourglass_top_outlined,
            title: '正在加载插件…',
          )
        else if (items.isEmpty)
          KoreStateBox(
            icon: Icons.extension_outlined,
            title: '还没有已安装插件',
            message: '可以到「商店」查看可用插件，或在服务器上安装后回到这里刷新。',
            actionLabel: '刷新列表',
            onAction: () => widget.controller.loadPlugins(widget.serverId),
          )
        else ...[
          TextField(
            controller: _filter,
            decoration: const InputDecoration(
              hintText: '搜索插件名称或编号',
              prefixIcon: Icon(Icons.search, size: 20),
              isDense: true,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          if (snapshot!.loading && items.isNotEmpty)
            const LinearProgressIndicator(minHeight: 2),
          if (filtered.isEmpty)
            const KoreStateBox(
              compact: true,
              icon: Icons.search_off_outlined,
              title: '没有匹配的插件',
              message: '换个关键词试试。',
            )
          else
            ...filtered.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: KoreCard(
                  padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.name,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                          _PluginStateChip(
                            enabled: item.enabled,
                            state: item.state,
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${item.id} · ${item.version.isEmpty ? '版本未知' : item.version}${item.updateAvailable ? ' · 有新版' : ''}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () => _toggle(item),
                          child: Text(item.enabled ? '停用' : '启用'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _PluginStateChip extends StatelessWidget {
  final bool enabled;
  final String state;

  const _PluginStateChip({required this.enabled, required this.state});

  @override
  Widget build(BuildContext context) {
    final color = !enabled
        ? KoreTokens.text3(context)
        : (state == 'failed' || state == 'crashed'
              ? KoreTokens.danger(context)
              : KoreTokens.success(context));
    final label = !enabled ? '已停用' : (state == 'ready' ? '运行中' : '已启用');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: KoreTokens.bg2(context),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label, style: TextStyle(fontSize: 11, color: color)),
    );
  }
}
