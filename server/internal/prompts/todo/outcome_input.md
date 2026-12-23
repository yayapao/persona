任务：{{.Title}}
{{with .Prompt}}
派活时的要求：
{{.}}
{{end}}{{range .Replies}}
Agent（{{.Machine}}{{with .Cwd}} · {{.}}{{end}}）最后的回复：
{{.Text}}
{{end}}{{with .Report}}
Agent 的完成报告：
{{.}}
{{end}}{{with .Review}}
验收通过的评审：
{{with .Note}}{{.}}
{{end}}{{range .Checks}}- {{.Criterion}}：{{.Evidence}}
{{end}}{{end}}
