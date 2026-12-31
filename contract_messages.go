package main

import (
	"crypto/sha256"
	"encoding/hex"
	"sort"
)

// pageMessagePrefixes 是页面专属文案前缀：App 只带支持页面的前缀。
// dashboard / monitor / logs / health 没有专属前缀，只用 common.* 与 nav.*。
var pageMessagePrefixes = map[string][]string{
	"store":    {"store."},
	"plugins":  {"store."},
	"settings": {"settings."},
}

// appMessages 过滤出 App 需要的文案：
//   - 全部 common.*（所有页面的加载 / 空 / 错误 / 确认态）；
//   - 支持页及其 hub/tab 的 nav.* 标题键；
//   - 支持页的专属前缀（pageMessagePrefixes）。
//
// 不在契约里的标题键直接跳过（ia.json 同时给了 titleFallback，客户端不会显示裸键）。
func appMessages(entries map[string]string, pages []pageInfo, hubs []iaHub) []messageEntry {
	needed := make(map[string]struct{})
	for key := range entries {
		if len(key) >= len("common.") && key[:len("common.")] == "common." {
			needed[key] = struct{}{}
		}
	}
	hubsByID := make(map[string]iaHub, len(hubs))
	for _, hub := range hubs {
		hubsByID[hub.ID] = hub
	}
	for _, page := range pages {
		if page.TitleKey != "" {
			needed[page.TitleKey] = struct{}{}
		}
		if hub, ok := hubsByID[page.Hub]; ok {
			if hub.TitleKey != "" {
				needed[hub.TitleKey] = struct{}{}
			}
			for _, tab := range hub.Tabs {
				if tab.ID == page.Tab && tab.TitleKey != "" {
					needed[tab.TitleKey] = struct{}{}
				}
			}
		}
		for _, prefix := range pageMessagePrefixes[page.ID] {
			for key := range entries {
				if len(key) >= len(prefix) && key[:len(prefix)] == prefix {
					needed[key] = struct{}{}
				}
			}
		}
	}
	result := make([]messageEntry, 0, len(needed))
	for key := range needed {
		text, ok := entries[key]
		if !ok {
			continue
		}
		result = append(result, messageEntry{Key: key, Text: text})
	}
	sort.Slice(result, func(left, right int) bool { return result[left].Key < result[right].Key })
	return result
}

// hashHex 返回字节串 sha256 的小写 hex。
func hashHex(data []byte) string {
	sum := sha256.Sum256(data)
	return hex.EncodeToString(sum[:])
}
