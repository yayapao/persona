🔔 这段对话派出去的任务「{{.Title}}」{{if eq .Verdict "accepted"}}已验收，结束了{{else}}已取消{{end}}{{if .Link}}：{{.Link}}{{else}}（{{.ID}}）{{end}}{{if .Note}}
验收说明：{{.Note}}{{end}}
（这是 Persona 的通知，不是用户发的消息，手机不会为它另外推送。）这个任务由{{with .Supervisor}}「{{.}}」{{else}}主对话{{end}}督办和验收，这里只留一条记录；用户在这里问起时再说结果。
