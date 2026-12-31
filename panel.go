package main

import (
	"encoding/json"
	"errors"
	"io/fs"
	"os"
	"path/filepath"
	"time"

	"github.com/pengtang1024/kore/pkg/pluginapi"
)

// manifestResult 是 panel-app.manifest 的对外结果：契约版本、App 页子集、
// 支持的活动、不支持页声明与资产哈希。App 连接服务器时先调它做兼容检查
// （ADR-0082 §4.3）。
type manifestResult struct {
	UIContract          string              `json:"ui_contract"`
	APIContract         string              `json:"api_contract"`
	MinClientVersion    string              `json:"min_client_version"`
	Pages               []pageInfo          `json:"pages"`
	SupportedActivities []supportedActivity `json:"supported_activities"`
	Unsupported         []unsupportedPage   `json:"unsupported"`
	TokensHash          string              `json:"tokens_hash"`
	MessagesHash        string              `json:"messages_hash"`
	SubsetHash          string              `json:"subset_hash"`
}

// healthResult 是 panel-app.health 的对外结果：版本、契约、资产哈希与就绪状态。
// 边界：只报告状态，不返回 token、路径或任何密钥。
type healthResult struct {
	Status          string `json:"status"`
	PluginID        string `json:"plugin_id"`
	Version         string `json:"version"`
	Protocol        string `json:"protocol"`
	UIContract      string `json:"ui_contract"`
	APIContract     string `json:"api_contract"`
	SubsetVersion   string `json:"subset_version"`
	TokensHash      string `json:"tokens_hash"`
	MessagesHash    string `json:"messages_hash"`
	IAHash          string `json:"ia_hash"`
	SubsetHash      string `json:"subset_hash"`
	Pages           int    `json:"pages"`
	Unsupported     int    `json:"unsupported"`
	ClientArtifacts int    `json:"client_artifacts"`
	UptimeS         int64  `json:"uptime_s"`
	DataDirReady    bool   `json:"data_dir_ready"`
}

// clientArtifact 是一个平台上的 App 产物元数据；只给元数据，不下载。
type clientArtifact struct {
	Platform    string `json:"platform"`
	DownloadURL string `json:"download_url"`
	SHA256      string `json:"sha256"`
	SizeBytes   int64  `json:"size_bytes"`
}

// clientInfoResult 是 panel-app.client.info 的对外结果。
type clientInfoResult struct {
	PluginID         string           `json:"plugin_id"`
	LatestVersion    string           `json:"latest_version"`
	Channel          string           `json:"channel"`
	RequiresKore     string           `json:"requires_kore"`
	MinPluginVersion string           `json:"min_plugin_version"`
	Artifacts        []clientArtifact `json:"artifacts"`
	Note             string           `json:"note"`
}

const (
	// appClientVersion 是 App 客户端的最新版本；与插件同一版本线（ADR-0082 Q1）。
	appClientVersion = "0.1.0"
	// appClientChannel 是发布通道；v1 只有 stable。
	appClientChannel = "stable"
	// minAppPluginVersion 是 App 要求的最低插件版本，与 minClientVersion 对称。
	minAppPluginVersion = "0.1.0"
)

// appClientArtifacts 是各平台 App 产物的静态表（仓库内唯一真源）。
// v1 客户端源码在本仓 app/，首版不登记独立下载产物；空数组是明确声明，不是错误。
var appClientArtifacts = []clientArtifact{}

// clientInfoNote 解释空产物表；不承诺未发布的产物。
const clientInfoNote = "App 客户端源码在本仓 app/ 目录（Flutter），与插件同一版本线；v1 首版不登记独立下载产物：artifacts 为空数组是明确的“暂无产物”，不是错误。发布后在此登记各平台 {platform,download_url,sha256,size_bytes}。"

// manifest 返回 UI 契约版本、App 页子集、支持活动、不支持页与资产哈希（ADR-0082 §3.1）。
func (p *panelPlugin) manifest(_ json.RawMessage) (any, *pluginapi.Error) {
	return manifestResult{
		UIContract:          uiContract,
		APIContract:         apiContract,
		MinClientVersion:    minClientVersion,
		Pages:               p.contract.pages,
		SupportedActivities: p.contract.activities,
		Unsupported:         p.contract.unsupported,
		TokensHash:          p.contract.tokensHash,
		MessagesHash:        p.contract.messagesHash,
		SubsetHash:          p.contract.subsetHash,
	}, nil
}

// tokens 返回 tokens.json 的设计令牌（显式模型，键名保留 CSS 变量原名）。
// 令牌是全局设计常量，没有页面级作用域，因此 App 子集等于全集。
func (p *panelPlugin) tokens(_ json.RawMessage) (any, *pluginapi.Error) {
	return p.contract.tokens, nil
}

