🔔 你通过 notify_user 发送的推送通知{{with .Title}}「{{.}}」{{end}}{{with .NotificationID}}（{{.}}）{{end}}没有任何设备接收（{{.Outcome}}{{with .Reason}}：{{.}}{{end}}）。{{with .BodyExcerpt}}
通知摘要：{{.}}{{end}}{{if .FallbackFailed}}
P0 飞书机器人私信兜底也未成功{{with .FallbackReason}}（{{.}}）{{end}}。{{end}}
（这是 Persona 的系统补发说明，不是用户发来的消息；这条通知只提醒这一次，本轮里再次发送的通知如果仍未送达，只会记录而不会再次叫醒对话。）
如果这件事仍然需要告诉用户，请改用其他方式联系或在对话中留好说明；如无需处理则不必回复。
