# kore-plugin-panel-app · App 管理面板

> kore 的 App 管理面板插件（id `panel-app`）：L3 协议插件（`kore.plugin.v1`），
> 向手机优先的 Flutter App 提供 [`panel.ui.v1`](https://github.com/kore-pl/kore/blob/main/spec/panel-ui/v1/README.md)
> 契约方法（manifest / tokens / messages / config / health / client.info）。
> 形态与安全边界见 [ADR-0082](https://github.com/kore-pl/kore/blob/main/docs/DECISIONS/0082-app-client-plugin.md)；
> App 源码在本仓 `app/`，与插件同一仓库、同一版本线、同一 tag。

- 协议：`kore.plugin.v1` · `requires_kore: >=0.1.20 <0.3.0` · 生命周期 `lazy`（`idle_timeout_s: 300`）
- 能力：只有自有能力 `panel-app:ui`；**不持有** 6 项特权能力、**不代理**任何管理 API、**不读写宿主文件**
- 依赖：只依赖 [`kore/pkg/pluginapi`](https://github.com/kore-pl/kore/tree/main/pkg/pluginapi) 与 Go 标准库
- 数据：面板偏好（主题 / 密度 / 默认页）只写在 `KORE_PLUGIN_DATA` 指向的插件数据目录；**不存服务器清单 / 口令 / 会话 cookie / CSRF token / 私钥**

## 方法表

调用路径固定 `POST /api/v1/invoke/panel-app/<method>`，方法名一律带插件域前缀。

| 方法 | 用途 | 读写 | 结果 |
| --- | --- | --- | --- |
| `panel-app.manifest` | 契约版本、App 页子集、活动、不支持页、资产哈希 | 读 | `ui_contract` / `api_contract` / `min_client_version` / `pages[]`（7 页） / `supported_activities[]`（login + servers） / `unsupported[]`（38 条） / `tokens_hash` / `messages_hash` / `subset_hash` |
| `panel-app.tokens` | 设计令牌 | 读 | `panel.ui.v1` 的 `tokens.json` 显式模型（全局令牌，App 子集 = 全集） |
| `panel-app.messages` | 文案表 | 读 | `{locale, entries:[{key,text}]}`（中文主表的 App 页子集，按 key 排序） |
| `panel-app.config.get` | 读面板偏好 | 读 | `{theme, density, default_page}` |
| `panel-app.config.set` | 写面板偏好 | 写 | 合并后的完整偏好；空串 / 省略 = 保持当前值；`servers` / cookie / token / 口令一律 `E_INVALID` |
| `panel-app.health` | 健康与版本 | 读 | 版本、契约版本、子集版本、资产哈希、就绪状态（不含密钥 / 路径） |
| `panel-app.client.info` | App 客户端版本与产物元数据 | 读 | `{plugin_id, latest_version, channel, requires_kore, min_plugin_version, artifacts[], note}` |

协议保留方法 `kore.hello` / `kore.ping` / `kore.reload` / `kore.shutdown` 由内核约定，不在上表。

### `client.info` 的 v1 口径

`artifacts[]` 每项形如 `{platform, download_url, sha256, size_bytes}`，是**仓库内静态表**
（`panel.go` 的 `appClientArtifacts`）。v1 的 App 源码在本仓 `app/`，首版不登记独立下载产物，
因此返回**空数组 + note 说明**：空数组是明确的「暂无产物」，不是错误，也不下载任何东西。

## App 子集（`panel.ui.v1`）

App v1 支持 **7 页 + 登录 + 多服务器管理**，其余 **38 页**逐项声明不支持：

| 支持 | 页面 / 活动 |
| --- | --- |
| 活动 | `login`（账号 + 口令 + 验证码挑战 + TOTP；复用标准 kore 登录，不新增身份）、`servers`（设备本地服务器清单、按 origin 分区独立会话、添加/编辑/删除/切换） |
| 页面 | `dashboard` / `plugins` / `store` / `monitor` / `logs` / `settings` / `health` |

不支持的 38 页在 `manifest.unsupported[]` 里带 `reasons`（原因 id）、`reason_text`（人话原因）
与 `web_path`（Web 面板回退 hash 路由，如 `#/sites/sites?section=sites`）。App 必须显示原因与
「在 Web 面板中打开」链接（用系统浏览器打开当前服务器的 Web 面板地址），**不静默隐藏**。
0.1.1 App 支持未支持页原因 + Web 回退入口、远程明文 HTTP 警示与契约哈希比对。
子集清单的唯一真源是 `contract/panel-ui/v1/app-subset.json`。

## 多服务器边界

- 服务器清单（≤20 台，`{id, label, base_url}`）与按 origin 分区的会话**只保存在 App 设备本地**
  （平台安全存储），唯一真源在客户端，不上传、不进插件 `config`、不进服务器 `state.db`。
- 每台服务器独立登录与独立会话，不共享 cookie / CSRF；删除服务器时同时删除该 origin 的会话；
  单台服务器 401 或未安装 `panel-app` 只影响该服务器。
- 插件 `config.set` 只接受 `theme` / `density` / `default_page`；任何 `servers` 或凭据字段一律
  `E_INVALID`，文案明确「服务器清单与凭据只保存在 App 设备本地，插件不接收也不保存」。
- App 直接以用户会话调用各服务器 `/api/v1/*`（含 CSRF 双提交）；不嵌 WebView、不做跨源代理 /
  CORS、不新增服务端代理端点。

## 契约来源

`contract/panel-ui/v1/` 是 kore 仓 `spec/panel-ui/v1/` 的**按版本 vendor 副本**
（ADR-0081 §4 Q3 / ADR-0082 §3.2）：

| 文件 | 用途 | sha256 |
| --- | --- | --- |
| `ia.json` | 10 个一级导航 / 45 个页面 | `3e320a5346fd3ff0994424b9977d7d273177ea2dbaadf5ea7111e5bc8377aebb` |
| `app-subset.json` | App 子集：7 页 + login/servers，38 页不支持与 Web 回退 | `4216c8862318677b4de8cc1fb5399c6a9adcaa4dc7b6ce611c4d27073b1b4ea0` |
| `tokens.json` | 设计令牌（深浅两套） | `32dabe3a11f4c09e7221bfb5db028315f3c3c5aec32e377d385385197d675999` |
| `messages/zh-CN.json` | 中文主表 | `a494981625a1a97f49b6a5d3559796d4e636946a9568a1b0f745b63036fd7e22` |

契约是唯一真源，**本仓副本只读**：改契约先改 `kore` 仓再重新 vendor。
`manifest` / `health` 返回的哈希是**契约文件原始字节**的 sha256，客户端据此做兼容检查。
`contract_test.go` 在 kore 源码可达时（`KORE_SPEC_DIR` 或同级 `../kore`）逐字节比对，漂移即失败。

## 构建与验证

| 命令 | 作用 |
| --- | --- |
| `make build` | 产出 `bin/panel-app`（`CGO_ENABLED=0` + `GOWORK=off` + `GOAMD64=v1` + `-trimpath -buildvcs=false -s -w`） |
| `make check` | gofmt（有输出即失败）→ `go vet` → `go test -timeout 200s ./...` → `make race` |
| `make race` | 对 `./tests/boundary/...` 跑 `-race`（需 cgo） |
| `make dist` | 打包 `dist/panel-app-0.1.1.tar.gz` + `.sha256`；包内首条目 `info.json`，含 `manifest.json` / `bin/panel-app` / `contract/` / `SHA256SUMS` |
| `make clean` | 删除 `bin/` / `dist/` / `go.work.sum` |

`make dist` 位级可复现：条目固定、mtime / owner / group / mode 归一、`gzip -9n`；同一源码连跑两次 sha256 必须一致。`size_bytes` 由 `scripts/package.sh` 收敛并回写 `info.json`。

开发期跨仓联调用 `go.work`（指向同级 `../kore/pkg/pluginapi`），**不提交**（G-17：`go.mod` 里没有任何跨仓 `replace`）。需要显式使用 workspace 时给 Makefile 传 `GOWORK=<abs path>`（默认 `off`）。

## 目录

```text
kore-plugin-panel-app/
├── main.go / run.go / serve.go / handshake.go   # 协议进程：hello → 会话循环
├── methods.go / panel.go                        # 方法表与实现（含 config / health / client.info）
├── contract.go / contract_model.go / contract_messages.go  # go:embed 契约 + 显式模型 + 子集/哈希
├── config.go / logger.go                        # 运行期配置与日志（stderr）
├── contract/panel-ui/v1/                        # kore 契约的 vendor 副本（只读）
├── app/                                         # Flutter App 客户端（独立子任务维护）
├── scripts/package.sh                           # 确定性打包（make dist 调用）
├── info.json / manifest.json                    # 安装期声明 / 握手内嵌清单
├── Makefile                                     # build / dist / check / race / clean
├── tests/boundary/ tests/fault/                 # 边界用例与四类故障注入用例（G-20）
└── *_test.go                                    # 契约、方法、配置、info.json 自检
```

## 边界与明确未做（v1）

- 本插件是 App 的契约与配置来源，不是第二个 `/api/v1/invoke`：任何跨插件聚合、代理、转发都不在方法表里（ADR-0082 §3.1、ADR-0050）。
- 管理操作由 App 以各服务器的用户会话直接调用内核 API；插件看不到用户口令，也不参与认证。
- 插件 `lazy` 启动，空闲 300s 后退出，面板失败不影响主壳。
- **v1 明确未做**：商店安装以外的 38 页（文件 / 终端 / 数据库 / 站点 / SSL / DNS / 防火墙 / 容器 / 计划任务写操作等）、推送通知、生物识别解锁、证书 pin、WebView 嵌入、跨源代理 / CORS、离线缓存管理数据、插件贡献 UI、服务端多机聚合 / 统一编排（G-11「集群 / 多机」仍不做）、重型主题。

<!-- oss:begin -->
## 开源与贡献

[![CI](https://github.com/kore-pl/kore-plugin-panel-app/actions/workflows/ci.yml/badge.svg)](https://github.com/kore-pl/kore-plugin-panel-app/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Go 1.26](https://img.shields.io/badge/Go-1.26-00ADD8?logo=go&logoColor=white)](go.mod)

本仓库是 **kore** 的 `App 管理面板`（id `panel-app`），独立仓库、独立版本线、独立 CI：GitHub Actions 只手动触发（`workflow_dispatch`），按版本 tag 自动触发在 Gitea Actions（`.gitea/workflows/ci.yml`，push `v*` + 手动）。内核与协议见 [kore](https://github.com/kore-pl/kore)。

- **许可**：MIT（inbound = outbound，不要求 CLA）；提交用 `git commit -s` 签 DCO。
- **贡献**：[CONTRIBUTING.md](CONTRIBUTING.md)（构建、门禁、发版、边界）。
- **安全**：[SECURITY.md](SECURITY.md)——漏洞不要开公开 issue。
- **行为准则**：[CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)。
- **兼容性**：`protocol: kore.plugin.v1` · `requires_kore: >=0.1.20 <0.3.0` · `lifecycle: lazy` · 深度等级 `production`。
- **验证方式**：本地 `make check` 优先（GitHub CI 只手动触发，Gitea CI 按版本 tag 触发；发布前 `make dist` 连跑两次核对 sha 一致）。
- **发布产物**：`make dist` → `dist/panel-app-0.1.1.tar.gz` + `.sha256`（位级可复现，连跑两次 sha 相同）。
- **相关仓库**：[索引 kore-plugins](https://github.com/kore-pl/kore-plugins) · [协议文档](https://github.com/kore-pl/kore/blob/main/docs/PLUGIN-PROTOCOL.md) · [SDK 指南](https://github.com/kore-pl/kore/blob/main/docs/PLUGIN-SDK.md)
- **ADR**：[ADR-0082 App 客户端插件与多服务器管理](https://github.com/kore-pl/kore/blob/main/docs/DECISIONS/0082-app-client-plugin.md)

<!-- oss:end -->
