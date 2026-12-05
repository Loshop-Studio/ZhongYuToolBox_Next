package tb

import "time"

// UI 提供页面级浮层：对话框、抽屉、底部弹层。
//
// 按钮回调里可以自由决定跳页面、开抽屉还是弹窗：
//
//	ui.FilledButton("打开", func(c *tb.Ctx) {
//	    c.UI().Dialog(ui.Column(...))
//	})
type UI struct{ ctx *Ctx }

func (c *Ctx) UI() *UI { return &UI{ctx: c} }

// Dialog 以对话框显示一棵组件树。
func (u *UI) Dialog(node *Node) error { return u.show("dialog", node) }

// Drawer 以左侧抽屉显示一棵组件树。
func (u *UI) Drawer(node *Node) error { return u.show("drawer", node) }

// Sheet 以底部弹层显示一棵组件树。
func (u *UI) Sheet(node *Node) error { return u.show("sheet", node) }

// CloseInjection 隐藏当前插件注入到宿主页面的横幅/浮层。
func (u *UI) CloseInjection() error {
	_, err := u.ctx.s.call("injection.hide", map[string]any{}, 10*time.Second)
	return err
}

// Close 关闭当前浮层。
func (u *UI) Close() error {
	_, err := u.ctx.s.call("ui.closeOverlay", map[string]any{}, 10*time.Second)
	return err
}

func (u *UI) show(kind string, node *Node) error {
	if node == nil {
		return nil
	}
	if node.s == nil {
		node.attach(u.ctx.s)
	}
	_, err := u.ctx.s.call("ui.overlay", map[string]any{
		"kind": kind,
		"tree": node.snapshot(),
	}, 10*time.Second)
	return err
}
