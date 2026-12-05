package ui

import tb "zytb/tb"

// BoardView 渲染/回放一个 zip 画板包。
func BoardView(source string, props ...P) *tb.Node {
	return tb.New("BoardView", merge(P{"url": source}, props...))
}

// BoardEditor 是宿主提供的画板编辑器。
func BoardEditor(sessionID string, props ...P) *tb.Node {
	return tb.New("BoardEditor", merge(P{"sessionId": sessionID}, props...))
}

// BoardTool 是插件自定义的画板工具。
type BoardTool struct {
	ID      string
	Name    string
	Icon    string
	OnDown  func(*tb.Ctx, float64, float64)
	OnMove  func(*tb.Ctx, float64, float64)
	OnUp    func(*tb.Ctx, float64, float64)
	Preview func(*tb.Ctx) []DrawOp
	Commit  func(*tb.Ctx) map[string]any
}

// AddTool 把一个自定义工具挂到 BoardEditor 节点上（宿主负责渲染工具栏）。
func AddTool(editor *tb.Node, tool BoardTool) *tb.Node {
	editor.Set("tool:"+tool.ID, map[string]any{
		"id":   tool.ID,
		"name": tool.Name,
		"icon": tool.Icon,
	})
	return editor
}

type DrawOp struct {
	Kind  string    `json:"kind"` // line / polyline / rect / ellipse / text / image
	Color string    `json:"color,omitempty"`
	Width float64   `json:"width,omitempty"`
	Start []float64 `json:"start,omitempty"`
	End   []float64 `json:"end,omitempty"`
	Text  string    `json:"text,omitempty"`
}

// VideoPlayer 播放网络/本地视频（宿主 media_kit）。
func VideoPlayer(url string, props ...P) *tb.Node {
	return tb.New("VideoPlayer", merge(P{"url": url}, props...))
}

// HtmlView 用宿主 ContentHtmlView 渲染 HTML。
func HtmlView(html string, props ...P) *tb.Node {
	return tb.New("HtmlView", merge(P{"html": html}, props...))
}

// PdfView / PptxView / WebView / NoteView 复用宿主已有组件。
func PdfView(url string, props ...P) *tb.Node {
	return tb.New("PdfView", merge(P{"url": url}, props...))
}

func PptxView(url string, props ...P) *tb.Node {
	return tb.New("PptxView", merge(P{"url": url}, props...))
}

func WebView(url string, props ...P) *tb.Node {
	return tb.New("WebView", merge(P{"url": url}, props...))
}

func NoteView(url string, props ...P) *tb.Node {
	return tb.New("NoteView", merge(P{"url": url}, props...))
}
