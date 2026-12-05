package tb

import (
	"bufio"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"strconv"
	"sync"
	"sync/atomic"
	"time"
)

type wireNode struct {
	ID       string         `json:"id"`
	Type     string         `json:"type"`
	Props    map[string]any `json:"props,omitempty"`
	Children []*wireNode    `json:"children,omitempty"`
}

type Op struct {
	Op     string         `json:"op"`
	ID     string         `json:"id,omitempty"`
	Parent string         `json:"parent,omitempty"`
	Index  int            `json:"index,omitempty"`
	Node   *wireNode      `json:"node,omitempty"`
	Props  map[string]any `json:"props,omitempty"`
}

type incoming struct {
	T       string          `json:"t"`
	ID      any             `json:"id,omitempty"`
	Payload json.RawMessage `json:"payload,omitempty"`
}

type rpcResult struct {
	OK    bool            `json:"ok"`
	Value json.RawMessage `json:"value"`
	Error string          `json:"error"`
}

type session struct {
	app    App
	reg    *Registry
	ctx    *Ctx
	out    *bufio.Writer
	reader *bufio.Reader
	outMu  sync.Mutex
	nodes  map[string]*Node
	nodeID int

	opsMu sync.Mutex
	ops   []Op
	wake  chan struct{}
	inbox chan incoming
	done  chan struct{}
	once  sync.Once

	rpcMu   sync.Mutex
	rpcSeq  int64
	pending map[int64]chan rpcResult

	stateMu sync.Mutex
	state   map[string]any

	eventMu       sync.Mutex
	eventHandlers map[int64]eventSubscription
	subSeq        int64

	pluginID string
	dataDir  string
}

func newSession(app App, reg *Registry, pluginID, dataDir string, reader *bufio.Reader) *session {
	return &session{
		app:           app,
		reg:           reg,
		out:           bufio.NewWriter(os.Stdout),
		reader:        reader,
		nodes:         map[string]*Node{},
		wake:          make(chan struct{}, 1),
		inbox:         make(chan incoming, 32),
		done:          make(chan struct{}),
		pending:       map[int64]chan rpcResult{},
		state:         map[string]any{},
		eventHandlers: map[int64]eventSubscription{},
		pluginID:      pluginID,
		dataDir:       dataDir,
	}
}

func (s *session) newNodeID() string {
	s.nodeID++
	return fmt.Sprintf("n%d", s.nodeID)
}

func (s *session) registerNode(id string, node *Node) {
	s.nodes[id] = node
}

func (s *session) send(message map[string]any) {
	data, err := json.Marshal(message)
	if err != nil {
		return
	}
	s.outMu.Lock()
	defer s.outMu.Unlock()
	_, _ = s.out.Write(data)
	_ = s.out.WriteByte('\n')
	_ = s.out.Flush()
}

func (s *session) pushOp(op Op) {
	s.opsMu.Lock()
	s.ops = append(s.ops, op)
	s.opsMu.Unlock()
	select {
	case s.wake <- struct{}{}:
	default:
	}
}

func (s *session) flush() {
	s.opsMu.Lock()
	if len(s.ops) == 0 {
		s.opsMu.Unlock()
		return
	}
	ops := s.ops
	s.ops = nil
	s.opsMu.Unlock()
	s.send(map[string]any{
		"t": "patch",
		"payload": map[string]any{
			"seq": time.Now().UnixNano(),
			"ops": ops,
		},
	})
}

func (s *session) readLoop() {
	for {
		line, err := s.reader.ReadString('\n')
		if len(line) == 0 && err != nil {
			s.shutdown()
			return
		}
		var message incoming
		if json.Unmarshal([]byte(line), &message) != nil {
			if err != nil {
				s.shutdown()
				return
			}
			continue
		}
		if message.T == "rpcResult" {
			s.resolveRPC(message)
		} else {
			select {
			case s.inbox <- message:
			case <-s.done:
				return
			}
		}
		if err != nil {
			s.shutdown()
			return
		}
	}
}

func (s *session) resolveRPC(message incoming) {
	var payload struct {
		OK    bool            `json:"ok"`
		Value json.RawMessage `json:"value"`
		Error string          `json:"error"`
	}
	if err := json.Unmarshal(message.Payload, &payload); err != nil {
		return
	}
	id := idToInt64(message.ID)
	s.rpcMu.Lock()
	ch := s.pending[id]
	delete(s.pending, id)
	s.rpcMu.Unlock()
	if ch == nil {
		return
	}
	select {
	case ch <- rpcResult{OK: payload.OK, Value: payload.Value, Error: payload.Error}:
	default:
	}
}

