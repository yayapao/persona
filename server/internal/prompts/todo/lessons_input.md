任务：{{.Title}}
{{with .Request}}
用户最初的要求：
{{.}}
{{end}}{{with .Goal}}
目标：{{.}}
{{end}}{{if .Criteria}}
验收标准：
{{range .Criteria}}- {{.}}
{{end}}{{end}}{{if .Changes}}
做的过程中改过的范围：
{{range .Changes}}- {{.Change}}{{with .Why}}（原因：{{.}}）{{end}}
{{end}}{{end}}{{if .Reviews}}
验收记录（先到后）：
{{range .Reviews}}- {{.Verdict}}{{if .Round}} · 第 {{.Round}} 轮{{end}}{{with .By}} · {{.}}{{end}}{{with .Note}}：{{.}}{{end}}
{{range .Unmet}}  - 没达到：{{.Criterion}}{{with .Evidence}}（{{.}}）{{end}}
{{end}}{{end}}{{end}}{{if .Answers}}
用户在做的过程中回答的问题：
{{range .Answers}}- {{.Question}} → {{.Choice}}
{{end}}{{end}}{{if .Result}}
结束时每条标准的结果：
{{range .Result}}- {{.Criterion}}：{{.State}}{{with .Evidence}}（{{.}}）{{end}}
{{end}}{{end}}{{if .ExpectMinutes}}
预计 {{.ExpectMinutes}} 分钟{{if .ActualMinutes}}，实际 {{.ActualMinutes}} 分钟{{end}}
{{end}}{{with .Reply}}
Agent 最后的回复：
{{.}}
{{end}}{{if .Known}}
这个项目已经记下的经验：
{{range .Known}}- [{{.ID}}] {{.Kind}}：{{.Text}}
{{end}}{{end}}{{if .Deleted}}
用户已删除、不应重新学习的经验：
{{range .Deleted}}- [{{.ID}}] {{.Kind}}：{{.Text}}
{{end}}{{end}}
