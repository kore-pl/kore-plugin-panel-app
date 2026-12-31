package main

import (
	"encoding/json"
	"os"
	"path/filepath"
	"reflect"
	"slices"
	"strings"
	"testing"

	"github.com/pengtang1024/kore/pkg/pluginapi"
)

// TestManifest 校验 manifest 的契约版本、App 页子集、活动与哈希来源。
func TestManifest(t *testing.T) {
	plugin := newTestPlugin(t)
	result := decodeResult[manifestResult](t, invoke(t, plugin, pluginID+".manifest", ""))

	if result.UIContract != uiContract {
		t.Fatalf("ui_contract = %q，期望 %q", result.UIContract, uiContract)
	}
	if result.APIContract != apiContract {
		t.Fatalf("api_contract = %q，期望 %q", result.APIContract, apiContract)
	}
	if result.MinClientVersion != minClientVersion {
		t.Fatalf("min_client_version = %q，期望 %q", result.MinClientVersion, minClientVersion)
	}
	if len(result.Pages) != 7 {
		t.Fatalf("pages 数 = %d，期望 7", len(result.Pages))
	}
	for index, page := range result.Pages {
		if page.ID == "" || page.Kind != pageKindPage || page.Hub == "" || page.TitleKey == "" || page.MinCapability == "" {
			t.Fatalf("pages[%d] 字段不完整: %+v", index, page)
		}
		if index > 0 && result.Pages[index-1].Order > page.Order {
			t.Fatalf("pages 未按 order 升序: %d > %d", result.Pages[index-1].Order, page.Order)
		}
	}
	wantActivities := []string{"login", "servers"}
	if len(result.SupportedActivities) != len(wantActivities) {
		t.Fatalf("supported_activities 数 = %d，期望 %d", len(result.SupportedActivities), len(wantActivities))
	}
	for index, id := range wantActivities {
		activity := result.SupportedActivities[index]
		if activity.ID != id || activity.Title == "" || activity.Note == "" {
			t.Fatalf("supported_activities[%d] = %+v，期望 id=%q 且 title/note 非空", index, activity, id)
		}
	}
	if len(result.Unsupported) != 38 {
		t.Fatalf("unsupported 数 = %d，期望 38", len(result.Unsupported))
	}
	if result.TokensHash != hashHex(tokensJSON) || result.MessagesHash != hashHex(messagesJSON) || result.SubsetHash != hashHex(appSubsetJSON) {
		t.Fatalf("哈希必须来自契约文件原始字节: tokens=%s messages=%s subset=%s",
			result.TokensHash, result.MessagesHash, result.SubsetHash)
	}
}

// TestTokens 校验令牌方法返回显式模型且与契约文件无损一致。
func TestTokens(t *testing.T) {
	plugin := newTestPlugin(t)
	response := invoke(t, plugin, pluginID+".tokens", "")
	tokens := decodeResult[tokensDocument](t, response)
	if tokens.Contract != uiContract {
		t.Fatalf("tokens.contract = %q，期望 %q", tokens.Contract, uiContract)
	}
	if len(tokens.Color[themeDark]) == 0 || len(tokens.Color[themeLight]) == 0 {
		t.Fatal("tokens.color 必须同时含 dark / light 两套")
	}
	if len(tokens.Space) == 0 || len(tokens.Layer) == 0 {
		t.Fatal("tokens.space / layer 不能为空")
	}
	if tokens.Notes == nil {
		t.Fatal("tokens.notes 必须是数组")
	}
	// 显式模型对契约文件必须无损：否则新增字段会被静默丢弃。
	assertSemanticallyEqual(t, tokensJSON, response.Result)
}

