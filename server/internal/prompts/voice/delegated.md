{{.Task}}

<persona-context kind="context" title="语音对话" url="">
这是我在语音对话里交代的，由语音助手转述，可能有识别错误，拿不准时先问我。做完后回复简短些，结果会念给我听。{{if .History}}

语音对话里刚才说的：{{range .History}}
{{if eq .Role "user"}}我{{else}}语音助手{{end}}：{{ctx .Text}}{{end}}{{end}}
</persona-context>
