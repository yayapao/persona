{{/* What a call bound to an agent sends it (docs/assistant/voice.md「Sending, gates, and 409」): the task on its first line (a run finds
the message by it when the transcript has no client_msg_id), then a context block. Not "keep the reply short": the
agent's work is what it is, the voice says what it needs of it. */}}{{.Task}}

<persona-context kind="context" title="语音对话" url="">
这是我在语音对话里说的，由语音助手转述，可能有识别错误；有歧义时先问我再动手。{{if .History}}

语音对话里刚才说的：{{range .History}}
{{if eq .Role "user"}}我{{else}}语音助手{{end}}：{{ctx .Text}}{{end}}{{end}}
</persona-context>
