import 'models.dart';

/// panel-app.manifest 契约资产哈希期望值。
/// 来源 kore/spec/panel-ui/v1（tokens.json / messages/zh-CN.json / app-subset.json 原始字节 sha256）；
/// 契约变更时须同步 kore 仓真源并升级 App 版本，不可在此单方面放宽。
const int maxUnsupportedPages = 64;
const int maxTitleLength = 120;
const int maxReasonItems = 8;
const int maxReasonLength = 400;
const int maxWebPathLength = 512;

const String expectedTokensHash =
    '32dabe3a11f4c09e7221bfb5db028315f3c3c5aec32e377d385385197d675999';
const String expectedMessagesHash =
    'a494981625a1a97f49b6a5d3559796d4e636946a9568a1b0f745b63036fd7e22';
const String expectedSubsetHash =
    '4216c8862318677b4de8cc1fb5399c6a9adcaa4dc7b6ce611c4d27073b1b4ea0';

/// 返回首个不匹配的哈希项说明；三值全部匹配时返回 null。
String? manifestHashError({
  required String tokensHash,
  required String messagesHash,
  required String subsetHash,
}) {
  if (tokensHash != expectedTokensHash) {
    return '设计令牌哈希不匹配（tokens_hash）';
  }
  if (messagesHash != expectedMessagesHash) {
    return '文案表哈希不匹配（messages_hash）';
  }
  if (subsetHash != expectedSubsetHash) {
    return '页面子集哈希不匹配（subset_hash）';
  }
  return null;
}

/// 语义化版本比较：candidate >= minimum；缺最低版本时不拦。
bool contractVersionAtLeast(String candidate, String minimum) {
  (int, int, int)? parse(String raw) {
    final core = raw.trim().split('-').first;
    final parts = core.split('.');
    final major = int.tryParse(parts.first);
    if (major == null) return null;
    final minor = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    final patch = parts.length > 2 ? int.tryParse(parts[2]) ?? 0 : 0;
    return (major, minor, patch);
  }

  final min = parse(minimum);
  if (min == null) return true;
  final cur = parse(candidate);
  if (cur == null) return false;
  if (cur.$1 != min.$1) return cur.$1 > min.$1;
  if (cur.$2 != min.$2) return cur.$2 > min.$2;
  return cur.$3 >= min.$3;
}

String manifestInstallHint() =>
    '该服务器未安装或未启用 App 面板插件（panel-app）。'
    '请在服务器上安装 panel-app（版本 ≥ 0.1.0，兼容区间 requires_kore >=0.1.20 <0.3.0）：'
    '可从 kore 商店安装，或执行 kored install --package panel-app-0.1.1.tar.gz --sha256 <包 sha256>；'
    '装好后到「更多 → 重新检测」。';

String manifestVersionHint(String minimum, String current) =>
    'App 版本过低：插件要求 ≥ $minimum，当前 $current。请升级 App 到 ≥ $minimum 后重试。';

String manifestHashHint(String reason) =>
    '$reason（或缺失）；请升级 App 或服务器面板插件（panel-app）。';

String manifestDataHint(String reason) =>
    '服务器下发的面板契约数据异常：$reason；请升级 App 或服务器面板插件（panel-app）。';

String manifestContractHint(String serverContract, String expected) =>
    '面板契约不兼容：服务器提供 ${serverContract.isEmpty ? '（未声明）' : serverContract}，本客户端实现 $expected。请升级 App 或服务器面板插件（panel-app）。';

/// 判断是否表示「未安装 / 未启用 panel-app 或未知方法」。
bool isManifestMissing(KoreApiError error) =>
    error.isNotFound ||
    error.status == 501 ||
    error.code == 'E_UNSUPPORTED' ||
    error.code == 'E_METHOD_NOT_FOUND' ||
    error.message.contains('panel-app');

/// 对服务器下发的不可信 unsupported[] 字段做上限校验，超限返回可读原因。
String? manifestDataError(List<UnsupportedPage> unsupported) {
  if (unsupported.length > maxUnsupportedPages) {
    return 'unsupported 条目超过 $maxUnsupportedPages 项';
  }
  for (final page in unsupported) {
    if (page.id.length > maxTitleLength ||
        page.titleFallback.length > maxTitleLength ||
        page.titleKey.length > maxTitleLength) {
      return '页面名称超过 $maxTitleLength 字符';
    }
    if (page.reasons.length > maxReasonItems ||
        page.reasonText.length > maxReasonItems) {
      return '单页原因超过 $maxReasonItems 条';
    }
    if (page.reasonText.any((text) => text.length > maxReasonLength)) {
      return '单条原因说明超过 $maxReasonLength 字符';
    }
    if (page.webPath.length > maxWebPathLength) {
      return 'Web 回退路径超过 $maxWebPathLength 字符';
    }
  }
  return null;
}
