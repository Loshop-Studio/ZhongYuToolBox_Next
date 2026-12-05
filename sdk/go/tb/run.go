package tb

import (
	"bufio"
	"encoding/json"
	"fmt"
	"os"
)

// App 是插件入口。
type App struct {
	Static  func(*Registry)
	Dynamic func(*Query) []Entry
	Auth    func(provider string, account map[string]any) (map[string]any, error)
	OnStart func(*Ctx)
	OnStop  func(*Ctx)
}

// Run 启动插件进程，等待宿主的第一条 init 消息；之后所有操作都走 JSON。
//
// 插件进程只启动一次，页面、declare、query、auth、事件共享同一份内存状态。
func Run(app App) {
	reader := bufio.NewReader(os.Stdin)
	line, err := reader.ReadBytes('\n')
	if err != nil {
		fmt.Fprintln(os.Stderr, "tb: 没有收到 init 消息")
		os.Exit(64)
	}
	var initMessage struct {
		T       string `json:"t"`
		Payload struct {
			API      int            `json:"api"`
			PluginID string         `json:"pluginId"`
			DataDir  string         `json:"dataDir"`
			Host     map[string]any `json:"host"`
		} `json:"payload"`
	}
	if err := json.Unmarshal(line, &initMessage); err != nil || initMessage.T != "init" {
		fmt.Fprintln(os.Stderr, "tb: 第一条消息必须是 init")
		os.Exit(64)
	}

	registry := &Registry{}
	if app.Static != nil {
		app.Static(registry)
	}

	s := newSession(app, registry, initMessage.Payload.PluginID, initMessage.Payload.DataDir, reader)
	s.ctx = &Ctx{s: s}
	if app.OnStart != nil {
		app.OnStart(s.ctx)
	}
	s.send(map[string]any{
		"t": "ready",
		"payload": map[string]any{
			"apiVersion": 2,
			"sdkVersion": Version,
			"pluginId":   initMessage.Payload.PluginID,
		},
	})
	go s.readLoop()
	s.loop()
}
