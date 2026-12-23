<persona-context kind="context" title="项目 · {{attr .Name}} · 经验" url="">
这是这个项目之前验收过的任务里学到的经验（重复次数多的在前）。用它们少走已知的弯路；和这次任务的要求不一致时，以这次的要求为准。
{{range .Lessons}}- {{if eq .Kind "repeated_mistake"}}反复出现的错误{{else if eq .Kind "missing_context"}}该知道的背景{{else if eq .Kind "wasted_step"}}浪费时间的步骤{{else}}更好的做法{{end}}：{{ctx .Text}}{{if gt .Seen 1}} · {{.Seen}} 次{{end}}{{with .When}} · {{ctx .}}{{end}}
{{end}}</persona-context>
