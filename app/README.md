# kore App · 手机优先多服务器管理面板

版本 `0.1.1+2`（与插件仓 `info.json` 版本线一致）。

`kore-plugin-panel-app/app` 是 kore 的第三端客户端（与 `panel-web` / `panel-desktop` 同族），
Flutter 3.47 / Dart 3.13，中文界面为主，遵循 `panel.ui.v1` 契约（`ui_contract == panel.ui.v1`）。
设计令牌取自 `kore/spec/panel-ui/v1/tokens.json`，与 `panel-desktop` 的深蓝黑 / 冷白双主题一致。

## 产品定位与多服务器语义

一台手机同时管理多台 kore 服务器：每台独立登录、独立会话、独立状态与页面数据，

- 服务器清单保存在设备本地 `SharedPreferences`：键 `kore.servers.v1`（JSON）、`kore.activeServer.v1`（当前 id），最多 20 台；编号 1–32 位小写字母/数字/短横线，名称 1–64 字，地址须 **完整 origin**（`scheme://host[:port]`，≤512 字、ASCII/punycode 域名、不含路径/参数/账号口令、去尾部 `/`），按 origin 判重；损坏条目启动自愈剔除。
- 每台服务器一条会话 `{origin, sessionCookie, csrfCookie, username, savedAtEpochSec}`，存平台安全存储（`flutter_secure_storage`），键按规范化 origin 分区：`kore.session.v1.<origin>`。Cookie 只随对应服务器的请求发送，绝不共享全局 cookie jar；登出、删除服务器或改地址都会清除对应会话。
- 启动时并行探测每台服务器（单台 4 秒超时，`GET /api/v1/system/info`）：200 → 在线，401 → 需要登录，网络/超时 → 离线；一台卡住不影响其它服务器。登录成功后调用 `POST /api/v1/invoke/panel-app/panel-app.manifest` 校验契约与最低客户端版本；未装 `panel-app` 插件 → 版本不兼容提示。
- manifest 同时校验 `tokens_hash` / `messages_hash` / `subset_hash` 与 `kore/spec/panel-ui/v1` 原始字节哈希一致，并对 `unsupported[]` 的条数与字段长度设上限；哈希不符或数据异常只让该服务器进入「版本不兼容」，并提示升级 App 或 `panel-app`。未装插件时给出商店与 `kored install --package panel-app-0.1.1.tar.gz --sha256 <包 sha256>` 指引（版本 ≥ 0.1.0，`requires_kore >=0.1.20 <0.3.0`）。
- 任何页面收到 401，只让该服务器的会话过期并引导回它的登录页，其它服务器保持原状。

## 页面清单（v1 支持 7 页）

| 入口 | 页面 | 数据源 |
| --- | --- | --- |
| 首页 | 服务器列表（连接/切换、增删改、状态） | 本地清单 + 逐台探测 + manifest |
| 登录 | 账号 + 口令 + 验证码（图片 / 文本题）+ TOTP + 429 倒计时 | `/api/v1/auth/login`、`/api/v1/auth/captcha` |
| 底部导航 | 概览 | `/api/v1/system/info`、`/plugins`、`/system/metrics` |
| 底部导航 | 插件（启用/停用需确认） | `/api/v1/plugins`、`/plugins/{id}/enable|disable` |
| 底部导航 | 商店（v1 只读，注明安装去 Web 面板） | `/api/v1/store/plugins`、`/plugins` |
| 底部导航 | 监控（含历史曲线与刷新） | `/api/v1/system/metrics`、`/invoke/monitor/monitor.system` |
| 更多 | 日志（来源选择 + tail 行） | `/invoke/logs/logs.sources`、`logs.tail` |
| 更多 | 系统体检 | `/api/v1/system/info`、`/plugins` |
| 更多 | 设置（账号、深浅主题、服务器管理、退出登录） | `/api/v1/auth/session`、`/api/v1/auth/logout` |
| 更多 | 未支持的页面（38 页原因 + 系统浏览器打开 Web 面板） | `panel-app.manifest` 的 `unsupported[]` |

