{{if .AutoStarted}}{{if .Continued}}已按{{.Owner}}的自动启动设置向原 Agent 发送后续指令（{{.Machine}} 上的会话 {{.Session}}），指令：{{else}}Agent 已按{{.Owner}}的自动启动设置自动开启（{{.Machine}} 上的会话 {{.Session}}），指令：{{end}}{{else}}{{if .Continued}}{{.Owner}}确认了，已向原 Agent 发送后续指令（{{.Machine}} 上的会话 {{.Session}}）{{else}}{{.Owner}}确认了，Agent 已经开了（{{.Machine}} 上的会话 {{.Session}}）{{end}}，指令{{if .Edited}}（{{.Owner}}改过）{{end}}：{{end}}
{{.Text}}

它停下来时，你会收到它最后说的话或失败原因，那时再交建议。现在调 inbox_suggest 只给 recap 更新总结。
