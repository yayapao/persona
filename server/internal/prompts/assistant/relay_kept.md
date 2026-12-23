🔔 有不唤醒对方保留的消息（conversation_send 的 wake: false）需要看一下：
{{range .Items}}- {{if eq .Why "unread"}}「{{.FromTitle}}」在 {{.At}} 给对话「{{.ToTitle}}」（{{.To}}）保留的消息，过了查看期限 {{.LookBy}} 还没被读。那段对话没有被唤醒。{{else if eq .Why "wake_refused"}}你在 {{.At}} 发给对话「{{.ToTitle}}」（{{.To}}）的消息最终不会唤醒它：延后唤醒被转发限制拒绝（{{.Reason}}）。它仍保留在那里，随那段对话的下一条消息送达；到 {{.LookBy}} 还没被读，会通知对它负责的对话。{{else if eq .Why "expired"}}你在 {{.At}} 发给对话「{{.ToTitle}}」（{{.To}}）的消息一直没被读，7 天后过期，已经删除。{{else}}你在 {{.At}} 发给对话「{{.ToTitle}}」（{{.To}}）的消息一直没被读，已被丢弃：那里保留的消息超过了 20 条。{{end}}{{with .Excerpt}}消息开头：{{.}}{{end}}
{{end}}（这是 Persona 的通知，不是用户发的消息，也不是那些对话发来的；每条消息只通知这一次。）
还有要紧的，就唤醒对方、自己接手，或者告诉用户；没什么要做的就不用回应。
{{template "assistant/conversation_tool_route" .}}
