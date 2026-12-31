package boundary

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/pengtang1024/kore/pkg/pluginapi"
)

// helloParams 是握手首帧的参数（仅取断言所需字段）。
type helloParams struct {
	PluginID     string   `json:"plugin_id"`
	Version      string   `json:"version"`
	Protocol     string   `json:"protocol"`
	RequiresKore string   `json:"requires_kore"`
	Capabilities []string `json:"capabilities"`
	Token        string   `json:"token,omitempty"`
}

// handshakeErr 扮演内核侧读取 kore.hello 并回 ok 响应（goroutine 安全）。
func (p *process) handshakeErr() (*helloParams, error) {
	_ = p.conn.SetDeadline(time.Now().Add(boundaryTimeout))
	defer func() { _ = p.conn.SetDeadline(time.Time{}) }()
	payload, err := pluginapi.ReadFrame(p.conn, pluginapi.MaxFrameSize)
	if err != nil {
		return nil, fmt.Errorf("读 kore.hello 失败: %w", err)
	}
	env, err := pluginapi.DecodeFrame(payload)
	if err != nil {
		return nil, fmt.Errorf("解码 kore.hello 失败: %w", err)
	}
	req, ok := env.(*pluginapi.Request)
	if !ok || req.Method != "kore.hello" {
		return nil, fmt.Errorf("首帧不是 kore.hello: %T", env)
	}
	var params helloParams
	if err := json.Unmarshal(req.Params, &params); err != nil {
		return nil, fmt.Errorf("解析 kore.hello 参数失败: %w", err)
	}
	response := &pluginapi.Response{
		Type:   pluginapi.TypeResponse,
		ID:     req.ID,
		ReqID:  req.ReqID,
		Result: json.RawMessage(`{"ok":true,"protocol":"` + pluginapi.Protocol + `"}`),
	}
	if err := pluginapi.WriteJSON(p.conn, response); err != nil {
		return nil, fmt.Errorf("回 kore.hello 响应失败: %w", err)
	}
	return &params, nil
}

// handshake 是 handshakeErr 的 Fatal 包装。
func (p *process) handshake(t *testing.T) *helloParams {
	t.Helper()
	params, err := p.handshakeErr()
	if err != nil {
		t.Fatalf("%v", err)
	}
	return params
}

// callErr 发一个业务请求并读回响应；reqID 用于并发场景核对归属。
func (p *process) callErr(method, params, reqID string) (*pluginapi.Response, error) {
	_ = p.conn.SetDeadline(time.Now().Add(boundaryTimeout))
	defer func() { _ = p.conn.SetDeadline(time.Time{}) }()
	request := &pluginapi.Request{
		Type: pluginapi.TypeRequest, ID: "id-" + reqID, ReqID: reqID,
		Method: method, Params: json.RawMessage(params),
	}
	if err := pluginapi.WriteJSON(p.conn, request); err != nil {
		return nil, fmt.Errorf("写 %s 请求失败: %w", method, err)
	}
	payload, err := pluginapi.ReadFrame(p.conn, pluginapi.MaxFrameSize)
	if err != nil {
		return nil, fmt.Errorf("读 %s 响应失败: %w", method, err)
	}
	env, err := pluginapi.DecodeFrame(payload)
	if err != nil {
		return nil, fmt.Errorf("解码 %s 响应失败: %w", method, err)
	}
	response, ok := env.(*pluginapi.Response)
	if !ok {
		return nil, fmt.Errorf("%s 响应帧类型是 %T，不是 response", method, env)
	}
	if response.ReqID != reqID {
		return nil, fmt.Errorf("%s 响应 req_id=%q 与请求 %q 不一致（状态串扰）", method, response.ReqID, reqID)
	}
	return response, nil
}

// call 是 callErr 的 Fatal 包装。
func (p *process) call(t *testing.T, method, params, reqID string) *pluginapi.Response {
	t.Helper()
	response, err := p.callErr(method, params, reqID)
	if err != nil {
		t.Fatalf("%v", err)
	}
	return response
}

// shutdownErr 发 kore.shutdown 并配对读回响应帧，回收进程退出码（goroutine 安全）。
func (p *process) shutdownErr() error {
	_ = p.conn.SetDeadline(time.Now().Add(boundaryTimeout))
	request := &pluginapi.Request{
		Type: pluginapi.TypeRequest, ID: "id-shutdown", ReqID: "r-shutdown",
		Method: "kore.shutdown",
	}
	_ = pluginapi.WriteJSON(p.conn, request)
	_, _ = pluginapi.ReadFrame(p.conn, pluginapi.MaxFrameSize)
	_ = p.conn.SetDeadline(time.Time{})
	_ = p.conn.Close()
	done := make(chan error, 1)
	go func() { done <- p.cmd.Wait() }()
	select {
	case err := <-done:
		p.waitErr = err
		return err
	case <-time.After(boundaryTimeout):
		return fmt.Errorf("插件在 %s 内未退出", boundaryTimeout)
	}
}

// shutdown 是 shutdownErr 的 Fatal 包装。
func (p *process) shutdown(t *testing.T) {
	t.Helper()
	if err := p.shutdownErr(); err != nil {
		t.Fatalf("%v", err)
	}
}

// assertNoDataRace 断言 -race 插桩进程没有报告数据竞争，也没有泄露令牌。
func (p *process) assertNoDataRace(t *testing.T, label string) {
	t.Helper()
	report := p.stderr.String()
	if strings.Contains(report, "DATA RACE") {
		t.Fatalf("%s: 插件报告数据竞争\n%s", label, report)
	}
	if strings.Contains(report, tokenSentinel) {
		t.Fatalf("%s: 插件日志泄露 KORE_PLUGIN_TOKEN", label)
	}
}

// assertNoSecretLeak 断言响应载荷与 stderr 都不含注入令牌或常见凭据键名。
// tokens.json 的设计令牌字段形如 "token":null（CSS 自定义属性占位），不是凭据，不在此列。
func assertNoSecretLeak(t *testing.T, label string, responses []json.RawMessage, p *process) {
	t.Helper()
	for _, raw := range responses {
		text := string(raw)
		if strings.Contains(text, tokenSentinel) {
			t.Fatalf("%s: 方法响应泄露 KORE_PLUGIN_TOKEN: %s", label, text)
		}
		lower := strings.ToLower(text)
		for _, key := range []string{`"token":"`, `"password"`, `"secret"`, `"credential"`, `"access_token"`} {
			if strings.Contains(lower, key) {
				t.Fatalf("%s: 方法响应含凭据字段 %s: %s", label, key, text)
			}
		}
	}
	if strings.Contains(p.stderr.String(), tokenSentinel) {
		t.Fatalf("%s: stderr 泄露 KORE_PLUGIN_TOKEN", label)
	}
}

// decodeResult 把响应载荷解码到显式结构。
func decodeResult(t *testing.T, raw json.RawMessage, out any) {
	t.Helper()
	if err := json.Unmarshal(raw, out); err != nil {
		t.Fatalf("解析响应载荷失败: %v（原始 %s）", err, raw)
	}
}

// healthyDataDir 建一个可写临时数据目录（等价内核按 0700 创建的 KORE_PLUGIN_DATA）。
func healthyDataDir(t *testing.T) string {
	t.Helper()
	dir := filepath.Join(t.TempDir(), "data")
	if err := os.MkdirAll(dir, 0o700); err != nil {
		t.Fatalf("建临时数据目录失败: %v", err)
	}
	return dir
}