// messages 返回中文主表的 App 页子集条目（按 key 排序，客户端可稳定比对）。
func (p *panelPlugin) messages(_ json.RawMessage) (any, *pluginapi.Error) {
	return p.contract.messages, nil
}

// clientInfo 返回 App 最新版本与各平台产物元数据；只给元数据，不下载。
func (p *panelPlugin) clientInfo(_ json.RawMessage) (any, *pluginapi.Error) {
	return clientInfoResult{
		PluginID:         pluginID,
		LatestVersion:    appClientVersion,
		Channel:          appClientChannel,
		RequiresKore:     p.cfg.requiresKore,
		MinPluginVersion: minAppPluginVersion,
		Artifacts:        appClientArtifacts,
		Note:             clientInfoNote,
	}, nil
}

// health 返回版本、契约版本、资产哈希与就绪状态；不返回密钥。
func (p *panelPlugin) health(_ json.RawMessage) (any, *pluginapi.Error) {
	return healthResult{
		Status:          "ready",
		PluginID:        p.cfg.id,
		Version:         p.cfg.version,
		Protocol:        pluginapi.Protocol,
		UIContract:      uiContract,
		APIContract:     apiContract,
		SubsetVersion:   p.contract.subsetVersion,
		TokensHash:      p.contract.tokensHash,
		MessagesHash:    p.contract.messagesHash,
		IAHash:          p.contract.iaHash,
		SubsetHash:      p.contract.subsetHash,
		Pages:           len(p.contract.pages),
		Unsupported:     len(p.contract.unsupported),
		ClientArtifacts: len(appClientArtifacts),
		UptimeS:         int64(time.Since(p.cfg.startedAt).Seconds()),
		DataDirReady:    p.dataDirReady(),
	}, nil
}

// dataDirReady 只读判定数据目录是否可用：已配置且是目录。
func (p *panelPlugin) dataDirReady() bool {
	if p.cfg.dataDir == "" {
		return false
	}
	info, err := os.Stat(p.cfg.dataDir)
	return err == nil && info.IsDir()
}

// 面板偏好：主题、密度、默认页。只落在 KORE_PLUGIN_DATA 下，绝不读写宿主文件。
// 服务器清单与会话凭据只保存在 App 设备本地（平台安全存储），本插件不接收、
// 不保存口令 / 会话 cookie / CSRF token / 私钥（ADR-0082 §3.1 / §4.1）。
const (
	configFileName = "config.json"

	themeDark  = "dark"
	themeLight = "light"

	densityComfortable = "comfortable"
	densityCompact     = "compact"

	defaultPageID = "dashboard"
)

// panelConfig 是 config.get 的结果与 config.set 的参数（字段全显式）。
// set 语义：空串 / 省略 = 保持当前值，便于客户端只提交改动项。
type panelConfig struct {
	Theme       string `json:"theme"`
	Density     string `json:"density"`
	DefaultPage string `json:"default_page"`
}

// defaultPanelConfig 返回首次运行时的偏好：与主壳深色基线一致。
func defaultPanelConfig() panelConfig {
	return panelConfig{
		Theme:       themeDark,
		Density:     densityComfortable,
		DefaultPage: defaultPageID,
	}
}

// configGet 读取面板偏好；文件不存在时返回默认值。
func (p *panelPlugin) configGet(_ json.RawMessage) (any, *pluginapi.Error) {
	return p.readPanelConfig()
}

// configSet 合并并写入面板偏好，返回写入后的完整配置。
func (p *panelPlugin) configSet(raw json.RawMessage) (any, *pluginapi.Error) {
	var params panelConfig
	if failure := decodeParams(raw, &params); failure != nil {
		return nil, failure
	}
	next, failure := p.readPanelConfig()
	if failure != nil {
		return nil, failure
	}
	if params.Theme != "" {
		next.Theme = params.Theme
	}
	if params.Density != "" {
		next.Density = params.Density
	}
	if params.DefaultPage != "" {
		next.DefaultPage = params.DefaultPage
	}
	if failure := p.validatePanelConfig(next); failure != nil {
		return nil, failure
	}
	if failure := p.writePanelConfig(next); failure != nil {
		return nil, failure
	}
	return next, nil
}

// configPath 返回偏好文件路径；未配置数据目录时 fail-closed，不落任何宿主路径。
func (p *panelPlugin) configPath() (string, *pluginapi.Error) {
	if p.cfg.dataDir == "" {
		return "", &pluginapi.Error{
			Code:    pluginapi.E_UNSUPPORTED,
			Message: "未配置插件数据目录，面板偏好无法保存；请在 kore 插件环境内运行",
		}
	}
	return filepath.Join(p.cfg.dataDir, configFileName), nil
}

