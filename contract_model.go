package main

// iaDocument 是 ia.json 中本插件需要的字段（其余字段归契约校验脚本）。
type iaDocument struct {
	Contract string   `json:"contract"`
	Hubs     []iaHub  `json:"hubs"`
	Pages    []iaPage `json:"pages"`
}

// iaHub 是一级导航条目；tabs 用于取所属页面的 tab 标题键。
type iaHub struct {
	ID            string  `json:"id"`
	Order         int     `json:"order"`
	TitleKey      string  `json:"titleKey"`
	TitleFallback string  `json:"titleFallback"`
	Tabs          []iaTab `json:"tabs"`
}

// iaTab 是一级导航下的子页签。
type iaTab struct {
	ID            string `json:"id"`
	TitleKey      string `json:"titleKey"`
	TitleFallback string `json:"titleFallback"`
}

// iaPage 是 ia.json 的一个页面条目；只取 manifest 对外暴露的字段。
type iaPage struct {
	ID            string `json:"id"`
	Order         int    `json:"order"`
	Hub           string `json:"hub"`
	Tab           string `json:"tab"`
	TitleKey      string `json:"titleKey"`
	TitleFallback string `json:"titleFallback"`
	MinCapability string `json:"minCapability"`
}

// supportedActivity 是 App 子集里除 45 页之外的活动（登录 / 服务器管理）。
type supportedActivity struct {
	ID    string `json:"id"`
	Title string `json:"title"`
	Note  string `json:"note"`
}

// webFallback 是「不支持项在 Web 面板中打开」的规则说明。
type webFallback struct {
	Behavior  string `json:"behavior"`
	PathField string `json:"pathField"`
}

// unsupportedEntry 是一条不支持的页面声明：原因 id + 人话原因 + Web 回退 hash。
type unsupportedEntry struct {
	ID            string   `json:"id"`
	TitleKey      string   `json:"titleKey"`
	TitleFallback string   `json:"titleFallback"`
	Reasons       []string `json:"reasons"`
	ReasonText    []string `json:"reasonText"`
	WebPath       string   `json:"webPath"`
}

// appSubsetDocument 是 app-subset.json 的显式模型。
type appSubsetDocument struct {
	Contract            string              `json:"contract"`
	Kind                string              `json:"kind"`
	Platform            string              `json:"platform"`
	SubsetVersion       string              `json:"subsetVersion"`
	Authority           string              `json:"authority"`
	SupportedPageIDs    []string            `json:"supportedPageIds"`
	SupportedActivities []supportedActivity `json:"supportedActivities"`
	ReasonCatalog       map[string]string   `json:"reasonCatalog"`
	Unsupported         []unsupportedEntry  `json:"unsupported"`
	WebFallback         webFallback         `json:"webFallback"`
}

// pageInfo 是 manifest.pages[] 的对外条目（snake_case 是本插件 schema 的约定）。
// 本插件的 pages 只含 ia.json 的真实页面（7 页），活动由 supported_activities 单独给出。
type pageInfo struct {
	ID            string `json:"id"`
	Kind          string `json:"kind"`
	Order         int    `json:"order"`
	Hub           string `json:"hub"`
	Tab           string `json:"tab"`
	TitleKey      string `json:"title_key"`
	TitleFallback string `json:"title_fallback"`
	MinCapability string `json:"min_capability"`
}

// unsupportedPage 是 manifest.unsupported[] 的对外条目；web_path 是 Web 面板的
// hash 路由（如 #/sites/sites?section=sites），GUI 用它提供「在 Web 面板中打开」。
type unsupportedPage struct {
	ID            string   `json:"id"`
	TitleKey      string   `json:"title_key"`
	TitleFallback string   `json:"title_fallback"`
	Reasons       []string `json:"reasons"`
	ReasonText    []string `json:"reason_text"`
	WebPath       string   `json:"web_path"`
}

// tokenSource 是 tokens.json 的抽取来源说明。
type tokenSource struct {
	File string `json:"file"`
	Line int    `json:"line"`
	Note string `json:"note"`
}

// metricEntry 是行高类令牌：value 为实测值，token 为对应的 CSS 自定义属性名（无则为 null）。
type metricEntry struct {
	Value  string  `json:"value"`
	Token  *string `json:"token"`
	Source string  `json:"source"`
}

// motionEntry 是动效令牌：在 metricEntry 基础上多一个缓动函数。
type motionEntry struct {
	Value  string  `json:"value"`
	Easing string  `json:"easing"`
	Token  *string `json:"token"`
	Source string  `json:"source"`
}

// tokensDocument 是 panel.ui.v1 设计令牌文档的显式模型：键名保留 CSS 变量原名，
// 不做语义重命名（契约 README §3）。显式建模的理由：方法结果必须定形（G-24），
// 而 round-trip 测试保证该模型对当前契约无损——新增字段时测试先失败，不静默丢数据。
type tokensDocument struct {
	Contract   string                       `json:"contract"`
	Kind       string                       `json:"kind"`
	Sources    []tokenSource                `json:"sources"`
	Color      map[string]map[string]string `json:"color"`
	Space      map[string]string            `json:"space"`
	FontSize   map[string]string            `json:"fontSize"`
	LineHeight map[string]metricEntry       `json:"lineHeight"`
	Radius     map[string]string            `json:"radius"`
	Shadow     map[string]map[string]string `json:"shadow"`
	Metrics    map[string]string            `json:"metrics"`
	Layer      map[string]int               `json:"layer"`
	Motion     map[string]motionEntry       `json:"motion"`
	Notes      []string                     `json:"notes"`
}

// messagesDocument 是 messages/zh-CN.json 的文件形状：entries 是扁平键值表。
type messagesDocument struct {
	Contract string            `json:"contract"`
	Locale   string            `json:"locale"`
	Entries  map[string]string `json:"entries"`
}

// messageEntry 是 messages 方法返回的一条文案。
type messageEntry struct {
	Key  string `json:"key"`
	Text string `json:"text"`
}

// messagesResult 是 messages 方法的对外结果：locale + 按 key 排序的 App 子集条目。
type messagesResult struct {
	Locale  string         `json:"locale"`
	Entries []messageEntry `json:"entries"`
}
