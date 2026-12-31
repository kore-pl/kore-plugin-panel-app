import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/page_models.dart';
import 'theme.dart';
import 'widgets.dart';

/// 软件商店（v1 只读）：展示已装标记，明确说明不提供安装入口。
class StorePage extends StatefulWidget {
  final AppController controller;
  final String serverId;

  const StorePage({
    super.key,
    required this.controller,
    required this.serverId,
  });

  @override
  State<StorePage> createState() => _StorePageState();
}

class _StorePageState extends State<StorePage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.loadStore(widget.serverId);
    });
  }

  @override
  void didUpdateWidget(covariant StorePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.serverId != widget.serverId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.controller.loadStore(widget.serverId);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.controller.currentPage<List<StoreItem>>('store');
    final items = snapshot?.data ?? const <StoreItem>[];
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        KorePageHeader(
          title: '软件商店',
          subtitle: items.isEmpty
              ? null
              : '索引 ${items.length} 个插件 · v1 仅查看，不安装',
          trailing: IconButton(
            tooltip: '刷新商店',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(
              minWidth: KoreTokens.touch,
              minHeight: KoreTokens.touch,
            ),
            icon: const Icon(Icons.refresh_outlined, size: 20),
            onPressed: () => widget.controller.loadStore(widget.serverId),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: KoreTokens.accentSoft(context),
            borderRadius: BorderRadius.circular(KoreTokens.radiusControl),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline,
                size: 16,
                color: KoreTokens.primary(context),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '手机端 v1 只浏览商店清单；安装与升级请在 Web 面板或服务器上完成，完成后回到这里刷新。',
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
        const SizedBox(height: 14),
        if (snapshot?.error != null && items.isEmpty)
          KoreStateBox(
            icon: Icons.error_outline,
            title: '商店清单加载失败',
            message: '${snapshot!.error}。请确认服务器可访问商店索引后重试。',
            actionLabel: '重新加载',
            onAction: () => widget.controller.loadStore(widget.serverId),
          )
        else if (snapshot?.data == null)
          const KoreStateBox(
            compact: true,
            icon: Icons.hourglass_top_outlined,
            title: '正在加载商店…',
          )
        else if (items.isEmpty)
          KoreStateBox(
            icon: Icons.inventory_2_outlined,
            title: '商店暂无插件',
            message: '服务器还没有加载插件索引，请在 Web 面板刷新商店后再试。',
            actionLabel: '刷新',
            onAction: () => widget.controller.loadStore(widget.serverId),
          )
        else
          ...items.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: KoreCard(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.name,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${item.id} · ${item.version.isEmpty ? '版本未知' : item.version} · ${formatKib(item.sizeBytes)}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: item.installed
                            ? KoreTokens.accentSoft(context)
                            : KoreTokens.bg2(context),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        item.hasUpdate
                            ? '可升级'
                            : (item.installed ? '已安装' : '未安装'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: item.installed
                              ? KoreTokens.primary(context)
                              : KoreTokens.text3(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
