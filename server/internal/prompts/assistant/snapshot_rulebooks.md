{{range $i, $b := .Books}}{{if $i}}
{{end}}- 规矩集 {{.Slug}}（主人在对话之外为这个方向维护的规矩，照着做）：{{range .Lines}}
  {{ctx .}}{{end}}{{if .Omitted}}
  （为控制篇幅省略了 {{.Omitted}} 条较低优先级的规矩，需要时用 rulebook_read 读全文）{{end}}{{end}}
