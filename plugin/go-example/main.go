package main

import (
	"fmt"

	tb "zytb/tb"
	"zytb/tb/ui"
)

func main() {
	tb.Run(tb.App{
		Static: func(registry *tb.Registry) {
			registry.Page("home", "Go 插件示例", "code", Home)
			registry.Page("about", "关于", "info", About)
			registry.Action("open", "Homepage:Menu", "Go 插件示例", "code", "home")
			registry.Provider("demo", "演示账号")
			registry.Inject("banner", "bottom", "", "banner")
			registry.Page("banner", "注入横幅", "", Banner)
		},
		Auth: func(provider string, account map[string]any) (map[string]any, error) {
			if provider != "demo" {
				return nil, fmt.Errorf("未知登录提供方：%s", provider)
			}
			name := "演示用户"
			if value, ok := account["userName"].(string); ok && value != "" {
				name = value
			}
			return map[string]any{
				"token":       "demo-token-" + name,
				"apiBaseUrl":  "https://demo.invalid",
				"userName":    name,
				"displayName": name,
				"userId":      "demo-1",
			}, nil
		},
		Dynamic: func(query *tb.Query) []tb.Entry {
			if query.Position == "Note:Detail" {
				return []tb.Entry{{
					ID:     "note-tools",
					Kind:   "action",
					Label:  "Go 工具",
					Icon:   "build",
					PageID: "home",
				}}
			}
			return nil
		},
	})
}

func Home(ctx *tb.Ctx) *tb.Node {
	count := ctx.State("count")
	if count.Get() == nil {
		count.Set(0)
	}

	label := ui.Text(fmt.Sprintf("点击 %d 次", count.Int()), ui.P{"fontSize": 20})
	button := ui.FilledButton("加一", func(c *tb.Ctx) {
		next := count.Int() + 1
		count.Set(next)
		label.SetText(fmt.Sprintf("点击 %d 次", next))
	})

	name := ctx.State("name")
	if name.Get() == nil {
		name.Set("")
	}
	echo := ui.Text("你输入了：" + name.String())

	textField := ui.TextField(
		ui.P{"label": "输入点什么", "hint": "实时回显"},
		func(c *tb.Ctx, value string) {
			name.Set(value)
			echo.SetText("你输入了：" + value)
		},
		nil,
	)

	enabled := ctx.State("enabled")
	if enabled.Get() == nil {
		enabled.Set(true)
	}
	switchNode := ui.Switch(enabled.Bool(), func(c *tb.Ctx, value bool) {
		enabled.Set(value)
		button.SetEnabled(value)
	})

	return ui.Scaffold(
		"Go 插件示例",
		ui.ListView(ui.P{"padding": []int{16, 8, 16, 24}},
			ui.Text("你好，TbPlugin"),
			ui.Card(ui.P{"variant": "filled"},
				ui.Column(ui.P{"gap": 8},
					label,
					ui.Row(ui.P{"gap": 8}, button,
						ui.TonalButton("归零", func(c *tb.Ctx) {
							count.Set(0)
							label.SetText("点击 0 次")
						}),
					),
				),
			),
			textField,
			echo,
			ui.Row(ui.P{"gap": 8},
				ui.Text("启用按钮"),
				switchNode,
			),
			ui.Divider(),
			ui.Text("按钮回调里决定：跳页面 / 抽屉 / 弹窗", ui.P{"fontSize": 12}),
			ui.Row(ui.P{"gap": 8},
				ui.OutlinedButton("弹窗", func(c *tb.Ctx) {
					_ = c.UI().Dialog(overlayDemo("弹窗"))
				}),
				ui.OutlinedButton("抽屉", func(c *tb.Ctx) {
					_ = c.UI().Drawer(overlayDemo("抽屉"))
				}),
				ui.OutlinedButton("底部", func(c *tb.Ctx) {
					_ = c.UI().Sheet(overlayDemo("底部弹层"))
				}),
			),
			ui.Text("画板/视频复合组件已接入 SDK；示例不加载无效占位 URL。", ui.P{"fontSize": 12}),
			ui.FilledButton("关于", func(c *tb.Ctx) {
				_ = c.Nav().OpenPage("about", nil)
			}),
			ui.FilledButton("读取文件", func(c *tb.Ctx) {
				ref, err := c.Files().Pick(tb.PickOptions{Types: []string{"zip", "png"}})
				if err != nil {
					_ = c.Toast("选择失败：" + err.Error())
					return
				}
				_ = c.Toast("已选择：" + ref.Name + "（" + fmt.Sprint(ref.Size) + " 字节）")
			}),
		),
	)
}

func About(ctx *tb.Ctx) *tb.Node {
	return ui.Scaffold(
		"关于",
		ui.Column(ui.P{"padding": 16, "gap": 12},
			ui.Text("TbPlugin Go SDK 示例"),
			ui.Text("组件树是可变对象，改属性宿主自动更新。", ui.P{"fontSize": 12}),
			ui.FilledButton("返回", func(c *tb.Ctx) { _ = c.Nav().Pop() }),
		),
	)
}

func overlayDemo(title string) *tb.Node {
	return ui.Column(ui.P{"gap": 12},
		ui.Text(title, ui.P{"fontSize": 18}),
		ui.Text("这是插件插入的浮层，可以继续放任意组件。", ui.P{"fontSize": 12}),
		ui.FilledButton("关闭", func(c *tb.Ctx) { _ = c.UI().Close() }),
	)
}

func Banner(ctx *tb.Ctx) *tb.Node {
	return ui.Card(ui.P{"variant": "filled"},
		ui.Row(ui.P{"gap": 8},
			ui.Icon("extension"),
			ui.Text("这是插件注入到宿主页面底部的横幅", ui.P{"fontSize": 12}),
			ui.TextButton("关闭", func(c *tb.Ctx) { _ = c.UI().CloseInjection() }),
			ui.TextButton("关闭", func(c *tb.Ctx) { _ = c.UI().Close() }),
		),
	)
}
