package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"io/fs"
	"os"
	"path/filepath"
	"testing"
)

// koreContractDir 返回 kore 仓 spec/panel-ui/v1 的位置：
// KORE_SPEC_DIR 优先，否则按兄弟仓布局 ../kore/spec/panel-ui/v1。
// 本仓独立成仓，因此跨仓一致性用例在 kore 源码不可达时显式 skip，而不是失败。
func koreContractDir(t *testing.T) string {
	t.Helper()
	if dir := os.Getenv("KORE_SPEC_DIR"); dir != "" {
		return dir
	}
	return filepath.Join("..", "kore", "spec", "panel-ui", "v1")
}

// TestContractMatchesKore 校验 vendored 契约与 kore 真源逐字节一致（漂移即失败）。
func TestContractMatchesKore(t *testing.T) {
	dir := koreContractDir(t)
	if info, err := os.Stat(dir); err != nil || !info.IsDir() {
		t.Skipf("kore 契约目录不可达（%s）：本用例只在带 kore 源码的环境运行", dir)
	}
	cases := []struct {
		name     string
		embedded []byte
	}{
		{name: "ia.json", embedded: iaJSON},
		{name: "app-subset.json", embedded: appSubsetJSON},
		{name: "tokens.json", embedded: tokensJSON},
		{name: filepath.Join("messages", "zh-CN.json"), embedded: messagesJSON},
	}
	for _, testCase := range cases {
		t.Run(testCase.name, func(t *testing.T) {
			path := filepath.Join(dir, testCase.name)
			want, err := os.ReadFile(path)
			if errors.Is(err, fs.ErrNotExist) {
				t.Skipf("kore 契约缺 %s：上游尚未交付该文件", path)
			}
			if err != nil {
				t.Fatalf("读取 %s: %v", path, err)
			}
			if !bytes.Equal(want, testCase.embedded) {
				t.Fatalf("契约漂移：%s 与 kore 真源不一致（sha256 %s != %s），请重新 vendor 并同步 CHANGELOG",
					testCase.name, hashHex(testCase.embedded), hashHex(want))
			}
		})
	}
}

// TestContractHashes 锁定当前契约哈希：vendor 更新时此用例失败，强制同步 manifest 的对外口径。
// 哈希是客户端兼容检查的依据，不能随构建环境变化。
func TestContractHashes(t *testing.T) {
	plugin := newTestPlugin(t)
	if got := plugin.contract.tokensHash; got != hashHex(tokensJSON) {
		t.Fatalf("tokensHash = %s，期望契约文件原始字节的 sha256 %s", got, hashHex(tokensJSON))
	}
	if got := plugin.contract.messagesHash; got != hashHex(messagesJSON) {
		t.Fatalf("messagesHash = %s，期望 %s", got, hashHex(messagesJSON))
	}
	if got := plugin.contract.iaHash; got != hashHex(iaJSON) {
		t.Fatalf("iaHash = %s，期望 %s", got, hashHex(iaJSON))
	}
	if got := plugin.contract.subsetHash; got != hashHex(appSubsetJSON) {
		t.Fatalf("subsetHash = %s，期望 %s", got, hashHex(appSubsetJSON))
	}
}

// TestSubsetPartition 校验 supportedPageIds 与 unsupported 恰好划分 ia.json 的全部页面。
func TestSubsetPartition(t *testing.T) {
	var ia iaDocument
	if err := json.Unmarshal(iaJSON, &ia); err != nil {
		t.Fatalf("解析 ia.json: %v", err)
	}
	var subset appSubsetDocument
	if err := json.Unmarshal(appSubsetJSON, &subset); err != nil {
		t.Fatalf("解析 app-subset.json: %v", err)
	}
	if subset.Contract != uiContract || subset.Kind != appSubsetKind || subset.Platform != appSubsetPlatform {
		t.Fatalf("app-subset.json 头字段 = %q / %q / %q", subset.Contract, subset.Kind, subset.Platform)
	}
	if subset.SubsetVersion != "v1" {
		t.Fatalf("subsetVersion = %q", subset.SubsetVersion)
	}
	if len(subset.SupportedPageIDs) != 7 || len(subset.Unsupported) != 38 {
		t.Fatalf("子集计数 = 支持 %d / 不支持 %d，期望 7 / 38", len(subset.SupportedPageIDs), len(subset.Unsupported))
	}
	if len(ia.Pages) != 45 {
		t.Fatalf("ia.json 页面数 = %d，期望 45", len(ia.Pages))
	}
	all := make(map[string]struct{}, len(ia.Pages))
	for _, page := range ia.Pages {
		all[page.ID] = struct{}{}
	}
	seen := make(map[string]struct{}, len(ia.Pages))
	for _, id := range subset.SupportedPageIDs {
		if _, ok := all[id]; !ok {
			t.Fatalf("supportedPageIds 含不存在的页面 %q", id)
		}
		seen[id] = struct{}{}
	}
	for _, entry := range subset.Unsupported {
		if _, ok := all[entry.ID]; !ok {
			t.Fatalf("unsupported 含不存在的页面 %q", entry.ID)
		}
		if _, ok := seen[entry.ID]; ok {
			t.Fatalf("页面 %q 同时被列为支持与不支持", entry.ID)
		}
		seen[entry.ID] = struct{}{}
		if len(entry.Reasons) == 0 || len(entry.ReasonText) != len(entry.Reasons) {
			t.Fatalf("%q 缺原因或 reasonText 长度不一致", entry.ID)
		}
		for index, reason := range entry.Reasons {
			if text, ok := subset.ReasonCatalog[reason]; !ok || text != entry.ReasonText[index] {
				t.Fatalf("%q 的原因 %q 与 reasonCatalog 不一致", entry.ID, reason)
			}
		}
		if entry.WebPath == "" || entry.WebPath[0] != '#' {
			t.Fatalf("%q 的 webPath 必须是 hash 路由: %q", entry.ID, entry.WebPath)
		}
	}
	if len(seen) != len(all) {
		t.Fatalf("划分不完整：覆盖 %d / %d", len(seen), len(all))
	}
	if len(subset.SupportedActivities) != 2 || subset.SupportedActivities[0].ID != "login" || subset.SupportedActivities[1].ID != "servers" {
		t.Fatalf("supportedActivities = %+v，期望 login + servers", subset.SupportedActivities)
	}
	for _, activity := range subset.SupportedActivities {
		if activity.Title == "" || activity.Note == "" {
			t.Fatalf("活动 %q 缺 title / note", activity.ID)
		}
	}
}

