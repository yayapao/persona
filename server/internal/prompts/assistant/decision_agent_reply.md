{{if .Handled}}Owner reply in {{.Machine}}/{{.Session}}: {{printf "%q" .Text}}. {{with .Closeout}}Agent closeout: {{printf "%q" .}}. {{end}}Owner ask withdrawn. Verify the task's result or clarify; record only an explicit choice.
{{else}}用户已在 {{.Machine}}/{{.Session}} 发话，默认执行已暂停；用 `agent_read` 核对，再 `task_decided` 或澄清。
{{end}}
