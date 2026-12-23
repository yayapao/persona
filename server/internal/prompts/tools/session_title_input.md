{{ $user := "用户：" }}{{ $assistant := "助手：" }}{{if .Source}}（这段对话不是在 App 里开的。开它的扩展管它叫「{{.Source}}」，只作参考：标题照样写这段对话要做的那件事。）

{{end}}{{range $index, $turn := .Exchanges}}{{if $index}}

{{end}}{{$user}}{{if $turn.User}}
{{$turn.User}}{{end}}{{range $turn.Contexts}}

<title-context{{with .Title}} title="{{attr .}}"{{end}}{{with .Source}} source="{{attr .}}"{{end}}>{{html .Excerpt}}</title-context>{{end}}{{if .Reply}}

{{$assistant}}
{{.Reply}}{{end}}{{end}}{{if .Retry}}

（上一次回的「{{.Retry}}」不合格式：类型只能是上面十个之一，主题不超过 14 个字。重新给一个。）{{end}}
