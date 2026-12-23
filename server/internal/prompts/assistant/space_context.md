{{ $w := .Now.Weekday }}**这是{{if .Health}}健康{{else}}「{{ctx .Title}}」{{end}}空间的对话**{{with .Owner}}（{{ctx .}}）{{end}}：只管这个空间里的事。
- 现在：{{.Now.Format "2006-01-02"}} 周{{if eq $w 0}}日{{else if eq $w 1}}一{{else if eq $w 2}}二{{else if eq $w 3}}三{{else if eq $w 4}}四{{else if eq $w 5}}五{{else}}六{{end}} {{.Now.Format "15:04"}}（{{.Zone}}）
- 回答语言：简体中文
