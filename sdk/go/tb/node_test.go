package tb

import (
	"encoding/json"
	"testing"
)

func TestRegistryDeclaration(t *testing.T) {
	registry := &Registry{}
	registry.Page("home", "首页", "home", func(*Ctx) *Node { return New("Text", nil) })
	registry.Action("open", "Homepage:Menu", "打开", "code", "home")
	registry.Permissions("http", "files.read")

	decl := registry.declaration()
	if decl.API != 2 || len(decl.Pages) != 1 || len(decl.Actions) != 1 {
		t.Fatalf("unexpected declaration: %+v", decl)
	}
	data, err := json.Marshal(decl)
	if err != nil {
		t.Fatal(err)
	}
	if len(data) == 0 {
		t.Fatal("empty json")
	}
}

func TestNodeSnapshotNestedProps(t *testing.T) {
	appBar := New("AppBar", Props{"title": "hi"})
	button := New("IconButton", Props{"icon": "refresh"})
	appBar.Add(button)
	node := New("Scaffold", Props{"appBar": appBar}, New("Text", Props{"text": "body"}))
	snapshot := node.snapshot()

	appBarSnapshot, ok := snapshot.Props["appBar"].(*wireNode)
	if !ok {
		t.Fatalf("appBar not normalized: %T", snapshot.Props["appBar"])
	}
	if appBarSnapshot.Type != "AppBar" {
		t.Fatalf("unexpected appBar type: %s", appBarSnapshot.Type)
	}
	if len(appBarSnapshot.Children) != 1 {
		t.Fatalf("appBar children lost")
	}
}
