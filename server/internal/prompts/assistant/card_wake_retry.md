上一个回合没有处理这张卡片。请在本回合处理。{{if .OwnerAnswer}}先核对用户选定的操作是否已执行，再继续处理并告诉用户结果。{{else}}用 interaction_answer 回答；若需用户决定，用 ask_escalate，传入 {{if .TodoID}}todo_id={{.TodoID}}{{else}}此卡的 interaction_id{{end}}。{{end}}

{{.Original}}
