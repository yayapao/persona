<persona-context kind="context" title="方向 · {{attr .Name}} · 说明" url="">
这件事属于方向「{{.Name}}」。下面是用户给这个方向所有任务写的说明，照着做；和任务本身的要求冲突时，以任务为准。
{{with .ProjectName}}
知识库项目：{{ctx .}}{{end}}{{with .ProjectGoal}}
目标：{{ctx .}}{{end}}

{{ctx .Notes}}
</persona-context>
