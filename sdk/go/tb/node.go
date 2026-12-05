package tb

import (
	"sync"
)

// Props 是节点属性表，值必须是 JSON 可序列化类型。
type Props map[string]any

// Node 是插件侧的组件树节点。
//
// 节点在 Attach 之前只是普通结构；Attach 后拥有稳定 id，
// 之后任何 Set/Add/Remove 都会产生 patch 并由宿主自动应用。
type Node struct {
	mu       sync.Mutex
	id       string
	typ      string
	props    Props
	children []*Node
	parent   *Node
	handlers map[string]func(*Ctx)
	s        *session
}

// New 创建一个未挂载节点。
func New(typ string, props Props, children ...*Node) *Node {
	if props == nil {
		props = Props{}
	}
	return &Node{typ: typ, props: props, children: children}
}

// ID 返回节点 id（未挂载时为空）。
func (n *Node) ID() string {
	n.mu.Lock()
	defer n.mu.Unlock()
	return n.id
}

// Add 追加子节点并返回它。
func (n *Node) Add(child *Node) *Node {
	n.mu.Lock()
	index := len(n.children)
	n.children = append(n.children, child)
	child.parent = n
	s := n.s
	n.mu.Unlock()

	if s == nil {
		return child
	}
	if child.s == nil {
		child.attach(s)
	}
	s.pushOp(Op{Op: "insert", Parent: n.id, Index: index, Node: child.snapshot()})
	return child
}

// Insert 在指定位置插入子节点。
func (n *Node) Insert(index int, child *Node) *Node {
	n.mu.Lock()
	if index < 0 {
		index = 0
	}
	if index > len(n.children) {
		index = len(n.children)
	}
	n.children = append(n.children, nil)
	copy(n.children[index+1:], n.children[index:])
	n.children[index] = child
	child.parent = n
	s := n.s
	n.mu.Unlock()

	if s == nil {
		return child
	}
	if child.s == nil {
		child.attach(s)
	}
	s.pushOp(Op{Op: "insert", Parent: n.id, Index: index, Node: child.snapshot()})
	return child
}

// Remove 从父节点移除自己。
func (n *Node) Remove() {
	n.mu.Lock()
	parent := n.parent
	if parent == nil {
		n.mu.Unlock()
		return
	}
	index := -1
	for i, child := range parent.children {
		if child == n {
			index = i
			break
		}
	}
	if index < 0 {
		n.mu.Unlock()
		return
	}
	parent.children = append(parent.children[:index], parent.children[index+1:]...)
	n.parent = nil
	s := parent.s
	id := n.id
	n.mu.Unlock()

	if s != nil && id != "" {
		s.pushOp(Op{Op: "remove", ID: id})
	}
}

// Set 修改属性并产生 patch。
func (n *Node) Set(key string, value any) *Node {
	n.mu.Lock()
	n.props[key] = value
	s := n.s
	id := n.id
	n.mu.Unlock()
	if s != nil && id != "" {
		s.pushOp(Op{Op: "set", ID: id, Props: Props{key: value}})
	}
	return n
}

// SetText 是 Set("text", v) 的快捷方式。
func (n *Node) SetText(text string) *Node { return n.Set("text", text) }

// SetEnabled 控制按钮/输入框可用状态。
func (n *Node) SetEnabled(enabled bool) *Node { return n.Set("disabled", !enabled) }

// On 注册事件处理器（press/change/submit/longPress/secondaryTap 等）。
func (n *Node) On(event string, handler func(*Ctx)) *Node {
	n.mu.Lock()
	if n.handlers == nil {
		n.handlers = map[string]func(*Ctx){}
	}
	n.handlers[event] = handler
	if n.props == nil {
		n.props = Props{}
	}
	// 告诉宿主这个节点是可交互的（宿主据此挂回调）。
	n.props[eventProp(event)] = true
	n.mu.Unlock()
	return n
}

func eventProp(event string) string {
	switch event {
	case "press":
		return "onPress"
	case "longPress":
		return "onLongPress"
	case "secondaryTap":
		return "onSecondaryTap"
	case "change":
		return "onChange"
	case "submit":
		return "onSubmit"
	case "toggle":
		return "onChange"
	default:
		return "on" + event
	}
}

func (n *Node) handlerFor(event string) func(*Ctx) {
	n.mu.Lock()
	defer n.mu.Unlock()
	if n.handlers == nil {
		return nil
	}
	return n.handlers[event]
}

func (n *Node) attach(s *session) {
	n.mu.Lock()
	n.s = s
	n.id = s.newNodeID()
	id := n.id
	children := append([]*Node(nil), n.children...)
	props := make([]any, 0, len(n.props))
	for _, value := range n.props {
		props = append(props, value)
	}
	n.mu.Unlock()
	s.registerNode(id, n)
	// props 里也可能嵌套节点（Scaffold 的 appBar、AppBar 的 actions 等），
	// 同样要给它们分配 id，宿主才能把事件路由回来。
	for _, value := range props {
		attachValue(s, value)
	}
	for _, child := range children {
		child.mu.Lock()
		child.parent = n
		child.mu.Unlock()
		child.attach(s)
	}
}

func attachValue(s *session, value any) {
	switch typed := value.(type) {
	case *Node:
		if typed.s == nil {
			typed.attach(s)
		}
	case []*Node:
		for _, child := range typed {
			if child.s == nil {
				child.attach(s)
			}
		}
	case Props:
		for _, item := range typed {
			attachValue(s, item)
		}
	case map[string]any:
		for _, item := range typed {
			attachValue(s, item)
		}
	case []any:
		for _, item := range typed {
			attachValue(s, item)
		}
	}
}

func (n *Node) snapshot() *wireNode {
	n.mu.Lock()
	defer n.mu.Unlock()
	props := make(map[string]any, len(n.props))
	for key, value := range n.props {
		props[key] = normalizeValue(value)
	}
	children := make([]*wireNode, 0, len(n.children))
	for _, child := range n.children {
		children = append(children, child.snapshot())
	}
	return &wireNode{
		ID:       n.id,
		Type:     n.typ,
		Props:    props,
		Children: children,
	}
}

func (n *Node) findChildByID(id string) *Node {
	n.mu.Lock()
	defer n.mu.Unlock()
	for _, child := range n.children {
		if child.id == id {
			return child
		}
	}
	return nil
}

// normalizeValue 允许 props 里嵌套节点（例如 Scaffold 的 appBar）。
func normalizeValue(value any) any {
	switch typed := value.(type) {
	case *Node:
		return typed.snapshot()
	case []*Node:
		items := make([]*wireNode, 0, len(typed))
		for _, child := range typed {
			items = append(items, child.snapshot())
		}
		return items
	case Props:
		return normalizeMap(typed)
	case map[string]any:
		return normalizeMap(typed)
	case []any:
		items := make([]any, len(typed))
		for i, item := range typed {
			items[i] = normalizeValue(item)
		}
		return items
	default:
		return value
	}
}

func normalizeMap(source map[string]any) map[string]any {
	result := make(map[string]any, len(source))
	for key, value := range source {
		result[key] = normalizeValue(value)
	}
	return result
}