// TestMessages 校验 App 文案子集：可解析、按 key 排序、是契约子集且覆盖通用键。
func TestMessages(t *testing.T) {
	plugin := newTestPlugin(t)
	result := decodeResult[messagesResult](t, invoke(t, plugin, pluginID+".messages", ""))
	if result.Locale != messagesLocale {
		t.Fatalf("locale = %q，期望 %q", result.Locale, messagesLocale)
	}
	if len(result.Entries) == 0 {
		t.Fatal("entries 不能为空")
	}
	if !slices.IsSortedFunc(result.Entries, func(left, right messageEntry) int { return strings.Compare(left.Key, right.Key) }) {
		t.Fatal("entries 必须按 key 排序")
	}
	full := fullMessages(t)
	keys := make(map[string]struct{}, len(result.Entries))
	for index, entry := range result.Entries {
		if entry.Key == "" {
			t.Fatalf("entries[%d] key 为空", index)
		}
		if entry.Text == "" {
			t.Fatalf("中文主表的 %q 不能为空（英文缺译才允许空）", entry.Key)
		}
		if _, ok := full[entry.Key]; !ok {
			t.Fatalf("返回了契约里不存在的文案键 %q", entry.Key)
		}
		keys[entry.Key] = struct{}{}
	}
	for key := range full {
		if strings.HasPrefix(key, "common.") {
			if _, ok := keys[key]; !ok {
				t.Fatalf("App 子集缺通用文案 %q", key)
			}
		}
	}
	for _, page := range plugin.contract.pages {
		if page.TitleKey == "" {
			continue
		}
		if _, ok := keys[page.TitleKey]; !ok {
			t.Fatalf("App 子集缺页面标题键 %q", page.TitleKey)
		}
	}
	// 不支持页面的导航文案不应下发（App 不渲染它们）。
	if _, ok := keys["nav.sites"]; ok {
		t.Fatal("App 子集不应包含不支持页面 nav.sites")
	}
}

// TestConfigRoundTrip 校验偏好读写的往返、默认值与非法值拒绝。
func TestConfigRoundTrip(t *testing.T) {
	plugin := newTestPlugin(t)

	initial := decodeResult[panelConfig](t, invoke(t, plugin, pluginID+".config.get", ""))
	if !reflect.DeepEqual(initial, defaultPanelConfig()) {
		t.Fatalf("首次读取 = %+v，期望默认值 %+v", initial, defaultPanelConfig())
	}

	updated := decodeResult[panelConfig](t, invoke(t, plugin, pluginID+".config.set",
		`{"theme":"light","density":"compact","default_page":"plugins"}`))
	if updated.Theme != themeLight || updated.Density != densityCompact || updated.DefaultPage != "plugins" {
		t.Fatalf("写入结果 = %+v", updated)
	}

	reloaded := decodeResult[panelConfig](t, invoke(t, plugin, pluginID+".config.get", ""))
	if !reflect.DeepEqual(reloaded, updated) {
		t.Fatalf("往返后 = %+v，期望 %+v", reloaded, updated)
	}

	// 空串 / 省略 = 保持当前值：只改密度，其余不变。
	partial := decodeResult[panelConfig](t, invoke(t, plugin, pluginID+".config.set", `{"density":"comfortable"}`))
	if partial.Theme != themeLight || partial.DefaultPage != "plugins" || partial.Density != densityComfortable {
		t.Fatalf("部分更新 = %+v", partial)
	}

	// 文件权限必须是 0600（偏好不属于他人）。
	info, err := os.Stat(filepath.Join(plugin.cfg.dataDir, configFileName))
	if err != nil {
		t.Fatalf("stat 偏好文件: %v", err)
	}
	if mode := info.Mode().Perm(); mode != 0o600 {
		t.Fatalf("偏好文件 mode = %04o，期望 0600", mode)
	}

	for name, params := range map[string]string{
		"未知主题":            `{"theme":"neon"}`,
		"未知密度":            `{"density":"huge"}`,
		"未知默认页":           `{"default_page":"nope"}`,
		"不支持页作默认页":        `{"default_page":"sites"}`,
		"登录活动作默认页":        `{"default_page":"login"}`,
		"服务器活动作默认页":       `{"default_page":"servers"}`,
		"参数不是对象":          `[]`,
		"servers 字段":      `{"servers":[]}`,
		"服务器清单带 base_url": `{"servers":[{"id":"local","label":"本机","base_url":"http://127.0.0.1:8787"}]}`,
		"口令字段":            `{"password":"secret"}`,
		"cookie 字段":       `{"cookie":"kore_session=secret"}`,
		"token 字段":        `{"token":"secret"}`,
	} {
		response := invoke(t, plugin, pluginID+".config.set", params)
		if response.Error == nil || response.Error.Code != pluginapi.E_INVALID {
			t.Fatalf("%s：期望 E_INVALID，实际 %+v", name, response.Error)
		}
		if !strings.Contains(response.Error.Message, "服务器清单与凭据只保存在 App 设备本地，插件不接收也不保存") &&
			!strings.Contains(response.Error.Message, "请") {
			t.Fatalf("%s：错误文案缺少明确提示: %q", name, response.Error.Message)
		}
	}
}

