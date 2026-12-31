// Package boundary 是 panel-app 的黑盒边界用例（G-20 判据①）。
//
// panel-app 是单 main 包，测试无法 import 内部执行面；全部用例拉真实二进制、
// 走真实 UDS 与 kore.plugin.v1 帧协议，不 mock、不写恒真断言。
// 四类覆盖分别落在 invalid_input_test.go（异常输入）、concurrency_test.go（并发）、
// permission_test.go（权限）、exhaust_test.go（资源耗尽）；
// info_contract_test.go 与 result_invariants_test.go 核对 info.json 契约与方法返回不变量。
package boundary

import (
	"bytes"
	"fmt"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"
)

const (
	// boundaryTimeout 是单次协议交互的超时预算。
	boundaryTimeout = 10 * time.Second
	// helloGrace 覆盖插件 2s 握手预算与进程启动余量。
	helloGrace = 6 * time.Second
	// tokenSentinel 是注入到 KORE_PLUGIN_TOKEN 的哨兵值，用于断言响应与日志不泄露凭据。
	tokenSentinel = "sentinel-panel-app-token-do-not-leak"
	// shPrefixKey 是「用 sh -c 前缀施加 rlimit」的内部环境键，不落进插件环境。
	shPrefixKey = "__SH_PREFIX"
)

var (
	rootDir  string
	plainBin string
	raceBin  string
)

// TestMain 从当前源码构建两个真实二进制：plainBin 用于功能/权限/资源用例，
// raceBin 带 -race 插桩，用于并发用例（只有插桩过的进程，"并发无数据竞争"才被验证）。
func TestMain(m *testing.M) {
	code := func() int {
		dir, err := os.Getwd()
		if err != nil {
			fmt.Fprintf(os.Stderr, "取工作目录失败: %v\n", err)
			return 1
		}
		rootDir = findRoot(dir)
		if rootDir == "" {
			fmt.Fprintln(os.Stderr, "未找到仓根（含 go.mod）")
			return 1
		}
		outDir, err := os.MkdirTemp("", "kore-panel-app-boundary-")
		if err != nil {
			fmt.Fprintf(os.Stderr, "建临时构建目录失败: %v\n", err)
			return 1
		}
		defer func() { _ = os.RemoveAll(outDir) }()

		plainBin = filepath.Join(outDir, "panel-app")
		if out, buildErr := buildBinary(plainBin, false); buildErr != nil {
			fmt.Fprintf(os.Stderr, "构建 panel-app 失败: %v\n%s\n", buildErr, out)
			return 1
		}
		raceBin = filepath.Join(outDir, "panel-app-race")
		if out, buildErr := buildBinary(raceBin, true); buildErr != nil {
			fmt.Fprintf(os.Stderr, "构建 -race 插桩 panel-app 失败: %v\n%s\n", buildErr, out)
			return 1
		}
		return m.Run()
	}()
	os.Exit(code)
}

// findRoot 从起点向上找含 go.mod 的仓根。
func findRoot(start string) string {
	dir := start
	for i := 0; i < 8; i++ {
		if _, err := os.Stat(filepath.Join(dir, "go.mod")); err == nil {
			return dir
		}
		parent := filepath.Dir(dir)
		if parent == dir {
			return ""
		}
		dir = parent
	}
	return ""
}

// buildBinary 在仓根构建插件；race=true 时开启 -race 插桩（需 cgo）。
func buildBinary(out string, race bool) ([]byte, error) {
	args := []string{"build", "-trimpath", "-buildvcs=false", "-o", out}
	if race {
		args = append(args, "-race")
	}
	args = append(args, ".")
	cmd := exec.Command("go", args...)
	cmd.Dir = rootDir
	if race {
		cmd.Env = append(os.Environ(), "CGO_ENABLED=1", "GOWORK=off")
	} else {
		cmd.Env = append(os.Environ(), "CGO_ENABLED=0", "GOWORK=off")
	}
	return cmd.CombinedOutput()
}

// syncBuffer 是并发安全的 stderr 收集器，保证 -race 报告被完整读回。
type syncBuffer struct {
	mu  sync.Mutex
	buf bytes.Buffer
}

