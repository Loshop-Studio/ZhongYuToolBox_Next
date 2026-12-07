package main

import "testing"

func TestQuoteArg(t *testing.T) {
	cases := []struct {
		in   string
		want string
	}{
		// 结尾反斜杠必须翻倍，否则会转义掉收尾引号，把后面参数吞进来
		{`C:\Program Files\中育ToolBox\`, `"C:\Program Files\中育ToolBox\\"`},
		{`C:\Program Files\中育ToolBox`, `"C:\Program Files\中育ToolBox"`},
		{`D:\Apps\ToolBox`, `D:\Apps\ToolBox`},
		{``, `""`},
		{`a"b c`, `"a\"b c"`},
	}
	for _, c := range cases {
		if got := quoteArg(c.in); got != c.want {
			t.Errorf("quoteArg(%q) = %q, want %q", c.in, got, c.want)
		}
	}
}
