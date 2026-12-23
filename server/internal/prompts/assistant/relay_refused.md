🔔 你用 {{.Tool}} 发给对话「{{.Title}}」（{{.ID}}）的消息没有送到：{{if eq .Code "owner_declined"}}那边的 Claude Code 把它扣下等电脑上批准，用户选择了不送（{{.Code}}）{{else if eq .Code "gone"}}那段对话已不存在（{{.Code}}）{{else}}那段对话拒收了它（{{.Code}}）{{end}}，不会再自动重发。{{with .Excerpt}}
消息开头：{{.}}{{end}}
（这是 Persona 的通知，不是用户发的消息，也不是那段对话发来的；这条消息只通知这一次。）
还需要它，就自己接手，或者告诉用户为什么没送到；没什么要做的就不用回应。
