// Package main 是 kore 的 App 管理面板插件（panel-app）：L3 协议插件，
// 向 App 客户端提供 panel.ui.v1 契约方法（manifest / tokens / messages /
// config / health / client.info）。
//
// 协议面（kore.plugin.v1）：连接内核注入的 UDS → kore.hello 握手 → 会话循环
// 读 request、按方法表分发并回 response；stdout 留给协议，日志一律写 stderr。
//
// 边界（ADR-0082 §3.1 / §4.1）：本插件只持自有能力 panel-app:ui，不代理任何管理
// API、不持有 root 能力、不读写宿主文件；服务器清单与凭据只存 App 设备本地，
// 管理操作由 App 直接调用各服务器的内核 API。
package main

import (
	"os"
)

// main 按退出码区分失败：0 优雅退出、1 启动或协议失败。
func main() {
	logger := newLogger(os.Getenv("KORE_LOG_LEVEL"))
	if err := run(logger); err != nil {
		logger.Error("插件退出", "err", err)
		os.Exit(1)
	}
}