// readPanelConfig 读取偏好文件；不存在返回默认值，损坏则报错而不是静默重置。
func (p *panelPlugin) readPanelConfig() (panelConfig, *pluginapi.Error) {
	path, failure := p.configPath()
	if failure != nil {
		return panelConfig{}, failure
	}
	cfg := defaultPanelConfig()
	data, err := os.ReadFile(path)
	if errors.Is(err, fs.ErrNotExist) {
		return cfg, nil
	}
	if err != nil {
		return panelConfig{}, &pluginapi.Error{Code: pluginapi.E_INTERNAL, Message: "读取面板偏好失败：请检查插件数据目录权限"}
	}
	if err := json.Unmarshal(data, &cfg); err != nil {
		return panelConfig{}, &pluginapi.Error{Code: pluginapi.E_INTERNAL, Message: "面板偏好文件已损坏：请删除后重试"}
	}
	if failure := p.validatePanelConfig(cfg); failure != nil {
		return panelConfig{}, &pluginapi.Error{Code: pluginapi.E_INTERNAL, Message: "面板偏好文件含非法值：请删除后重试"}
	}
	return cfg, nil
}

// validatePanelConfig 校验取值闭集；default_page 必须是 App 子集里的真实页面。
func (p *panelPlugin) validatePanelConfig(cfg panelConfig) *pluginapi.Error {
	switch cfg.Theme {
	case themeDark, themeLight:
	default:
		return invalid("theme 只支持 dark / light，请改用其中之一")
	}
	switch cfg.Density {
	case densityComfortable, densityCompact:
	default:
		return invalid("density 只支持 comfortable / compact，请改用其中之一")
	}
	knownPage := false
	for _, page := range p.contract.pages {
		if page.ID == cfg.DefaultPage {
			knownPage = true
			break
		}
	}
	if !knownPage {
		return invalid("default_page 必须是 App 支持的页面 id（见 panel-app.manifest 的 pages），请从中选择一个")
	}
	return nil
}

// writePanelConfig 原子写入偏好文件：同目录临时文件 → fsync → rename → 目录 fsync。
// 权限固定 0600、目录 0700，只作用于插件自己的数据目录。
func (p *panelPlugin) writePanelConfig(cfg panelConfig) *pluginapi.Error {
	path, failure := p.configPath()
	if failure != nil {
		return failure
	}
	dir := filepath.Dir(path)
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return &pluginapi.Error{Code: pluginapi.E_INTERNAL, Message: "创建插件数据目录失败"}
	}
	data, err := json.MarshalIndent(cfg, "", "  ")
	if err != nil {
		return &pluginapi.Error{Code: pluginapi.E_INTERNAL, Message: "序列化面板偏好失败"}
	}
	data = append(data, '\n')
	tmp, err := os.CreateTemp(dir, ".config-*.tmp")
	if err != nil {
		return &pluginapi.Error{Code: pluginapi.E_INTERNAL, Message: "写入面板偏好失败：无法创建临时文件"}
	}
	tmpName := tmp.Name()
	// 成功路径 rename 后临时文件已不存在；失败路径由 Remove 兜底，不留残片。
	defer func() { _ = os.Remove(tmpName) }()
	if err := tmp.Chmod(0o600); err != nil {
		_ = tmp.Close()
		return &pluginapi.Error{Code: pluginapi.E_INTERNAL, Message: "写入面板偏好失败：无法设置文件权限"}
	}
	if _, err := tmp.Write(data); err != nil {
		_ = tmp.Close()
		return &pluginapi.Error{Code: pluginapi.E_INTERNAL, Message: "写入面板偏好失败"}
	}
	if err := tmp.Sync(); err != nil {
		_ = tmp.Close()
		return &pluginapi.Error{Code: pluginapi.E_INTERNAL, Message: "写入面板偏好失败：落盘未确认"}
	}
	if err := tmp.Close(); err != nil {
		return &pluginapi.Error{Code: pluginapi.E_INTERNAL, Message: "写入面板偏好失败：关闭临时文件失败"}
	}
	if err := os.Rename(tmpName, path); err != nil {
		return &pluginapi.Error{Code: pluginapi.E_INTERNAL, Message: "写入面板偏好失败：替换目标文件失败"}
	}
	if handle, err := os.Open(dir); err == nil {
		_ = handle.Sync()
		_ = handle.Close()
	}
	return nil
}
