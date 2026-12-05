package ui

import tb "zytb/tb"

// P 是属性表简写。
type P = tb.Props

func merge(base P, extras ...P) P {
	result := P{}
	for key, value := range base {
		result[key] = value
	}
	for _, extra := range extras {
		for key, value := range extra {
			result[key] = value
		}
	}
	return result
}

// N 是通用构造器：type + 属性 + 子节点。
func N(typ string, props P, children ...*tb.Node) *tb.Node {
	return tb.New(typ, props, children...)
}

func Text(text string, props ...P) *tb.Node {
	return tb.New("Text", merge(P{"text": text}, props...))
}

func Column(props P, children ...*tb.Node) *tb.Node {
	return tb.New("Column", merge(P{}, props), children...)
}

func Row(props P, children ...*tb.Node) *tb.Node {
	return tb.New("Row", merge(P{}, props), children...)
}

func Center(child *tb.Node, props ...P) *tb.Node {
	return tb.New("Center", merge(P{}, props...), child)
}

func Padding(all float64, child *tb.Node) *tb.Node {
	return tb.New("Padding", P{"padding": all}, child)
}

func SizedBox(width, height float64, child ...*tb.Node) *tb.Node {
	props := P{}
	if width >= 0 {
		props["width"] = width
	}
	if height >= 0 {
		props["height"] = height
	}
	return tb.New("SizedBox", props, child...)
}

func Container(props P, child ...*tb.Node) *tb.Node {
	return tb.New("Container", merge(P{}, props), child...)
}

func Expanded(child *tb.Node, props ...P) *tb.Node {
	return tb.New("Expanded", merge(P{}, props...), child)
}

func Flexible(child *tb.Node, props ...P) *tb.Node {
	return tb.New("Flexible", merge(P{}, props...), child)
}

func Spacer() *tb.Node { return tb.New("Spacer", P{}) }

func Divider(props ...P) *tb.Node { return tb.New("Divider", merge(P{}, props...)) }

func Icon(name string, props ...P) *tb.Node {
	return tb.New("Icon", merge(P{"name": name}, props...))
}

func Image(url string, props ...P) *tb.Node {
	return tb.New("Image", merge(P{"url": url}, props...))
}

func Card(props P, children ...*tb.Node) *tb.Node {
	return tb.New("Card", merge(P{}, props), children...)
}

func ListView(props P, children ...*tb.Node) *tb.Node {
	return tb.New("ListView", merge(P{}, props), children...)
}

func Wrap(props P, children ...*tb.Node) *tb.Node {
	return tb.New("Wrap", merge(P{}, props), children...)
}

func Stack(props P, children ...*tb.Node) *tb.Node {
	return tb.New("Stack", merge(P{}, props), children...)
}

func ListTile(props P) *tb.Node {
	return tb.New("ListTile", merge(P{}, props))
}

func Badge(label string, child *tb.Node) *tb.Node {
	return tb.New("Badge", P{"label": label}, child)
}

func Chip(label string, props ...P) *tb.Node {
	return tb.New("Chip", merge(P{"label": label}, props...))
}

func CircularProgressIndicator(props ...P) *tb.Node {
	return tb.New("CircularProgressIndicator", merge(P{}, props...))
}

func LinearProgressIndicator(props ...P) *tb.Node {
	return tb.New("LinearProgressIndicator", merge(P{}, props...))
}

func Switch(value bool, onChange func(*tb.Ctx, bool)) *tb.Node {
	node := tb.New("Switch", P{"value": value})
	node.On("change", func(ctx *tb.Ctx) {
		next := ctx.Event.Bool(0)
		// 受控组件：先把 value 写回节点，宿主才会画出新状态。
		node.Set("value", next)
		if onChange != nil {
			onChange(ctx, next)
		}
	})
	return node
}

func Slider(value, min, max float64, onChange func(*tb.Ctx, float64)) *tb.Node {
	node := tb.New("Slider", P{"value": value, "min": min, "max": max})
	node.On("change", func(ctx *tb.Ctx) {
		next := ctx.Event.Float(0)
		node.Set("value", next)
		if onChange != nil {
			onChange(ctx, next)
		}
	})
	return node
}