// TestConfigRequiresDataDir 校验没有数据目录时 fail-closed，不落到宿主路径。
func TestConfigRequiresDataDir(t *testing.T) {
	cfg := testConfig(t)
	cfg.dataDir = ""
	plugin, err := newPanelPlugin(cfg)
	if err != nil {
		t.Fatalf("构造插件失败: %v", err)
	}
	for _, method := range []string{pluginID + ".config.get", pluginID + ".config.set"} {
		response := invoke(t, plugin, method, `{"theme":"light"}`)
		if response.Error == nil || response.Error.Code != pluginapi.E_UNSUPPORTED {
			t.Fatalf("%s：期望 E_UNSUPPORTED，实际 %+v", method, response.Error)
		}
	}
}

// TestHealth 校验 health 字段齐全、无密钥、数据目录状态如实。
func TestHealth(t *testing.T) {
	plugin := newTestPlugin(t)
	result := decodeResult[healthResult](t, invoke(t, plugin, pluginID+".health", ""))
	if result.Status != "ready" || result.PluginID != pluginID || result.Version != "0.1.1" {
		t.Fatalf("health 基本字段 = %+v", result)
	}
	if result.Protocol != pluginapi.Protocol {
		t.Fatalf("protocol = %q，期望 %q", result.Protocol, pluginapi.Protocol)
	}
	if result.UIContract != uiContract || result.APIContract != apiContract {
		t.Fatalf("契约版本 = %q / %q", result.UIContract, result.APIContract)
	}
	if result.SubsetVersion == "" || result.TokensHash == "" || result.MessagesHash == "" || result.IAHash == "" || result.SubsetHash == "" {
		t.Fatalf("health 缺资产信息: %+v", result)
	}
	if result.Pages != 7 || result.Unsupported != 38 {
		t.Fatalf("health 计数 = pages %d / unsupported %d", result.Pages, result.Unsupported)
	}
	if !result.DataDirReady {
		t.Fatal("临时数据目录应报告就绪")
	}
	raw, err := json.Marshal(result)
	if err != nil {
		t.Fatalf("序列化 health: %v", err)
	}
	// 不返回密钥 / 路径：只允许白名单字段名出现。
	var fields map[string]json.RawMessage
	if err := json.Unmarshal(raw, &fields); err != nil {
		t.Fatalf("解析 health: %v", err)
	}
	allowed := []string{"status", "plugin_id", "version", "protocol", "ui_contract", "api_contract",
		"subset_version", "tokens_hash", "messages_hash", "ia_hash", "subset_hash",
		"pages", "unsupported", "client_artifacts", "uptime_s", "data_dir_ready"}
	for field := range fields {
		if !slices.Contains(allowed, field) {
			t.Fatalf("health 出现未声明字段 %q（可能泄漏内部信息）", field)
		}
	}
	if strings.Contains(string(raw), plugin.cfg.dataDir) {
		t.Fatal("health 不得包含数据目录路径")
	}
}

