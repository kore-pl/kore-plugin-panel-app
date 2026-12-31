import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/models.dart';
import 'theme.dart';
import 'widgets.dart';

/// 单台服务器登录：账号 + 口令 + 按需验证码 / TOTP + 429 倒计时。
class LoginPage extends StatefulWidget {
  final AppController controller;
  final ServerConfig server;

  const LoginPage({super.key, required this.controller, required this.server});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _username = TextEditingController(text: 'admin');
  final _password = TextEditingController();
  final _captchaAnswer = TextEditingController();
  final _otp = TextEditingController();
  CaptchaChallenge? _captcha;
  String? _message;
  bool _showPassword = false;
  bool _submitting = false;
  bool _needOtp = false;
  int _cooldown = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _username.dispose();
    _password.dispose();
    _captchaAnswer.dispose();
    _otp.dispose();
    super.dispose();
  }

  Future<void> _refreshCaptcha() async {
    final challenge = await widget.controller
        .apiFor(widget.server.id)
        .captcha();
    if (!mounted) return;
    if (challenge == null) {
      setState(() => _message = '验证码加载失败，请检查网络后点「换一张」重试');
      return;
    }
    setState(() {
      _captcha = challenge;
      _captchaAnswer.clear();
    });
  }

  void _startCooldown(int seconds) {
    _timer?.cancel();
    setState(() => _cooldown = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _cooldown <= 1) {
        timer.cancel();
        if (mounted) setState(() => _cooldown = 0);
      } else {
        setState(() => _cooldown--);
      }
    });
  }

  Future<void> _submit() async {
    if (_submitting || _cooldown > 0) return;
    if (_username.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _message = '请输入账号和口令后再登录');
      return;
    }
    if (_captcha != null &&
        _captchaAnswer.text.trim().isEmpty &&
        (_captcha!.hasImage || _captcha!.hasQuestion)) {
      setState(() => _message = '请先完成验证码，再看不清时可点「换一张」');
      return;
    }
    setState(() {
      _submitting = true;
      _message = null;
    });
    final result = await widget.controller.login(
      widget.server.id,
      _username.text.trim(),
      _password.text,
      captchaId: _captcha?.id ?? '',
      captchaAnswer: _captchaAnswer.text.trim(),
      otp: _otp.text.trim(),
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (result.isSuccess) {
      return;
    }
    setState(() {
      _message = result.message.isEmpty ? '登录未成功，请检查后重试' : result.message;
      if (result.captcha != null) {
        _captcha = result.captcha;
        _captchaAnswer.clear();
      }
      _needOtp = result.needsOtp || _needOtp;
      if (result.kind == LoginKind.otpInvalid) _otp.clear();
    });
    if (result.kind == LoginKind.rateLimited) {
      _startCooldown(result.retryAfter);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 720;
    return Scaffold(
      backgroundColor: KoreTokens.bg0(context),
      appBar: AppBar(title: const Text('登录服务器')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: KoreCentered(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(height: wide ? 32 : 16),
                  Text(
                    widget.server.label,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.server.baseUrl,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: KoreTokens.text3(context),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '会话只保存在这台服务器的名下，不会带到其它服务器。',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (isRemotePlainHttp(widget.server.baseUrl)) ...[
                    const SizedBox(height: 10),
                    KoreWarningBox(message: remotePlainHttpWarning),
                  ],
                  const SizedBox(height: 24),
                  KoreCard(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextField(
                          key: const ValueKey('login-username'),
                          controller: _username,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(labelText: '账号'),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          key: const ValueKey('login-password'),
                          controller: _password,
                          obscureText: !_showPassword,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                            labelText: '口令',
                            suffixIcon: IconButton(
                              tooltip: _showPassword ? '隐藏口令' : '显示口令',
                              icon: Icon(
                                _showPassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                              ),
                              onPressed: () => setState(
                                () => _showPassword = !_showPassword,
                              ),
                            ),
                          ),
                        ),
                        if (_captcha != null) ...[
                          const SizedBox(height: 16),
                          _CaptchaField(
                            challenge: _captcha!,
                            controller: _captchaAnswer,
                            onRefresh: _refreshCaptcha,
                          ),
                        ],
                        if (_needOtp) ...[
                          const SizedBox(height: 14),
                          TextField(
                            key: const ValueKey('login-otp'),
                            controller: _otp,
                            keyboardType: TextInputType.number,
                            maxLength: 8,
                            decoration: const InputDecoration(
                              labelText: '两步验证码',
                              hintText: '认证器上的 6 位验证码或恢复码',
                            ),
                          ),
                        ],
                        if (_message != null) ...[
                          const SizedBox(height: 14),
                          _LoginNotice(message: _message!, cooldown: _cooldown),
                        ],
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            key: const ValueKey('login-submit'),
                            onPressed: (_submitting || _cooldown > 0)
                                ? null
                                : _submit,
                            child: Text(
                              _submitting
                                  ? '正在登录…'
                                  : (_cooldown > 0
                                        ? '请等待 $_cooldown 秒'
                                        : '登录并连接'),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () {
                              if (Navigator.canPop(context)) {
                                Navigator.of(context).pop();
                              } else {
                                widget.controller.openServerList();
                              }
                            },
                            child: const Text('返回服务器列表'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LoginNotice extends StatelessWidget {
  final String message;
  final int cooldown;

  const _LoginNotice({required this.message, required this.cooldown});

  @override
  Widget build(BuildContext context) {
    final color = cooldown > 0
        ? KoreTokens.warning(context)
        : KoreTokens.danger(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: KoreTokens.bg2(context),
        borderRadius: BorderRadius.circular(KoreTokens.radiusControl),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 17, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.5,
                color: KoreTokens.text1(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CaptchaField extends StatelessWidget {
  final CaptchaChallenge challenge;
  final TextEditingController controller;
  final VoidCallback onRefresh;

  const _CaptchaField({
    required this.challenge,
    required this.controller,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('login-captcha'),
                controller: controller,
                decoration: InputDecoration(
                  labelText: challenge.hasQuestion ? '回答下面的问题' : '输入图中验证码',
                  hintText: challenge.hasQuestion ? '例如：3 + 5' : '看不清请点换一张',
                ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 76,
              height: KoreTokens.touch + 8,
              child: OutlinedButton(
                onPressed: onRefresh,
                style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                child: const Text('换一张'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (challenge.hasImage)
          Container(
            height: 64,
            width: double.infinity,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: KoreTokens.field(context),
              borderRadius: BorderRadius.circular(KoreTokens.radiusControl),
              border: Border.all(color: KoreTokens.border2(context)),
            ),
            child: _CaptchaImage(
              dataUri: challenge.image,
              onRefresh: onRefresh,
            ),
          ),
        if (challenge.hasQuestion) ...[
          const SizedBox(height: 6),
          Text(
            '验证问题：${challenge.question}',
            style: TextStyle(fontSize: 12.5, color: KoreTokens.text2(context)),
          ),
        ],
      ],
    );
  }
}

class _CaptchaImage extends StatelessWidget {
  final String dataUri;
  final VoidCallback onRefresh;

  const _CaptchaImage({required this.dataUri, required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    final comma = dataUri.indexOf(',');
    if (comma < 0) {
      return TextButton.icon(
        onPressed: onRefresh,
        icon: const Icon(Icons.refresh, size: 16),
        label: const Text('重新加载验证码'),
      );
    }
    try {
      final bytes = base64Decode(dataUri.substring(comma + 1));
      return Image.memory(
        bytes,
        height: 50,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => TextButton.icon(
          onPressed: onRefresh,
          icon: const Icon(Icons.refresh, size: 16),
          label: const Text('图片加载失败，点此重试'),
        ),
      );
    } catch (_) {
      return TextButton.icon(
        onPressed: onRefresh,
        icon: const Icon(Icons.refresh, size: 16),
        label: const Text('验证码格式异常，点此重试'),
      );
    }
  }
}