func TextField(props P, onChange func(*tb.Ctx, string), onSubmit func(*tb.Ctx, string)) *tb.Node {
	node := tb.New("TextField", merge(P{}, props))
	if onChange != nil {
		node.On("change", func(ctx *tb.Ctx) { onChange(ctx, ctx.Event.String(0)) })
	}
	if onSubmit != nil {
		node.On("submit", func(ctx *tb.Ctx) { onSubmit(ctx, ctx.Event.String(0)) })
	}
	return node
}

// Scaffold 会构造一个 AppBar 放进 appBar 属性；body 是第一个子节点。
func Scaffold(title string, body *tb.Node, props ...P) *tb.Node {
	merged := merge(P{}, props...)
	merged["appBar"] = AppBar(title)
	return tb.New("Scaffold", merged, body)
}

func AppBar(title string, actions ...*tb.Node) *tb.Node {
	return tb.New("AppBar", P{"title": title}, actions...)
}

func AppBarWithBack(title string, back bool, actions ...*tb.Node) *tb.Node {
	return tb.New("AppBar", P{"title": title, "backButton": back}, actions...)
}

func IconButton(icon string, onPress func(*tb.Ctx), props ...P) *tb.Node {
	node := tb.New("IconButton", merge(P{"icon": icon}, props...))
	if onPress != nil {
		node.On("press", onPress)
	}
	return node
}

func FilledButton(label string, onPress func(*tb.Ctx), props ...P) *tb.Node {
	return button("FilledButton", label, onPress, props...)
}

func TonalButton(label string, onPress func(*tb.Ctx), props ...P) *tb.Node {
	return button("FilledButton", label, onPress, merge(P{"variant": "tonal"}, props...))
}

func ElevatedButton(label string, onPress func(*tb.Ctx), props ...P) *tb.Node {
	return button("ElevatedButton", label, onPress, props...)
}

func TextButton(label string, onPress func(*tb.Ctx), props ...P) *tb.Node {
	return button("TextButton", label, onPress, props...)
}

func OutlinedButton(label string, onPress func(*tb.Ctx), props ...P) *tb.Node {
	return button("OutlinedButton", label, onPress, props...)
}

func button(typ, label string, onPress func(*tb.Ctx), props ...P) *tb.Node {
	node := tb.New(typ, merge(P{"label": label}, props...))
	if onPress != nil {
		node.On("press", onPress)
	}
	return node
}

func FloatingActionButton(icon, label string, onPress func(*tb.Ctx)) *tb.Node {
	props := P{"icon": icon}
	if label != "" {
		props["label"] = label
	}
	node := tb.New("FloatingActionButton", props)
	if onPress != nil {
		node.On("press", onPress)
	}
	return node
}

func GestureDetector(onTap func(*tb.Ctx), child *tb.Node) *tb.Node {
	node := tb.New("GestureDetector", P{}, child)
	if onTap != nil {
		node.On("press", onTap)
	}
	return node
}

func ClipRRect(radius float64, child *tb.Node) *tb.Node {
	return tb.New("ClipRRect", P{"borderRadius": radius}, child)
}

type Destination struct {
	Icon  string
	Label string
}

func NavigationBar(destinations []Destination, selected int, onSelect func(*tb.Ctx, int)) *tb.Node {
	items := make([]map[string]any, 0, len(destinations))
	for _, destination := range destinations {
		items = append(items, map[string]any{"icon": destination.Icon, "label": destination.Label})
	}
	node := tb.New("NavigationBar", P{"destinations": items, "selected": selected})
	node.On("select", func(ctx *tb.Ctx) {
		next := ctx.Event.Int(0)
		node.Set("selected", next)
		if onSelect != nil {
			onSelect(ctx, next)
		}
	})
	return node
}

func SegmentedButton(options []string, selected int, onSelect func(*tb.Ctx, int)) *tb.Node {
	node := tb.New("SegmentedButton", P{"options": options, "selected": selected})
	node.On("select", func(ctx *tb.Ctx) {
		next := ctx.Event.Int(0)
		node.Set("selected", next)
		if onSelect != nil {
			onSelect(ctx, next)
		}
	})
	return node
}