// TestManifestPagesMatchIA 校验 manifest.pages 来自 ia.json 的 App 子集，顺序与字段一致。
func TestManifestPagesMatchIA(t *testing.T) {
	plugin := newTestPlugin(t)
	var ia iaDocument
	if err := json.Unmarshal(iaJSON, &ia); err != nil {
		t.Fatalf("解析 ia.json: %v", err)
	}
	var subset appSubsetDocument
	if err := json.Unmarshal(appSubsetJSON, &subset); err != nil {
		t.Fatalf("解析 app-subset.json: %v", err)
	}
	supported := make(map[string]struct{}, len(subset.SupportedPageIDs))
	for _, id := range subset.SupportedPageIDs {
		supported[id] = struct{}{}
	}
	want := make([]iaPage, 0, len(supported))
	for _, page := range ia.Pages {
		if _, ok := supported[page.ID]; ok {
			want = append(want, page)
		}
	}
	if len(plugin.contract.pages) != len(want) {
		t.Fatalf("manifest 页面数 = %d，ia 支持页 = %d", len(plugin.contract.pages), len(want))
	}
	for index, page := range want {
		actual := plugin.contract.pages[index]
		if actual.ID != page.ID || actual.Order != page.Order || actual.Hub != page.Hub || actual.Tab != page.Tab ||
			actual.TitleKey != page.TitleKey || actual.TitleFallback != page.TitleFallback || actual.MinCapability != page.MinCapability {
			t.Fatalf("pages[%d] = %+v，ia.json = %+v", index, actual, page)
		}
	}
	if len(plugin.contract.activities) != len(subset.SupportedActivities) {
		t.Fatalf("活动数 = %d，契约 = %d", len(plugin.contract.activities), len(subset.SupportedActivities))
	}
	for index, wantActivity := range subset.SupportedActivities {
		if got := plugin.contract.activities[index]; got != wantActivity {
			t.Fatalf("activities[%d] = %+v，契约 = %+v", index, got, wantActivity)
		}
	}
}

// TestManifestUnsupportedMatchesContract 校验 manifest.unsupported 与 app-subset.json 逐条一致。
func TestManifestUnsupportedMatchesContract(t *testing.T) {
	plugin := newTestPlugin(t)
	var subset appSubsetDocument
	if err := json.Unmarshal(appSubsetJSON, &subset); err != nil {
		t.Fatalf("解析 app-subset.json: %v", err)
	}
	if len(plugin.contract.unsupported) != len(subset.Unsupported) {
		t.Fatalf("unsupported 数 = %d，契约 = %d", len(plugin.contract.unsupported), len(subset.Unsupported))
	}
	for index, want := range subset.Unsupported {
		got := plugin.contract.unsupported[index]
		if got.ID != want.ID || got.TitleKey != want.TitleKey || got.TitleFallback != want.TitleFallback || got.WebPath != want.WebPath {
			t.Fatalf("unsupported[%d] = %+v，契约 = %+v", index, got, want)
		}
		if len(got.Reasons) != len(want.Reasons) || len(got.ReasonText) != len(want.ReasonText) {
			t.Fatalf("unsupported[%d] 原因长度不一致", index)
		}
	}
}
