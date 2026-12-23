{{if .Supervisory}}Card ({{.Source}}) routed to you for a decision.{{else}}请审核这张内部卡片（{{.Source}}）。{{end}}
interaction_id={{.InteractionID}} kind={{.Kind}}{{with .Machine}} machine={{.}}{{end}}{{with .SessionID}} session_id={{.}}{{end}}{{with .Tool}} tool={{.}}{{end}}{{ if .ConfirmOutbound}}
请核实发起请求的对话是否已获授权向其负责的目标 Agent 委派任务。为保护隐私，消息正文不对审核方显示。{{ with .Target}}{{ if and .Machine .SessionID}}
目标 Agent machine={{printf "%q" .Machine}} session_id={{printf "%q" .SessionID}}{{ end}}{{ if .TodoID}}
进行中的待办 todo_id={{printf "%q" .TodoID}} caller_owns_or_supervises={{.CallerOwnsOrSupervises}} main_owns_or_supervises={{.MainOwnsOrSupervises}}{{else}}
尚未核实进行中的待办授权。{{ end}}{{ end}}{{ else if .Ask}}
{{.Ask}}{{ end}}{{ if .Answer}}

{{if .A2A}}这是你派出的 Agent 的卡，等你决定：用 a2a_send 在这个任务（task_id）上回复，{{if .Approval}}第一个词写 allow（允许）或 deny（拒绝），后面写理由{{else}}回复的文字就是答案{{end}}。不回复，它会在几分钟后交到上一级。{{else}}调用 interaction_answer，使用下方卡片发起方的 machine 和 session_id，并在 reason 中简要说明理由。{{if .Approval}}allow 为 true 表示允许，为 false 表示拒绝。{{else}}在 answers 中填每个问题的选项；无选项时填自由文本。{{end}}仅用文字回复会让卡片继续等待。处理后调用 supervision_finish（visibility="silent"）静默结束，不要再给用户写回复。
{"interaction_id":{{printf "%q" .InteractionID}},"machine":{{printf "%q" .Machine}},"session_id":{{printf "%q" .SessionID}},{{if .Approval}}"allow":true{{else}}"answers":{"<question>":"<option>"}{{end}},"reason":"<reason>"}{{ end}}{{ end}}
