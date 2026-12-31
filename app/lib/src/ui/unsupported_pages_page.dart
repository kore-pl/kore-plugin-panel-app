import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/models.dart';
import '../core/web_fallback.dart';
import 'home_shell.dart';
import 'theme.dart';
import 'widgets.dart';

/// 未支持页面清单：逐条显示原因，并用系统浏览器打开同源 Web 面板 hash 路由。
class UnsupportedPagesPage extends StatefulWidget {
  final AppController controller;
  final String serverId;
  final VoidCallback onNeedLogin;

  const UnsupportedPagesPage({
    super.key,
    required this.controller,
    required this.serverId,
    required this.onNeedLogin,
  });

  @override
  State<UnsupportedPagesPage> createState() => _UnsupportedPagesPageState();
}

class _UnsupportedPagesPageState extends State<UnsupportedPagesPage> {
  Future<void> _open(Uri uri) async {
    await widget.controller.webLauncher.open(
      uri,
      onFallback: (message) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.controller.configOf(widget.serverId);
    final runtime = widget.controller.runtimeOf(widget.serverId);
    final manifest = runtime?.manifest;
    final status = runtime?.status ?? ServerStatus.checking;

    return KoreSubPage(
      title: '未支持的页面',
      actions: [
        IconButton(
          tooltip: '重新检测',
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(
            minWidth: KoreTokens.touch,
            minHeight: KoreTokens.touch,
          ),
          icon: const Icon(Icons.refresh_outlined, size: 20),
          onPressed: () => widget.controller.refreshServer(widget.serverId),
        ),
      ],
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: KoreTokens.accentSoft(context),
              borderRadius: BorderRadius.circular(KoreTokens.radiusControl),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.open_in_new,
                  size: 17,
                  color: KoreTokens.primary(context),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    '这些页面在 App v1 不支持，将在系统浏览器打开当前服务器的 Web 面板。账号凭据只用于当前服务器地址。',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.55,
                      color: KoreTokens.text2(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (status == ServerStatus.needsLogin || runtime?.session == null)
            KoreStateBox(
              icon: Icons.login_outlined,
              title: '请先登录当前服务器',
              message: '登录后才能获取服务器声明的页面清单与 Web 面板入口。',
              actionLabel: '返回去登录',
              onAction: widget.onNeedLogin,
            )
          else if (manifest == null)
            KoreStateBox(
              icon: status == ServerStatus.incompatible
                  ? Icons.extension_outlined
                  : Icons.cloud_off_outlined,
              title: status == ServerStatus.incompatible
                  ? 'App 面板插件未就绪'
                  : '尚未获取页面清单',
              message:
                  runtime?.manifestError ??
                  '请确认服务器已安装并启用 panel-app 插件，或点下方按钮重新检测。',
              actionLabel: '重新检测',
              onAction: () => widget.controller.refreshServer(widget.serverId),
            )
          else if (manifest.unsupported.isEmpty)
            KoreStateBox(
              icon: Icons.upgrade_outlined,
              title: '该服务器未声明不支持页',
              message: '当前 panel-app 插件版本较旧，请先在服务器上升级插件后重新检测。',
              actionLabel: '重新检测',
              onAction: () => widget.controller.refreshServer(widget.serverId),
            )
          else ...[
            Text(
              '共 ${manifest.unsupported.length} 个页面',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            ...manifest.unsupported.map((page) {
              final uri = config == null
                  ? null
                  : resolveWebFallback(config.baseUrl, page.webPath);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: KoreCard(
                  padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        page.title,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        page.reasonSummary.isEmpty
                            ? '暂未说明原因'
                            : page.reasonSummary,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 4),
                      if (uri == null)
                        Text(
                          '该链接不受支持',
                          style: TextStyle(
                            fontSize: 12,
                            color: KoreTokens.warning(context),
                          ),
                        )
                      else
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            key: ValueKey('web-open-${page.id}'),
                            onPressed: () => _open(uri),
                            icon: const Icon(Icons.open_in_new, size: 17),
                            label: const Text('在浏览器打开'),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}