func (s *session) call(method string, args any, timeout time.Duration) (json.RawMessage, error) {
	id := atomic.AddInt64(&s.rpcSeq, 1)
	ch := make(chan rpcResult, 1)
	s.rpcMu.Lock()
	s.pending[id] = ch
	s.rpcMu.Unlock()
	s.send(map[string]any{
		"t":  "rpc",
		"id": id,
		"payload": map[string]any{
			"method": method,
			"args":   args,
		},
	})
	select {
	case result := <-ch:
		if !result.OK {
			if result.Error == "" {
				return nil, errors.New("宿主调用失败")
			}
			return nil, errors.New(result.Error)
		}
		return result.Value, nil
	case <-time.After(timeout):
		s.rpcMu.Lock()
		delete(s.pending, id)
		s.rpcMu.Unlock()
		return nil, errors.New("宿主调用超时")
	case <-s.done:
		return nil, errors.New("会话已关闭")
	}
}

func (s *session) loop() {
	for {
		select {
		case <-s.done:
			if s.app.OnStop != nil {
				s.app.OnStop(s.ctx)
			}
			return
		case message := <-s.inbox:
			s.handle(message)
			s.flush()
		case <-s.wake:
			s.flush()
		}
	}
}

func (s *session) handle(message incoming) {
	switch message.T {
	case "event":
		var payload struct {
			Node  string `json:"node"`
			Event string `json:"event"`
			Args  []any  `json:"args"`
		}
		if json.Unmarshal(message.Payload, &payload) != nil {
			return
		}
		node := s.nodes[payload.Node]
		if node == nil {
			return
		}
		handler := node.handlerFor(payload.Event)
		if handler == nil {
			return
		}
		previous := s.ctx.Event
		s.ctx.Event = Event{Node: payload.Node, Name: payload.Event, Args: payload.Args}
		func() {
			defer func() {
				if recovered := recover(); recovered != nil {
					s.error(fmt.Errorf("事件 %s 处理失败: %v", payload.Event, recovered))
				}
			}()
			handler(s.ctx)
		}()
		s.ctx.Event = previous
	case "declare":
		s.send(map[string]any{
			"t":       "declared",
			"id":      message.ID,
			"payload": s.reg.declaration(),
		})
	case "open":
		var payload struct {
			Page    string         `json:"page"`
			Context map[string]any `json:"context"`
		}
		_ = json.Unmarshal(message.Payload, &payload)
		handler := s.reg.pageHandler(payload.Page)
		if handler == nil {
			s.send(map[string]any{"t": "error", "id": message.ID, "payload": map[string]any{
				"message": "未注册页面：" + payload.Page,
			}})
			return
		}
		root := handler(s.ctx)
		if root == nil {
			root = New("Text", Props{"text": "页面没有返回内容"})
		}
		root.attach(s)
		s.send(map[string]any{"t": "tree", "id": message.ID, "payload": map[string]any{
			"tree": root.snapshot(),
			"seq":  0,
		}})
	case "query":
		var query Query
		_ = json.Unmarshal(message.Payload, &query)
		var entries []Entry
		if s.app.Dynamic != nil {
			entries = s.app.Dynamic(&query)
		}
		if entries == nil {
			entries = []Entry{}
		}
		s.send(map[string]any{"t": "entries", "id": message.ID, "payload": map[string]any{
			"entries": entries,
		}})
	case "auth":
		var payload struct {
			Provider string         `json:"provider"`
			Account  map[string]any `json:"account"`
		}
		_ = json.Unmarshal(message.Payload, &payload)
		if s.app.Auth == nil {
			s.send(map[string]any{"t": "authResult", "id": message.ID, "payload": map[string]any{
				"ok": false, "error": "插件没有实现登录提供方",
			}})
			return
		}
		result, err := s.app.Auth(payload.Provider, payload.Account)
		if err != nil {
			s.send(map[string]any{"t": "authResult", "id": message.ID, "payload": map[string]any{
				"ok": false, "error": err.Error(),
			}})
			return
		}
		s.send(map[string]any{"t": "authResult", "id": message.ID, "payload": map[string]any{
			"ok": true, "auth": result,
		}})
	case "hostEvent":
		var payload struct {
			Name string         `json:"name"`
			Data map[string]any `json:"data"`
		}
		if json.Unmarshal(message.Payload, &payload) != nil {
			return
		}
		s.eventMu.Lock()
		handlers := make([]eventSubscription, 0, len(s.eventHandlers))
		for _, handler := range s.eventHandlers {
			if handler.name == payload.Name {
				handlers = append(handlers, handler)
			}
		}
		s.eventMu.Unlock()
		for _, handler := range handlers {
			handler.handler(s.ctx, payload.Data)
		}
	case "shutdown":
		s.shutdown()
	}
}

func (s *session) shutdown() {
	s.once.Do(func() {
		close(s.done)
	})
}

func (s *session) error(err error) {
	s.send(map[string]any{"t": "error", "payload": map[string]any{
		"message": err.Error(),
	}})
}

func idToInt64(value any) int64 {
	switch typed := value.(type) {
	case float64:
		return int64(typed)
	case int64:
		return typed
	case int:
		return int64(typed)
	case string:
		parsed, _ := strconv.ParseInt(typed, 10, 64)
		return parsed
	}
	return 0
}
