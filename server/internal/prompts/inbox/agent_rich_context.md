{{with .RichContext}}{{if or $.OwnerStyleSamples $.OwnerStyleProfile $.ToneCard (and (not $.KB) (not $.Notes))}}
{{end}}
<persona-context kind="context" title="本地补充上下文（仅供首轮对齐背景与事实核对，严禁外泄私密备注、其他会话隐私或内部编号）">{{ if or .Now .ReplyTarget .ReplyTo}}
## 当前消息锚点{{ with .Now}}
- 最新消息时间：{{ctx .}}{{ end}}{{ with .ReplyTarget}}
- 直接回应对象：{{ctx .}}{{ end}}{{ with .ReplyTo}}
- 发送位置：{{ctx .}}{{ end}}{{ end}}{{ with .PersonInfo}}
## 发件人元信息{{with $.RichContext.PersonName}} · {{ctx .}}{{end}}
{{ctx .}}{{ end}}{{ with .Projects}}
## 关联项目最新进展{{ range .}}
### {{ctx .Name}}{{ with .Summary}}
{{ctx .}}{{ end}}{{ with .Recent}}
近期动态：{{ range .}}
{{ctx .}}{{ end}}{{ end}}{{ end}}{{ end}}{{ with .Tasks}}
## 活跃与近期相关待办（已脱敏）{{ range .}}
- {{ctx .Title}}（{{ctx .State}}）{{with .Detail}}：{{ctx .}}{{end}}{{ end}}{{ end}}{{ with .ExtraHistory}}
## 本会话更早的相关对话（知识库）
{{ctx .}}{{ end}}
</persona-context>{{end}}
