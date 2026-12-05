package tb

import (
	"encoding/json"
	"errors"
	"fmt"
	"time"
)

// Version 是 TbPlugin SDK 协议版本。
const Version = "0.1.0"

// Event 是当前正在处理的事件。
type Event struct {
	Node string
	Name string
	Args []any
}

func (e Event) String(index int) string {
	if index < 0 || index >= len(e.Args) {
		return ""
	}
	if value, ok := e.Args[index].(string); ok {
		return value
	}
	return fmt.Sprint(e.Args[index])
}

func (e Event) Int(index int) int {
	if index < 0 || index >= len(e.Args) {
		return 0
	}
	if value, ok := e.Args[index].(float64); ok {
		return int(value)
	}
	if value, ok := e.Args[index].(int); ok {
		return value
	}
	return 0
}

func (e Event) Float(index int) float64 {
	if index < 0 || index >= len(e.Args) {
		return 0
	}
	if value, ok := e.Args[index].(float64); ok {
		return value
	}
	return 0
}

func (e Event) Bool(index int) bool {
	if index < 0 || index >= len(e.Args) {
		return false
	}
	value, _ := e.Args[index].(bool)
	return value
}

// Ctx 是插件回调拿到的上下文。
type Ctx struct {
	s     *session
	Event Event
}

// State 是一个会话级状态槽。
type State struct {
	ctx *Ctx
	key string
}

func (c *Ctx) State(key string) *State { return &State{ctx: c, key: key} }

func (s *State) Set(value any) {
	s.ctx.s.stateMu.Lock()
	s.ctx.s.state[s.key] = value
	s.ctx.s.stateMu.Unlock()
}

func (s *State) Get() any {
	s.ctx.s.stateMu.Lock()
	defer s.ctx.s.stateMu.Unlock()
	return s.ctx.s.state[s.key]
}

func (s *State) Int() int {
	switch value := s.Get().(type) {
	case int:
		return value
	case int64:
		return int(value)
	case float64:
		return int(value)
	}
	return 0
}

func (s *State) String() string {
	if value, ok := s.Get().(string); ok {
		return value
	}
	return ""
}

func (s *State) Bool() bool {
	value, _ := s.Get().(bool)
	return value
}

// DataDir 是插件私有目录（宿主传入）。
func (c *Ctx) DataDir() string { return c.s.dataDir }

// Refresh 让宿主用当前节点树替换该节点（用于非属性数据变化）。
func (c *Ctx) Refresh(node *Node) {
	if node == nil || node.s == nil {
		return
	}
	node.s.pushOp(Op{Op: "replace", ID: node.id, Node: node.snapshot()})
}

// ---------------------------------------------------------------- HTTP

type HTTPRequest struct {
	Method         string            `json:"method,omitempty"`
	Path           string            `json:"path"`
	Headers        map[string]string `json:"headers,omitempty"`
	Body           any               `json:"body,omitempty"`
	TimeoutSeconds int               `json:"timeoutSeconds,omitempty"`
}

type HTTPResponse struct {
	Status  int               `json:"status"`
	Headers map[string]string `json:"headers"`
	Body    string            `json:"body"`
	JSON    any               `json:"json"`
}

func (c *Ctx) HTTP(request HTTPRequest) (*HTTPResponse, error) {
	if request.Method == "" {
		request.Method = "GET"
	}
	raw, err := c.s.call("http", request, 90*time.Second)
	if err != nil {
		return nil, err
	}
	var response HTTPResponse
	if err := json.Unmarshal(raw, &response); err != nil {
		return nil, err
	}
	return &response, nil
}

// ---------------------------------------------------------------- Toast/Nav

func (c *Ctx) Toast(message string) error {
	_, err := c.s.call("toast", map[string]any{"message": message}, 5*time.Second)
	return err
}

type Nav struct{ ctx *Ctx }

func (c *Ctx) Nav() *Nav { return &Nav{ctx: c} }

func (n *Nav) Push(route string, extra map[string]any) error {
	if extra == nil {
		extra = map[string]any{}
	}
	_, err := n.ctx.s.call("nav.push", map[string]any{
		"route": route,
		"extra": extra,
	}, 10*time.Second)
	return err
}

