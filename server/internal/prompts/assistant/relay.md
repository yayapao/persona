{{/* Keep the relay envelope byte-for-byte for clients that match its full text. The assistant's normal and space instructions carry assistant/conversation_tool_route. */}}<persona-context kind="context" title="来自对话「{{attr .FromTitle}}」" url="">
这条消息不是用户本人发的，是 Persona 的另一段对话（{{.FromID}}）用 {{.Tool}} 发来的，第 {{.Hop}} 跳（最多 {{.MaxHops}} 跳）。
按里面说的做。要把结果告诉那段对话就用 conversation_send 发回 {{.FromID}}；只是确认收到就不要回，免得两段对话来回发。
</persona-context>
{{with .Priority}}<persona-context kind="context" title="紧急消息" url="">
优先级：{{.}}（对话间紧急消息），请优先处理。
</persona-context>
{{end}}{{with .Quote}}<persona-context kind="owner-request" message_id="{{attr .ID}}">
{{if .Part}}下面摘录了用户消息中的一段原话{{else}}下面是用户本人的原话{{end}}，Persona 按消息核对过，一字未改（{{.At.Format "1月2日 15:04"}}{{if .Main}}，在主对话里说的{{else}}{{with .Conversation}}，在「{{.}}」里说的{{end}}{{end}}）。
{{ctx .Text}}
</persona-context>
{{end}}{{.Text}}
