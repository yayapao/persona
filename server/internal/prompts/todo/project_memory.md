<persona-context kind="context" title="项目 · {{attr .Name}} · 方向记忆" url="">
这是这件事明确所属项目和方向的记录。按顺序先看摘要，再看结果、决定和原因，最后看踩过的坑。agent_reported 表示主管还没有验收。
{{with .Summary}}
项目摘要：
{{ctx .}}
{{end}}{{if .Outcomes}}
最近的结果（新的在前）：
{{range .Outcomes}}- {{ctx .Text}}{{range .Links}} {{ctx .}}{{end}}{{if .When}} · {{ctx .When}}{{end}}{{if .Unaccepted}} · agent_reported · 主管未验收{{else if .Verification}} · {{ctx .Verification}}{{end}}
{{end}}{{end}}{{if .Decisions}}
仍有效的决定和原因（新的在前；不同 ID 的矛盾决定都保留）：
{{range .Decisions}}- [{{ctx .ID}}] {{ctx .Question}} → {{ctx .Choice}}{{if .Reason}}；理由：{{ctx .Reason}}{{end}}{{if .When}} · {{ctx .When}}{{end}}{{if .Unaccepted}} · agent_reported · 主管未验收{{else if .Verification}} · {{ctx .Verification}}{{end}}
{{end}}{{end}}{{if .Pitfalls}}
踩过的坑（新的在前）：
{{range .Pitfalls}}- {{ctx .Text}}{{if .When}} · {{ctx .When}}{{end}}{{if .Unaccepted}} · agent_reported · 主管未验收{{else if .Verification}} · {{ctx .Verification}}{{end}}
{{end}}{{end}}{{range .Extensions}}
扩展「{{ctx .Name}}」为这个项目整理的背景：
{{ctx .Text}}
{{end}}</persona-context>
