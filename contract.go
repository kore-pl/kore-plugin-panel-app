package main

import (
	"encoding/json"
	"fmt"
	"sort"

	_ "embed"
)

// 契约文件按版本 vendor 进本仓（ADR-0081 §4 Q3 / ADR-0082 §3.2：「插件仓按版本
// vendor 本目录，并在 manifest 里返回契约版本与哈希」）。唯一真源是 kore 仓
// spec/panel-ui/v1/：本仓副本只读，改契约必须先改 kore 再同步；哈希用于客户端兼容检查。
//
//go:embed contract/panel-ui/v1/ia.json
var iaJSON []byte

//go:embed contract/panel-ui/v1/app-subset.json
var appSubsetJSON []byte

//go:embed contract/panel-ui/v1/tokens.json
var tokensJSON []byte

//go:embed contract/panel-ui/v1/messages/zh-CN.json
var messagesJSON []byte

const (
	// uiContract 是本插件实现的 UI 契约版本（kore/spec/panel-ui/v1）。
	uiContract = "panel.ui.v1"
	// apiContract 是面板客户端直连的内核 HTTP API 契约版本（ADR-0081 Q3/Q5）。
	apiContract = "kore.http.v1"
	// appSubsetPlatform 是 app-subset.json 声明的客户端平台。
	appSubsetPlatform = "app"
	// appSubsetKind 是 app-subset.json 的文档类别。
	appSubsetKind = "subset"
	// messagesLocale 是 messages 方法返回的主表语言；中文表必须完整，
	// 英文表缺译时由客户端运行期回退中文（契约 README §3）。
	messagesLocale = "zh-CN"
	// minClientVersion 是 manifest 声明的最低 App 客户端版本；客户端低于它必须
	// 拒绝渲染并给出人话提示（契约 README §4）。
	minClientVersion = "0.1.0"
	// pageKindPage 表示 ia.json 的真实页面；活动由 manifest.supported_activities 单独给出。
	pageKindPage = "page"
)

// contractData 是内嵌契约解析后的只读视图。
type contractData struct {
	// pages 是 App 子集：ia.json 中 supportedPageIds 的 7 个页面，按 ia order 升序。
	pages []pageInfo
	// activities 是 app-subset.json.supportedActivities（登录 + 服务器管理）。
	activities []supportedActivity
	// unsupported 按 app-subset.json 原顺序，保持契约的稳定输出。
	unsupported []unsupportedPage
	// subsetVersion 是 app-subset.json.subsetVersion（子集扩大时独立升版）。
	subsetVersion string
	// tokens 是 tokens.json 的显式模型（全局令牌，App 子集等于全集）。
	tokens tokensDocument
	// messages 是中文主表按 App 页过滤后的条目。
	messages messagesResult
	// 哈希都是**契约文件原始字节**的 sha256（hex）：客户端拿它与 kore 契约
	// 文件比对，因此不能对重新序列化后的结构求哈希。
	tokensHash   string
	messagesHash string
	iaHash       string
	subsetHash   string
}

