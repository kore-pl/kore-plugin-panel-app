import 'dart:convert';

/// manifest.unsupported[] / supported_activities[] 的显式模型与远程明文 HTTP 判定。

/// 一条不支持的页面声明；字段兼容 manifest 的 snake_case 与 camelCase。
class UnsupportedPage {
  final String id;
  final String titleKey;
  final String titleFallback;
  final List<String> reasons;
  final List<String> reasonText;
  final String webPath;

  const UnsupportedPage({
    required this.id,
    this.titleKey = '',
    this.titleFallback = '',
    this.reasons = const [],
    this.reasonText = const [],
    this.webPath = '',
  });

  String get title => titleFallback.isEmpty ? id : titleFallback;
  String get reasonSummary => reasonText.where((e) => e.isNotEmpty).join('；');

  factory UnsupportedPage.fromJson(Map<String, dynamic> json) {
    List<String> strings(dynamic raw) =>
        _list(raw)
            .map((item) => item is String ? item : '')
            .where((item) => item.isNotEmpty)
            .toList();
    final fallback = _text(json, 'title_fallback');
    final text = json['reason_text'] ?? json['reasonText'];
    return UnsupportedPage(
      id: _text(json, 'id'),
      titleKey: _text(json, 'title_key').isEmpty
          ? _text(json, 'titleKey')
          : _text(json, 'title_key'),
      titleFallback: fallback.isEmpty ? _text(json, 'titleFallback') : fallback,
      reasons: strings(json['reasons']),
      reasonText: strings(text),
      webPath: _text(json, 'web_path').isEmpty
          ? _text(json, 'webPath')
          : _text(json, 'web_path'),
    );
  }
}

/// manifest.supported_activities[] 的显式模型。
class SupportedActivity {
  final String id;
  final String title;
  final String note;

  const SupportedActivity({required this.id, this.title = '', this.note = ''});

  factory SupportedActivity.fromJson(Map<String, dynamic> json) =>
      SupportedActivity(
        id: _text(json, 'id'),
        title: _text(json, 'title'),
        note: _text(json, 'note'),
      );
}

const String remotePlainHttpWarning =
    '此服务器使用明文 HTTP，账号口令与会话可能被网络窃听；请在服务器前加 HTTPS 反向代理或 SSH 隧道';

/// 仅远程明文 HTTP 需要警示；本机回环地址按 ADR-0082 §4.4 放行。
bool isRemotePlainHttp(String baseUrl) {
  try {
    final uri = Uri.parse(baseUrl.trim());
    if (uri.scheme.toLowerCase() != 'http' || uri.host.isEmpty) return false;
    final host = uri.host.toLowerCase();
    return host != '127.0.0.1' && host != 'localhost' && host != '::1';
  } catch (_) {
    // 输入不是合法 URL，不触发远程明文警示。
    return false;
  }
}

String _text(Map<String, dynamic> json, String key) =>
    json[key] is String ? json[key] as String : '';

List<dynamic> _list(dynamic raw) => raw is List<dynamic> ? raw : const [];

/// 把任意 JSON 值转成可读字符串（错误体 detail 可能是对象或数组）。
String detailText(dynamic value) {
  if (value == null) return '';
  if (value is String) return value;
  try {
    return jsonEncode(value);
  } catch (_) {
    return value.toString();
  }
}
