{{if .Described}}类型：{{.Described}}
{{else if eq .Source "github"}}{{template "inbox/kinds/github" .}}
{{else if eq .Source "imessage"}}{{template "inbox/kinds/imessage" .}}
{{else if eq .Source "larkcli"}}{{template "inbox/kinds/larkcli" .}}
{{else if eq .Kind "dm"}}类型：飞书私聊
{{else if eq .Kind "mention"}}{{if and .AtAll (not .AtMe)}}类型：飞书群里 @ 所有人的消息（没有单独 @ 用户）{{else}}类型：飞书群里 @ 了用户；以带「（@了我）」标记的消息为准，没有标记的新消息不是在 @ 用户{{end}}
{{else if eq .Kind "group"}}类型：飞书群的新消息（没有 @ 用户）
{{else if eq .Kind "bot"}}类型：飞书机器人 / 应用发来的消息
{{else if eq .Kind "doc"}}{{if eq .DocNotice "mention"}}类型：飞书云文档里有人 @ 了用户本人（表格、多维表格里可能要用户跟进某一行、改状态）{{ else if eq .DocNotice "reply"}}类型：用户参与过的飞书云文档评论串里有了新回复。这不代表 @ 了用户：正文里 @ 的名字是别人；只有明确在问用户、要用户回应或改东西时才需要用户，否则知悉即可{{ else if eq .DocNotice "comment"}}类型：用户的（或关注的）飞书云文档里有了新评论，没有 @ 用户；多数知悉即可，评论明确要用户处理时才需要用户{{ else if eq .DocNotice "share"}}类型：有人把飞书云文档分享给了用户；知悉即可，除非附言明确要用户看或处理{{else}}类型：飞书云文档通知（不确定是否 @ 了用户本人，不要预设是在找用户；按正文判断）{{end}}
{{else if eq .Kind "moment"}}类型：公司圈（飞书 Moments，公司内的公开动态，类似朋友圈）里有人评论了用户的帖子、回复了用户的评论或 @ 了用户；多数是闲聊和捧场，有人在问用户问题、要用户回应时才需要用户
{{else if eq .Kind "mail"}}{{if .MailDirect}}类型：邮件（直接发给用户）
{{else}}类型：邮件（抄送、群发或邮件列表）
{{end}}{{end}}{{if .Latest}}本次新消息：{{ctx .Latest}}

会话上下文（含较早消息）：
{{end}}{{ctx .Context}}
