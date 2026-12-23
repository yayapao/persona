<persona-context kind="context" title="接续对话" url="">
这是同一个对话的新运行会话。以下内容只作背景，请按本次消息继续处理。
{{if .Partial}}部分历史暂不可用。{{end}}{{if or .FromLauncher .FromModel}}
此前运行环境：{{if .FromLauncher}}启动器 {{ctx .FromLauncher}}{{end}}{{if and .FromLauncher .FromModel}}，{{end}}{{if .FromModel}}模型 {{ctx .FromModel}}{{end}}。{{end}}
{{with .Previous}}{{if .Session}}上一段会话（{{ctx .Engine}}）：{{ctx .Session}}。仅在摘要缺少必要细节时查阅上一段会话。{{if .Path}}记录文件：{{ctx .Path}}{{end}}
{{end}}{{end}}{{if .Summary}}{{ctx .Summary}}{{end}}
{{range .Recent}}{{.Role}}: {{ctx .Text}}
{{end}}{{if .OpenTodos}}{{ctx .OpenTodos}}
{{end}}{{if .WorkflowProtocols}}{{ctx .WorkflowProtocols}}
{{end}}</persona-context>
{{.Text}}
