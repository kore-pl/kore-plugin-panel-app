import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/app_controller.dart';
import 'theme.dart';
import 'widgets.dart';

/// 添加 / 编辑服务器表单：就地错误提示，不弹晦涩错误码。
class ServerFormSheet extends StatefulWidget {
  final AppController controller;
  final ServerConfig? editing;

  const ServerFormSheet({super.key, required this.controller, this.editing});

  @override
  State<ServerFormSheet> createState() => _ServerFormSheetState();
}

class _ServerFormSheetState extends State<ServerFormSheet> {
  late final TextEditingController _label;
  late final TextEditingController _url;
  String? _labelError;
  String? _urlError;
  String? _formError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _label = TextEditingController(text: widget.editing?.label ?? '');
    _url = TextEditingController(text: widget.editing?.baseUrl ?? '');
  }

  @override
  void dispose() {
    _label.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _labelError = ServerConfig.validateLabel(_label.text);
      _urlError = ServerConfig.validateBaseUrl(_url.text);
      _formError = null;
    });
    if (_labelError != null || _urlError != null) return;
    setState(() => _saving = true);
    try {
      if (widget.editing == null) {
        await widget.controller.addServer(_label.text, _url.text);
      } else {
        await widget.controller.updateServer(
          widget.editing!.id,
          label: _label.text,
          baseUrl: _url.text,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } on FormatException catch (error) {
      if (mounted) setState(() => _formError = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.editing != null;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + bottom),
        child: KoreCentered(
          padding: EdgeInsets.zero,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isEdit ? '编辑服务器' : '添加服务器',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                isEdit
                    ? '修改地址后，这台服务器需要重新登录；其它服务器不受影响。'
                    : '填写 kore 服务地址，每台服务器单独保存登录状态。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _label,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: '服务器名称',
                  hintText: '例如：家里的小主机',
                  errorText: _labelError,
                ),
                onChanged: (_) => setState(() => _labelError = null),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _url,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: '服务地址',
                  hintText: 'http://127.0.0.1:8787',
                  errorText: _urlError,
                ),
                onChanged: (_) => setState(() => _urlError = null),
                onSubmitted: (_) => _submit(),
              ),
              if (_urlError == null && isRemotePlainHttp(_url.text)) ...[
                const SizedBox(height: 10),
                KoreWarningBox(message: remotePlainHttpWarning),
              ],
              if (_formError != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 16,
                      color: KoreTokens.warning(context),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _formError!,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: KoreTokens.warning(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: const Text('取消'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _saving ? null : _submit,
                      child: Text(
                        _saving ? '保存中…' : (isEdit ? '保存修改' : '添加服务器'),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 打开添加 / 编辑表单的便捷入口。
Future<bool?> showServerForm(
  BuildContext context, {
  required AppController controller,
  ServerConfig? editing,
}) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  backgroundColor: KoreTokens.bg1(context),
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(
      top: Radius.circular(KoreTokens.radiusContainer),
    ),
  ),
  builder: (_) => ServerFormSheet(controller: controller, editing: editing),
);