// loadContract 解析内嵌契约并校验版本、子集划分与关键字段；契约损坏时插件拒绝启动。
func loadContract() (contractData, error) {
	var ia iaDocument
	if err := json.Unmarshal(iaJSON, &ia); err != nil {
		return contractData{}, fmt.Errorf("解析 ia.json: %w", err)
	}
	if ia.Contract != uiContract {
		return contractData{}, fmt.Errorf("ia.json.contract=%q，期望 %q", ia.Contract, uiContract)
	}
	if len(ia.Pages) == 0 {
		return contractData{}, fmt.Errorf("ia.json.pages 为空：manifest 必须至少声明一个页面")
	}

	var subset appSubsetDocument
	if err := json.Unmarshal(appSubsetJSON, &subset); err != nil {
		return contractData{}, fmt.Errorf("解析 app-subset.json: %w", err)
	}
	if subset.Contract != uiContract {
		return contractData{}, fmt.Errorf("app-subset.json.contract=%q，期望 %q", subset.Contract, uiContract)
	}
	if subset.Kind != appSubsetKind {
		return contractData{}, fmt.Errorf("app-subset.json.kind=%q，期望 %q", subset.Kind, appSubsetKind)
	}
	if subset.Platform != appSubsetPlatform {
		return contractData{}, fmt.Errorf("app-subset.json.platform=%q，期望 %q", subset.Platform, appSubsetPlatform)
	}
	if subset.SubsetVersion == "" {
		return contractData{}, fmt.Errorf("app-subset.json.subsetVersion 不能为空")
	}
	if len(subset.SupportedPageIDs) == 0 || len(subset.SupportedActivities) == 0 {
		return contractData{}, fmt.Errorf("app-subset.json 必须声明 supportedPageIds 与 supportedActivities")
	}
	if subset.WebFallback.PathField != "webPath" || subset.WebFallback.Behavior == "" {
		return contractData{}, fmt.Errorf("app-subset.json.webFallback 不完整")
	}

	pagesByID := make(map[string]iaPage, len(ia.Pages))
	for _, page := range ia.Pages {
		if page.ID == "" {
			return contractData{}, fmt.Errorf("ia.json 存在空页面 id")
		}
		if _, duplicated := pagesByID[page.ID]; duplicated {
			return contractData{}, fmt.Errorf("ia.json 页面 id 重复: %s", page.ID)
		}
		pagesByID[page.ID] = page
	}
	supported := make(map[string]struct{}, len(subset.SupportedPageIDs))
	for _, id := range subset.SupportedPageIDs {
		if _, ok := pagesByID[id]; !ok {
			return contractData{}, fmt.Errorf("app-subset.json.supportedPageIds 含 ia.json 不存在的页面 %q", id)
		}
		if _, duplicated := supported[id]; duplicated {
			return contractData{}, fmt.Errorf("app-subset.json.supportedPageIds 重复: %s", id)
		}
		supported[id] = struct{}{}
	}
	unsupportedIDs := make(map[string]struct{}, len(subset.Unsupported))
	for _, entry := range subset.Unsupported {
		if _, ok := pagesByID[entry.ID]; !ok {
			return contractData{}, fmt.Errorf("app-subset.json.unsupported 含 ia.json 不存在的页面 %q", entry.ID)
		}
		if _, ok := supported[entry.ID]; ok {
			return contractData{}, fmt.Errorf("app-subset.json 同时把 %q 列为支持与不支持", entry.ID)
		}
		if _, duplicated := unsupportedIDs[entry.ID]; duplicated {
			return contractData{}, fmt.Errorf("app-subset.json.unsupported 重复: %s", entry.ID)
		}
		unsupportedIDs[entry.ID] = struct{}{}
		if len(entry.Reasons) == 0 || len(entry.ReasonText) != len(entry.Reasons) {
			return contractData{}, fmt.Errorf("app-subset.json %q 缺 reasons/reasonText", entry.ID)
		}
		for index, reason := range entry.Reasons {
			text, ok := subset.ReasonCatalog[reason]
			if !ok || text != entry.ReasonText[index] {
				return contractData{}, fmt.Errorf("app-subset.json %q 的原因 %q 与 reasonCatalog 不一致", entry.ID, reason)
			}
		}
		if entry.WebPath == "" || entry.WebPath[0] != '#' {
			return contractData{}, fmt.Errorf("app-subset.json %q 的 webPath 必须是 #/ 开头的 hash 路由", entry.ID)
		}
	}
	if len(ia.Pages) != len(supported)+len(unsupportedIDs) {
		return contractData{}, fmt.Errorf("app-subset.json 未恰好划分 ia.json 的 %d 个页面（支持 %d / 不支持 %d）",
			len(ia.Pages), len(supported), len(unsupportedIDs))
	}

	activities := make([]supportedActivity, 0, len(subset.SupportedActivities))
	for index, activity := range subset.SupportedActivities {
		if activity.ID == "" || activity.Title == "" || activity.Note == "" {
			return contractData{}, fmt.Errorf("app-subset.json.supportedActivities[%d] 缺 id/title/note", index)
		}
		activities = append(activities, activity)
	}
	pages := make([]pageInfo, 0, len(supported))
	for _, page := range ia.Pages {
		if _, ok := supported[page.ID]; !ok {
			continue
		}
		if page.Hub == "" || page.TitleKey == "" || page.MinCapability == "" {
			return contractData{}, fmt.Errorf("ia.json 支持页 %q 缺 hub/titleKey/minCapability", page.ID)
		}
		pages = append(pages, pageInfo{
			ID:            page.ID,
			Kind:          pageKindPage,
			Order:         page.Order,
			Hub:           page.Hub,
			Tab:           page.Tab,
			TitleKey:      page.TitleKey,
			TitleFallback: page.TitleFallback,
			MinCapability: page.MinCapability,
		})
	}
	sort.SliceStable(pages, func(left, right int) bool { return pages[left].Order < pages[right].Order })

	unsupported := make([]unsupportedPage, 0, len(subset.Unsupported))
	for _, entry := range subset.Unsupported {
		unsupported = append(unsupported, unsupportedPage{
			ID:            entry.ID,
			TitleKey:      entry.TitleKey,
			TitleFallback: entry.TitleFallback,
			Reasons:       entry.Reasons,
			ReasonText:    entry.ReasonText,
			WebPath:       entry.WebPath,
		})
	}

	var tokens tokensDocument
	if err := json.Unmarshal(tokensJSON, &tokens); err != nil {
		return contractData{}, fmt.Errorf("解析 tokens.json: %w", err)
	}
	if tokens.Contract != uiContract {
		return contractData{}, fmt.Errorf("tokens.json.contract=%q，期望 %q", tokens.Contract, uiContract)
	}

	var messages messagesDocument
	if err := json.Unmarshal(messagesJSON, &messages); err != nil {
		return contractData{}, fmt.Errorf("解析 messages/zh-CN.json: %w", err)
	}
	if messages.Contract != uiContract {
		return contractData{}, fmt.Errorf("messages/zh-CN.json.contract=%q，期望 %q", messages.Contract, uiContract)
	}
	if messages.Locale != messagesLocale {
		return contractData{}, fmt.Errorf("messages/zh-CN.json.locale=%q，期望 %q", messages.Locale, messagesLocale)
	}
	entries := appMessages(messages.Entries, pages, ia.Hubs)
	if len(entries) == 0 {
		return contractData{}, fmt.Errorf("messages App 子集为空：契约缺少通用文案")
	}

	return contractData{
		pages:         pages,
		activities:    activities,
		unsupported:   unsupported,
		subsetVersion: subset.SubsetVersion,
		tokens:        tokens,
		messages:      messagesResult{Locale: messagesLocale, Entries: entries},
		tokensHash:    hashHex(tokensJSON),
		messagesHash:  hashHex(messagesJSON),
		iaHash:        hashHex(iaJSON),
		subsetHash:    hashHex(appSubsetJSON),
	}, nil
}
