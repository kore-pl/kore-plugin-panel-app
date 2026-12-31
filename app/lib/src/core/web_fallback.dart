import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'models.dart';

/// 可注入的外部浏览器打开器与剪贴板写入器，测试无需触发平台通道。
typedef ExternalOpener = Future<bool> Function(Uri uri);
typedef ClipboardWriter = Future<void> Function(String text);

Future<bool> defaultExternalOpener(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

Future<void> defaultClipboardWriter(String text) =>
    Clipboard.setData(ClipboardData(text: text));

/// Web 回退链接校验与打开；打不开时复制链接并提示。
class WebFallbackLauncher {
  final ExternalOpener opener;
  final ClipboardWriter clipboard;

  const WebFallbackLauncher({
    this.opener = defaultExternalOpener,
    this.clipboard = defaultClipboardWriter,
  });

  Future<bool> open(
    Uri uri, {
    void Function(String message)? onFallback,
  }) async {
    try {
      if (await opener(uri)) return true;
    } catch (_) {
      // 平台通道不可用或浏览器拒绝：走复制兜底。
    }
    await clipboard(uri.toString());
    onFallback?.call('无法打开浏览器，已复制链接');
    return false;
  }
}

/// 把 manifest 的 webPath 解析为同源 Web 面板 URL；非法返回 null（绝不打开）。
///
/// 规则：必须以 `#/` 开头、不以 `#//` 开头、不含空白/控制字符/反斜杠/额外 `#`，
/// `Uri.parse` 后无 scheme / host / authority / query；目标与 baseUrl 严格同源。
Uri? resolveWebFallback(String baseUrl, String webPath) {
  if (!webPath.startsWith('#/') || webPath.startsWith('#//')) return null;
  if (webPath.contains('\\') || webPath.indexOf('#', 1) >= 0) return null;
  for (final code in webPath.codeUnits) {
    if (code <= 0x20 || code == 0x7f) return null;
  }
  final parsed = Uri.parse(webPath);
  if (parsed.hasScheme ||
      parsed.hasAuthority ||
      parsed.userInfo.isNotEmpty ||
      parsed.host.isNotEmpty ||
      parsed.path.isNotEmpty ||
      parsed.query.isNotEmpty) {
    return null;
  }
  Uri base;
  try {
    base = Uri.parse(normalizeBaseUrl(baseUrl));
  } on FormatException {
    return null;
  }
  final target = base.replace(
    path: base.path.isEmpty ? '/' : base.path,
    fragment: webPath.substring(1),
  );
  if (target.scheme != base.scheme ||
      target.host != base.host ||
      target.port != base.port ||
      target.userInfo.isNotEmpty) {
    return null;
  }
  return target;
}
