import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/page_models.dart';
import 'home_shell.dart';
import 'theme.dart';
import 'widgets.dart';

/// 日志：来源选择 + tail 行；明确提示 logs 插件未装/未启用。
class LogsPage extends StatefulWidget {
  final AppController controller;
  final String serverId;

  const LogsPage({super.key, required this.controller, required this.serverId});

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  String? _selected;
  int _lines = 80;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.controller.loadLogs(
          widget.serverId,
          source: _selected,
          lines: _lines,
        );
      }
    });
  }

  Future<void> _reload({String? source, int? lines}) async {
    await widget.controller.loadLogs(
      widget.serverId,
      source: source ?? _selected,
      lines: lines ?? _lines,
    );
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.controller.currentPage<LogsData>('logs');
    final data = snapshot?.data;
    return KoreSubPage(
      title: '日志',
      actions: [
        IconButton(
          tooltip: '刷新日志',
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(
            minWidth: KoreTokens.touch,
            minHeight: KoreTokens.touch,
          ),
          icon: const Icon(Icons.refresh_outlined, size: 20),
          onPressed: () => _reload(),
        ),
      ],
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (snapshot?.error != null && data == null) ...[
            KoreStateBox(
              icon: Icons.error_outline,
              title: '日志加载失败',
              message: '${snapshot!.error}。请检查 logs 插件状态或稍后重试。',
              actionLabel: '重新加载',
              onAction: () => _reload(),
            ),
          ] else if (data == null) ...[
            const KoreStateBox(
              compact: true,
              icon: Icons.hourglass_top_outlined,
              title: '正在加载日志…',
            ),
          ] else if (!data.pluginReady) ...[
            KoreStateBox(
              icon: Icons.article_outlined,
              title: 'logs 插件未就绪',
              message: data.note,
              actionLabel: '重新检测',
              onAction: () => _reload(),
            ),
          ] else ...[
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: const ValueKey('logs-source'),
                    initialValue:
                        data.selectedSource != null &&
                            data.sources.any(
                              (s) => s.name == data.selectedSource,
                            )
                        ? data.selectedSource
                        : null,
                    decoration: const InputDecoration(
                      labelText: '日志来源',
                      isDense: true,
                    ),
                    items: data.sources
                        .map(
                          (source) => DropdownMenuItem<String>(
                            value: source.name,
                            child: Text(
                              source.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() => _selected = value);
                      _reload(source: value);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 96,
                  child: DropdownButtonFormField<int>(
                    initialValue: _lines,
                    decoration: const InputDecoration(
                      labelText: '行数',
                      isDense: true,
                    ),
                    items: const [40, 80, 160]
                        .map(
                          (n) => DropdownMenuItem<int>(
                            value: n,
                            child: Text('$n 行'),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() => _lines = value);
                      _reload(lines: value);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(data.note, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            if (data.lines.isEmpty)
              KoreStateBox(
                compact: true,
                icon: Icons.menu_book_outlined,
                title: '暂无日志行',
                message: '该来源当前没有可读取的内容，可换一个来源或增加行数。',
              )
            else
              KoreCard(
                padding: const EdgeInsets.all(12),
                child: SelectableText.rich(
                  TextSpan(
                    children: data.lines
                        .map(
                          (line) => TextSpan(
                            children: [
                              if (line.time.isNotEmpty)
                                TextSpan(
                                  text: '${line.time} ',
                                  style: TextStyle(
                                    fontFamily: KoreTokens.fontFamily,
                                    fontFamilyFallback: const ['monospace'],
                                    fontSize: 11.5,
                                    color: KoreTokens.text3(context),
                                  ),
                                ),
                              TextSpan(
                                text: '${line.text}\n',
                                style: TextStyle(
                                  fontFamily: KoreTokens.fontFamily,
                                  fontFamilyFallback: const ['monospace'],
                                  fontSize: 12,
                                  height: 1.5,
                                  color: KoreTokens.text1(context),
                                ),
                              ),
                            ],
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