func (n *Nav) OpenPage(pageID string, context map[string]any) error {
	if context == nil {
		context = map[string]any{}
	}
	_, err := n.ctx.s.call("plugin.openPage", map[string]any{
		"pageId":  pageID,
		"context": context,
	}, 10*time.Second)
	return err
}

// Pop 关闭当前插件页面（等同系统返回）。
func (n *Nav) Pop() error {
	_, err := n.ctx.s.call("nav.pop", map[string]any{}, 10*time.Second)
	return err
}

// ---------------------------------------------------------------- Commands

type Command struct {
	Node *Node
	Name string
	Args map[string]any
}

func (c *Ctx) Command(node *Node, name string, args map[string]any) error {
	if node == nil {
		return errors.New("command 需要节点")
	}
	if args == nil {
		args = map[string]any{}
	}
	_, err := c.s.call("ui.command", map[string]any{
		"node": node.ID(),
		"name": name,
		"args": args,
	}, 10*time.Second)
	return err
}

// ---------------------------------------------------------------- Files

type PickOptions struct {
	Types    []string `json:"types,omitempty"`
	Multiple bool     `json:"multiple,omitempty"`
}

type FileRef struct {
	ID   string `json:"id"`
	Name string `json:"name"`
	MIME string `json:"mime"`
	Size int64  `json:"size"`
}

type Files struct{ ctx *Ctx }

func (c *Ctx) Files() *Files { return &Files{ctx: c} }

func (f *Files) Pick(options PickOptions) (*FileRef, error) {
	raw, err := f.ctx.s.call("files.pick", options, 120*time.Second)
	if err != nil {
		return nil, err
	}
	var ref FileRef
	if err := json.Unmarshal(raw, &ref); err != nil {
		return nil, err
	}
	return &ref, nil
}

// Read 读取文件的 [offset, offset+length) 区间。
func (f *Files) Read(ref *FileRef, offset, length int64) ([]byte, error) {
	raw, err := f.ctx.s.call("files.read", map[string]any{
		"id":     ref.ID,
		"offset": offset,
		"length": length,
	}, 120*time.Second)
	if err != nil {
		return nil, err
	}
	var payload struct {
		Base64 string `json:"base64"`
	}
	if err := json.Unmarshal(raw, &payload); err != nil {
		return nil, err
	}
	return decodeBase64(payload.Base64)
}

func (f *Files) ReadAll(ref *FileRef, maxBytes int64) ([]byte, error) {
	if ref.Size > maxBytes {
		return nil, fmt.Errorf("文件过大：%d > %d", ref.Size, maxBytes)
	}
	return f.Read(ref, 0, ref.Size)
}

// Path 让宿主把文件落地到插件可读目录（大文件/媒体用）。
func (f *Files) Path(ref *FileRef) (string, error) {
	raw, err := f.ctx.s.call("files.path", map[string]any{"id": ref.ID}, 120*time.Second)
	if err != nil {
		return "", err
	}
	var payload struct {
		Path string `json:"path"`
	}
	if err := json.Unmarshal(raw, &payload); err != nil {
		return "", err
	}
	return payload.Path, nil
}

func (f *Files) Save(name string, data []byte) error {
	_, err := f.ctx.s.call("files.save", map[string]any{
		"name":   name,
		"base64": encodeBase64(data),
	}, 120*time.Second)
	return err
}

// ---------------------------------------------------------------- Events

// Events 订阅宿主事件（账号/主题/网络/页面生命周期）。
type Events struct{ ctx *Ctx }

func (c *Ctx) Events() *Events { return &Events{ctx: c} }

// Subscribe 注册一个宿主事件回调；返回取消函数。
func (e *Events) Subscribe(name string, handler func(*Ctx, map[string]any)) func() {
	key := e.ctx.s.nextSubscription()
	e.ctx.s.eventMu.Lock()
	e.ctx.s.eventHandlers[key] = eventSubscription{name: name, handler: handler}
	e.ctx.s.eventMu.Unlock()
	return func() {
		e.ctx.s.eventMu.Lock()
		delete(e.ctx.s.eventHandlers, key)
		e.ctx.s.eventMu.Unlock()
	}
}