func (b *syncBuffer) Write(p []byte) (int, error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.buf.Write(p)
}

func (b *syncBuffer) String() string {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.buf.String()
}

// process 是一个真实插件进程 + 测试扮演的内核侧连接。
type process struct {
	cmd     *exec.Cmd
	conn    net.Conn
	stderr  *syncBuffer
	waitErr error
}

// startPluginNoFatal 在临时 UDS 上拉起真实插件；错误以返回值给出（goroutine 安全）。
// dataDir 为空时显式不设置 KORE_PLUGIN_DATA（用于验证 fail-closed）。
func startPluginNoFatal(binary, dataDir string, extraEnv map[string]string) (*process, func(), error) {
	dir, err := os.MkdirTemp("", "kore-pa-boundary-")
	if err != nil {
		return nil, func() {}, fmt.Errorf("建临时运行目录失败: %w", err)
	}
	sock := filepath.Join(dir, "kore.sock")
	ln, err := net.Listen("unix", sock)
	if err != nil {
		_ = os.RemoveAll(dir)
		return nil, func() {}, fmt.Errorf("监听临时 UDS 失败: %w", err)
	}

	shPrefix := extraEnv[shPrefixKey]
	var cmd *exec.Cmd
	if shPrefix != "" {
		cmd = exec.Command("sh", "-c", shPrefix+`; exec "$0"`, binary)
	} else {
		cmd = exec.Command(binary)
	}
	merged := map[string]string{}
	for _, kv := range os.Environ() {
		if key, value, ok := strings.Cut(kv, "="); ok {
			merged[key] = value
		}
	}
	merged["KORE_PLUGIN_SOCK"] = sock
	merged["KORE_PLUGIN_ID"] = "panel-app"
	merged["KORE_PLUGIN_TOKEN"] = tokenSentinel
	merged["KORE_LOG_LEVEL"] = "error"
	if dataDir != "" {
		merged["KORE_PLUGIN_DATA"] = dataDir
	} else {
		delete(merged, "KORE_PLUGIN_DATA")
	}
	for key, value := range extraEnv {
		if key == shPrefixKey {
			continue
		}
		merged[key] = value
	}
	cmd.Env = make([]string, 0, len(merged))
	for key, value := range merged {
		cmd.Env = append(cmd.Env, key+"="+value)
	}
	stderr := &syncBuffer{}
	cmd.Stderr = stderr
	if err := cmd.Start(); err != nil {
		_ = ln.Close()
		_ = os.RemoveAll(dir)
		return nil, func() {}, fmt.Errorf("启动插件失败: %w", err)
	}
	p := &process{cmd: cmd, stderr: stderr}
	cleanup := func() {
		if p.conn != nil {
			_ = p.conn.Close()
		}
		if cmd.Process != nil && cmd.ProcessState == nil {
			_ = cmd.Process.Kill()
			_, _ = cmd.Process.Wait()
		}
		_ = ln.Close()
		_ = os.RemoveAll(dir)
	}

	type accepted struct {
		conn net.Conn
		err  error
	}
	ch := make(chan accepted, 1)
	go func() {
		conn, acceptErr := ln.Accept()
		ch <- accepted{conn: conn, err: acceptErr}
	}()
	select {
	case got := <-ch:
		_ = ln.Close()
		if got.err != nil {
			cleanup()
			return nil, func() {}, fmt.Errorf("接受插件连接失败: %w", got.err)
		}
		p.conn = got.conn
		return p, cleanup, nil
	case <-time.After(helloGrace):
		_ = ln.Close()
		cleanup()
		return nil, func() {}, fmt.Errorf("%s 内未收到插件连接（stderr=%s）", helloGrace, stderr.String())
	}
}

// startPlugin 是 startPluginNoFatal 的 Fatal 包装。
func startPlugin(t *testing.T, binary, dataDir string, extraEnv map[string]string) *process {
	t.Helper()
	p, cleanup, err := startPluginNoFatal(binary, dataDir, extraEnv)
	if err != nil {
		t.Fatalf("拉起插件失败: %v", err)
	}
	t.Cleanup(cleanup)
	return p
}