每页都有加载 / 空 / 错误 / 未装插件 / 需要登录态与明确下一步；写请求带 `X-Kore-CSRF` 双提交头。
其余 38 页不在 App 子集内，但在「未支持的页面」逐条展示原因与同源 Web 面板入口：
仅允许以 `#/` 开头、无空白/控制字符/反斜杠、解析后无 scheme/host 的纯 fragment，
拼到当前服务器 `baseUrl` 后用系统浏览器（`url_launcher`）打开；异常链接禁用并提示「该链接不受支持」，
打不开时自动复制链接并提示。

## 运行、测试与构建

项目约定：**测试与验证在 VM 内执行**，宿主机只写代码与静态检查。依赖仅用 pub 缓存已有版本
（`http ^1.6.0`、`shared_preferences ^2.5.6`、`flutter_secure_storage ^10.3.4`、`url_launcher ^6.3.2`、`flutter_lints ^6.0.0`、`cupertino_icons ^1.0.8`），不引入其它包。

```bash
cd kore-plugin-panel-app/app
export PUB_HOSTED_URL=https://pub.flutter-io.cn
export FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn
flutter pub get
flutter analyze
flutter test
flutter test --update-goldens      # 生成 golden PNG 到 test/golden/goldens/
flutter build apk --release        # Android 构建（flutter create 仅保留 android 平台）
```

Golden 测试需使用**同时覆盖拉丁字母/数字与中文**的字体（仅含 CJK 的字体会让 Kore、地址与数字变成豆腐块）。
优先取环境变量 `KORE_APP_TEST_FONT`，未设置时依次尝试
`/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc`、
`/usr/share/fonts/truetype/sarasa/SarasaUiSC-Regular.ttf`、
`$HOME/.local/share/fonts/sarasa/SarasaUiSC-Regular.ttf`，加载为 `KoreSans` 供全部显式主题样式使用；
均不可用时打印提示并 skip。golden 覆盖 390×844 与 1440×900 的服务器页（有数据 / 空态）、
登录页、概览页、更多页。

### 双真实服务器 E2E

默认 skip。设置 `KORE_APP_E2E_SERVERS` 后连两台真实 kored，校验登录、manifest、会话隔离与切换；
测试不输出口令：

```bash
KORE_APP_E2E_SERVERS='主机A|http://127.0.0.1:8787|admin|***;主机B|http://127.0.0.1:8788|admin|***' \
  flutter test test/integration/two_servers_e2e_test.dart
```

## 安全边界

- 安全存储只保存 `kore_session` / `kore_csrf` 与显示用账号名；**不保存口令、OTP 或任何服务器管理密码**。
- 服务器清单与主题偏好只存设备本地，插件 `config` 不接收、不保存客户端凭据。
- 明文 `http://` 地址允许用于本机回环（`127.0.0.1` / `localhost` / `::1`）；远程明文 HTTP 在服务器卡片、添加/编辑表单与登录页显示明确警示（建议 HTTPS 反代或 SSH 隧道），不阻断使用、不提供「跳过证书校验」；不做证书固定，使用系统信任链。
- `HttpTransport` 关闭自动重定向（`followRedirects = false`）；3xx 归一为 `E_REDIRECT` 明确错误，不吸收跳转响应 cookie、不跟随到异源，防止会话凭据外泄。
- 响应体流式读取上限 4 MiB，超限归一为 `E_PROTOCOL`，避免异常响应耗尽内存。
- Android `AndroidManifest.xml` 显式 `android:allowBackup="false"`（不把本地清单与会话交给系统备份）与 `android:usesCleartextTraffic="true"`（允许 ADR-0082 约定的远程明文 HTTP 并配警示文案，Android 9+ 默认禁止明文）。
- 429 严格按 `Retry-After` 倒计时，不自动重试；登录挑战（验证码 / TOTP）按后端状态码显式分流。

## 明确未做（v1）

- 38 个非子集页面的原生 UI（已提供原因与 Web 面板入口）；商店安装 / 升级（v1 只读）。
- 改密、2FA 管理、会话设备管理、告警中心、终端、 SSE 进度流。
- iOS / 桌面构建（工程仅保留 android 平台）；证书固定、WebView 嵌入、跨源代理与生物识别解锁。
- release APK 目前使用模板 debug 签名，生产签名密钥待用户提供；清单 JSON 损坏静默归空（P2-3）延后处理。
