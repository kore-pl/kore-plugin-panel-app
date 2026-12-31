import 'package:flutter_test/flutter_test.dart';

import 'package:kore_app/src/core/models.dart';
import 'package:kore_app/src/core/web_fallback.dart';

void main() {
  group('UnsupportedPage / ManifestInfo 解析', () {
    test('按 manifest 的 snake_case 字段解析原因与 webPath', () {
      final manifest = ManifestInfo.fromJson({
        'ui_contract': 'panel.ui.v1',
        'min_client_version': '0.1.0',
        'pages': [
          {'id': 'dashboard'},
          'plugins',
        ],
        'supported_activities': [
          {'id': 'login', 'title': '登录', 'note': '标准登录'},
        ],
        'unsupported': [
          {
            'id': 'sites',
            'title_key': 'nav.sites',
            'title_fallback': '网站',
            'reasons': ['rich-editor', 'multi-step-destructive'],
            'reason_text': ['需要富文本 / 代码编辑器', '需要多步破坏性操作确认链'],
            'web_path': '#/sites/sites?section=sites',
          },
        ],
      });
      expect(manifest.pages, ['dashboard', 'plugins']);
      expect(manifest.supportedActivities.single.id, 'login');
      expect(manifest.unsupported, hasLength(1));
      final page = manifest.unsupported.single;
      expect(page.id, 'sites');
      expect(page.title, '网站');
      expect(page.reasonSummary, '需要富文本 / 代码编辑器；需要多步破坏性操作确认链');
      expect(page.webPath, '#/sites/sites?section=sites');
      expect(
        resolveWebFallback('http://127.0.0.1:8787', page.webPath).toString(),
        'http://127.0.0.1:8787/#/sites/sites?section=sites',
      );
    });

    test('兼容 camelCase 并容忍缺字段与奇怪 webPath', () {
      final page = UnsupportedPage.fromJson({
        'id': 'batch',
        'titleFallback': '批量操作',
        'reasonText': ['需要多步确认'],
        'webPath': '//evil.example/x',
      });
      expect(page.title, '批量操作');
      expect(page.reasonSummary, '需要多步确认');
      expect(resolveWebFallback('http://127.0.0.1:8787', page.webPath), isNull);

      final empty = UnsupportedPage.fromJson({});
      expect(empty.title, '');
      expect(empty.reasonSummary, '');
      expect(empty.webPath, '');
    });
  });

  group('resolveWebFallback 同源 fragment 校验', () {
    const base = 'https://panel.example.com:8443';

    test('合法 #/ 路由保持同源', () {
      final uri = resolveWebFallback(base, '#/sites/sites?section=sites');
      expect(uri?.toString(), '$base/#/sites/sites?section=sites');
      expect(uri?.scheme, 'https');
      expect(uri?.host, 'panel.example.com');
      expect(uri?.port, 8443);
      expect(resolveWebFallback('http://127.0.0.1:8787/', '#/logs'), isNotNull);
    });

    test('拒绝协议相对、外链、脚本、反斜杠、空白与控制字符', () {
      for (final bad in [
        '//evil.example/x',
        '#//evil.example/x',
        'javascript:alert(1)',
        'http://evil.example/x',
        'https://evil.example/x',
        '#/sites\\evil',
        '#/sites evil',
        '#/sites\n',
        '#/sites\t',
        '#/sites\u0001',
        '#/sites#more',
        '',
      ]) {
        expect(resolveWebFallback(base, bad), isNull, reason: '应拒绝 $bad');
      }
    });

    test('拒绝非法 baseUrl', () {
      expect(resolveWebFallback('not-a-url', '#/sites'), isNull);
    });
  });

  group('isRemotePlainHttp 远程明文警示', () {
    test('远程 http 需要警示，https 与本机回环不需要', () {
      expect(isRemotePlainHttp('http://192.168.1.10:8787'), isTrue);
      expect(isRemotePlainHttp('http://panel.example.com'), isTrue);
      expect(isRemotePlainHttp('HTTP://10.0.0.2:8787'), isTrue);
      expect(isRemotePlainHttp('https://panel.example.com'), isFalse);
      expect(isRemotePlainHttp('http://127.0.0.1:8787'), isFalse);
      expect(isRemotePlainHttp('http://localhost:8787'), isFalse);
      expect(isRemotePlainHttp('http://[::1]:8787'), isFalse);
      expect(remotePlainHttpWarning, contains('HTTPS 反向代理或 SSH 隧道'));
    });
  });
}