// TestClientInfo 校验 client.info 形状：版本、通道、兼容区间与显式产物数组。
func TestClientInfo(t *testing.T) {
	plugin := newTestPlugin(t)
	result := decodeResult[clientInfoResult](t, invoke(t, plugin, pluginID+".client.info", ""))
	if result.PluginID != pluginID {
		t.Fatalf("plugin_id = %q", result.PluginID)
	}
	if result.LatestVersion != appClientVersion || result.MinPluginVersion != minAppPluginVersion {
		t.Fatalf("版本字段 = %+v", result)
	}
	if result.LatestVersion != "0.1.1" || result.MinPluginVersion != "0.1.0" {
		t.Fatalf("client.info 版本口径 = %+v，期望 latest_version=0.1.1 / min_plugin_version=0.1.0", result)
	}
	if result.Channel != appClientChannel {
		t.Fatalf("channel = %q", result.Channel)
	}
	if result.RequiresKore != plugin.cfg.requiresKore {
		t.Fatalf("requires_kore = %q，期望 %q", result.RequiresKore, plugin.cfg.requiresKore)
	}
	if result.Artifacts == nil {
		t.Fatal("artifacts 必须是数组（v1 为空）而不是 null")
	}
	if result.Note == "" {
		t.Fatal("产物为空时必须说明原因")
	}
	seen := make(map[string]struct{}, len(result.Artifacts))
	for index, artifact := range result.Artifacts {
		if artifact.Platform == "" || artifact.DownloadURL == "" || len(artifact.SHA256) != 64 || artifact.SizeBytes <= 0 {
			t.Fatalf("artifacts[%d] 字段不完整: %+v", index, artifact)
		}
		if _, duplicated := seen[artifact.Platform]; duplicated {
			t.Fatalf("artifacts 平台重复: %s", artifact.Platform)
		}
		seen[artifact.Platform] = struct{}{}
	}
}

// TestMethodTableMatchesInfoJSON 校验方法表与 info.json.triggers 一一对应（防三处漂移）。
func TestMethodTableMatchesInfoJSON(t *testing.T) {
	data, err := os.ReadFile("info.json")
	if err != nil {
		t.Fatalf("读取 info.json: %v", err)
	}
	var info struct {
		Triggers []string `json:"triggers"`
	}
	if err := json.Unmarshal(data, &info); err != nil {
		t.Fatalf("解析 info.json: %v", err)
	}
	declared := make([]string, 0, len(info.Triggers))
	for _, trigger := range info.Triggers {
		action, ok := strings.CutPrefix(trigger, "invoke:")
		if !ok {
			t.Fatalf("trigger %q 不是 invoke 类型", trigger)
		}
		declared = append(declared, pluginID+"."+action)
	}
	implemented := make([]string, 0, len(methodTable))
	for _, spec := range methodTable {
		implemented = append(implemented, spec.name)
		if !strings.HasPrefix(spec.name, pluginID+".") {
			t.Fatalf("方法 %q 缺插件域前缀 %s.", spec.name, pluginID)
		}
	}
	slices.Sort(declared)
	slices.Sort(implemented)
	if !slices.Equal(declared, implemented) {
		t.Fatalf("info.json.triggers = %v，方法表 = %v", declared, implemented)
	}
}

// fullMessages 读取内嵌完整中文文案表（不过滤），用于子集断言。
func fullMessages(t *testing.T) map[string]string {
	t.Helper()
	var doc messagesDocument
	if err := json.Unmarshal(messagesJSON, &doc); err != nil {
		t.Fatalf("解析中文文案表: %v", err)
	}
	return doc.Entries
}

// assertSemanticallyEqual 比较原始 JSON 与重新编码的 JSON 语义是否完全一致。
func assertSemanticallyEqual(t *testing.T, wantRaw, gotRaw []byte) {
	t.Helper()
	var want, got any
	if err := json.Unmarshal(wantRaw, &want); err != nil {
		t.Fatalf("解析原始 JSON: %v", err)
	}
	if err := json.Unmarshal(gotRaw, &got); err != nil {
		t.Fatalf("解析结果 JSON: %v", err)
	}
	wantJSON, _ := json.Marshal(want)
	gotJSON, _ := json.Marshal(got)
	if string(wantJSON) != string(gotJSON) {
		t.Fatal("显式模型对契约文件有损：字段被丢弃或改名")
	}
}
