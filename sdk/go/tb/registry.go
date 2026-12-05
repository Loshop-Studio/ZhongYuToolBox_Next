package tb

// PageDef 是静态注册的页面。
type PageDef struct {
	ID      string           `json:"id"`
	Title   string           `json:"title"`
	Icon    string           `json:"icon,omitempty"`
	Handler func(*Ctx) *Node `json:"-"`
}

// ActionDef 是静态注册的入口，指向一个页面。
type ActionDef struct {
	ID             string `json:"id"`
	PosID          string `json:"posId"`
	Label          string `json:"label"`
	Icon           string `json:"icon,omitempty"`
	PageID         string `json:"pageId"`
	Order          int    `json:"order,omitempty"`
	ReplacesNative bool   `json:"replacesNative,omitempty"`
}

// Registry 由 Static 回调填充。
type ProviderDef struct {
	ID   string `json:"id"`
	Name string `json:"name"`
}

type InjectionDef struct {
	ID     string `json:"id"`
	Anchor string `json:"anchor"`
	Route  string `json:"route,omitempty"`
	PageID string `json:"pageId"`
}

type Registry struct {
	pages       []PageDef
	actions     []ActionDef
	providers   []ProviderDef
	injections  []InjectionDef
	permissions []string
}

// Inject 把插件页面插入宿主界面的某个锚点（top/bottom/left/right/center）。
// route 为空表示所有宿主页面；页面打开时会单独占用同一个进程。
func (r *Registry) Inject(id, anchor, route, pageID string) {
	r.injections = append(r.injections, InjectionDef{
		ID: id, Anchor: anchor, Route: route, PageID: pageID,
	})
}

func (r *Registry) Provider(id, name string) {
	r.providers = append(r.providers, ProviderDef{ID: id, Name: name})
}

func (r *Registry) Page(id, title, icon string, handler func(*Ctx) *Node) {
	r.pages = append(r.pages, PageDef{ID: id, Title: title, Icon: icon, Handler: handler})
}

func (r *Registry) Action(id, posID, label, icon, pageID string) {
	r.actions = append(r.actions, ActionDef{
		ID: id, PosID: posID, Label: label, Icon: icon, PageID: pageID,
	})
}

// Permissions 已废弃：插件是高度可信的原生程序，宿主不再做权限管理。
func (r *Registry) Permissions(values ...string) {}

func (r *Registry) pageHandler(id string) func(*Ctx) *Node {
	for _, page := range r.pages {
		if page.ID == id {
			return page.Handler
		}
	}
	return nil
}

func (r *Registry) firstPage() string {
	if len(r.pages) == 0 {
		return ""
	}
	return r.pages[0].ID
}

type declaration struct {
	API        int            `json:"api"`
	Pages      []PageDef      `json:"pages"`
	Actions    []ActionDef    `json:"actions"`
	Providers  []ProviderDef  `json:"providers,omitempty"`
	Injections []InjectionDef `json:"injections,omitempty"`
}

func (r *Registry) declaration() declaration {
	pages := r.pages
	if pages == nil {
		pages = []PageDef{}
	}
	actions := r.actions
	if actions == nil {
		actions = []ActionDef{}
	}
	providers := r.providers
	if providers == nil {
		providers = []ProviderDef{}
	}
	injections := r.injections
	if injections == nil {
		injections = []InjectionDef{}
	}
	return declaration{API: 2, Pages: pages, Actions: actions, Providers: providers, Injections: injections}
}

// Query 是 dynamic 注册的查询上下文。
type Query struct {
	RequestID string         `json:"requestId"`
	Position  string         `json:"position"`
	Page      string         `json:"page,omitempty"`
	Context   map[string]any `json:"context,omitempty"`
	Account   map[string]any `json:"account,omitempty"`
}

// Entry 是 dynamic 返回的一条注册。
type Entry struct {
	ID      string         `json:"id"`
	Kind    string         `json:"kind"` // action / menu / slot / settings
	Label   string         `json:"label"`
	Icon    string         `json:"icon,omitempty"`
	PageID  string         `json:"pageId,omitempty"`
	Order   int            `json:"order,omitempty"`
	Payload map[string]any `json:"payload,omitempty"`
}
