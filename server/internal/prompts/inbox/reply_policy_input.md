标题：{{.Title}}{{with .Sender}}
发送者：{{.}}{{end}}{{with .Source}}
来源：{{.}}{{end}}{{with .Kind}}
类型：{{.}}{{end}}

消息内容：
{{.Context}}{{with .ReplyText}}

待评估的回复文本：
{{.}}{{end}}
