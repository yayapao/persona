{{with .Background}}

<persona-context kind="context" title="起草回复的内部背景（仅供核对事实、分工和口吻，严禁外泄不适合对方知道的私密信息）">{{ if or .Now .ReplyTarget .ReplyTo}}
## 当前回复目标{{ with .Now}}
- 最新消息时间：{{ctx .}}{{ end}}{{ with .ReplyTarget}}
- 要直接回应：{{ctx .}}{{ end}}{{ with .ReplyTo}}
- 发送位置：{{ctx .}}{{ end}}{{ end}}{{ with .PersonInfo}}
## 对方信息{{with $.Background.PersonName}} · {{ctx .}}{{end}}
{{ctx .}}{{ end}}{{ with .ChatSummary}}
## 会话档案{{with $.Background.ChatName}} · {{ctx .}}{{end}}
{{ctx .}}{{ end}}{{ with .Projects}}
## 相关项目进展{{ range .}}
### {{ctx .Name}}{{ with .Summary}}
{{ctx .}}{{ end}}{{ with .Recent}}
近期动态：{{ range .}}
{{ctx .}}{{ end}}{{ end}}{{ end}}{{ end}}{{ with .Tasks}}
## 进行中与近期任务{{ range .}}
- {{ctx .Title}}（{{ctx .State}}）{{with .Detail}}：{{ctx .}}{{end}}{{ end}}{{ end}}{{ with .ExtraHistory}}
## 本会话更早的相关记录（知识库）
{{ctx .}}{{ end}}{{ with .OwnerStyle}}
## 用户在本会话的历史回复样本（仅参考口吻、长短和称呼，不要复用旧内容）{{ range .}}
- {{ctx .}}{{ end}}{{ end}}
</persona-context>{{end}}
