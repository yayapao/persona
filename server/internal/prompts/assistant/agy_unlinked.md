{{range $i, $p := .Panes}}{{if $i}}
{{end}}{{if not .Pane}}agy 终端尚未关联到会话，Persona 这次无法核实候选会话。{{else}}agy 终端 {{.Pane}} 尚未关联到会话，Persona 无法读取回复。{{if .Candidates}}候选会话：{{join .Candidates "、"}}。请先确认它属于这项任务，再采用其中的回复。{{else}}没有找到候选会话。{{end}}{{end}}{{end}}
