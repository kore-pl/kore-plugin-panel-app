# Changelog

本文件记录本仓的版本变更。格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，
版本号遵循 [SemVer](https://semver.org/lang/zh-CN/)。

## [Unreleased]

## [0.1.1] - 2026-12-31

### 变更

- 版本线与 App 客户端 0.1.1 对齐：`info.json.version` / `manifest.json.version` /
  `panel-app.client.info.latest_version` 同步到 `0.1.1`（与 `app/pubspec.yaml` 同版本线、同 tag）。
- 保持向后兼容：`contract.go.minClientVersion` 与 `minAppPluginVersion` 维持 `0.1.0`，
  0.1.1 App 仍可连接 0.1.0 插件；内嵌契约四文件未改，三哈希（tokens / messages / subset）与
  0.1.0 一致。插件方法面与对外字段不变，无破坏性变更。
- 同版本线 App 侧（源码在 `app/`）补齐架构评审 P0/P1 项：不支持页原因 + 「在 Web 面板中打开」
  回退入口（系统浏览器外开、同源 `#/` 校验）、远程明文 HTTP 警示与 HTTPS 反代建议、
  `tokens_hash` / `messages_hash` / `subset_hash` 契约哈希比对、未装 / 版本不匹配的
  `kore-plugins` 商店与 `kored install` 可执行指引、`base_url` 仅接收完整 origin、
  禁用 HTTP 重定向防凭据跨源、编辑失败不再误清旧会话。
- 同步版本断言（`info_test.go` / `panel_test.go` / `tests/boundary/`）与 README / CONTRIBUTING /
  SECURITY 的版本口径；`dist/panel-app-0.1.1.tar.gz` 由 `make dist` 确定性打包并回填 `size_bytes`。

## [0.1.0] - 2026-12-31

### 新增

- L3 协议插件骨架（`kore.plugin.v1`，生命周期 `lazy`，`idle_timeout_s: 300`），id `panel-app`，自有能力仅 `panel-app:ui`。
- 方法面：`panel-app.manifest`、`panel-app.tokens`、`panel-app.messages`、
  `panel-app.config.get`、`panel-app.config.set`、`panel-app.health`、
  `panel-app.client.info`。`manifest` 另返回 `supported_activities`（`login` + `servers`）与 `subset_hash`。
- `panel.ui.v1` 契约按版本 vendor 到 `contract/panel-ui/v1/`（`ia.json` /
  `app-subset.json` / `tokens.json` / `messages/zh-CN.json`），以 `go:embed` 打入二进制；
  `manifest` / `health` 返回契约文件原始字节的 sha256。
- App 子集：7 页支持 + `login` / `servers` 两项活动，38 页不支持（App 口径原因 + Web 回退 hash）。
- `messages` 返回中文主表的 App 页子集；`tokens` 返回全局设计令牌的显式模型。
- `panel-app.config.*` 只读写 `KORE_PLUGIN_DATA` 下的 `config.json`（0600，原子写），
  字段白名单为 `theme` / `density` / `default_page`；`servers`、cookie、token、口令等一律
  `E_INVALID`，并明确「服务器清单与凭据只保存在 App 设备本地，插件不接收也不保存」。
- `panel-app.client.info` 返回 App 客户端版本信息；v1 源码在本仓 `app/`，不登记独立下载产物。
- 多服务器由 App 客户端实现：设备本地服务器清单（≤20 台）、按 origin 分区的独立会话、
  可添加 / 编辑 / 删除 / 切换，不共享 cookie；插件不参与服务器清单与凭据存储。
- `make dist` 产出 `info.json` 首条目、含 `manifest.json` / `bin/panel-app` / `contract/` /
  `SHA256SUMS` 的可复现 tar.gz，并收敛回填 `size_bytes`。
- `tests/boundary/` 与 `tests/fault/`（四类故障注入）按 `depth_level: production` 交付。
- 开源资产与 CI：MIT LICENSE、README、CONTRIBUTING、CODE_OF_CONDUCT、SECURITY、
  GitHub 手动触发 CI 与 Gitea 版本 tag 触发 CI。

### 明确未做（v1）

- 除 7 页子集外的 38 页（商店安装以外的文件管理、终端、数据库、站点、SSL、DNS、防火墙、
  容器、计划任务写操作等），只在 `app-subset.json` 声明原因与 Web 回退。
- 推送通知、生物识别解锁、证书 pin、WebView 嵌入、跨源代理 / CORS、离线缓存管理数据、
  插件贡献 UI、服务端多机聚合 / 统一编排（G-11「集群 / 多机」仍不做）。

[Unreleased]: https://github.com/kore-pl/kore-plugin-panel-app/compare/v0.1.1...HEAD
[0.1.1]: https://github.com/kore-pl/kore-plugin-panel-app/releases/tag/v0.1.1
[0.1.0]: https://github.com/kore-pl/kore-plugin-panel-app/releases/tag/v0.1.0
