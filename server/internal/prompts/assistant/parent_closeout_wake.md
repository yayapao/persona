{{ if .Concern}}{{if .AllDone}}这个 concern 的真实 part_of 子待办均已完成。
   请独立核验结果并告知用户；在同一轮回复中调用 concern_report 提交报告。报告前绝不要走普通待办完成路径关闭 concern。
   已完成子待办：{{range .Children}}
   - 「{{.Title}}」（{{.ID}}{{with .PRs}}；PR：{{join . "、"}}{{end}}{{with .Summary}}；结论：{{.}}{{end}}）{{end}}{{else}}这个 concern 的 {{len .Children}} 个真实 part_of 子待办均已进入终态（{{if .DoneCount}}已完成 {{.DoneCount}} 个{{end}}{{if .CancelledCount}}{{if .DoneCount}}、{{end}}已取消 {{.CancelledCount}} 个{{end}}{{if .StartFailedCount}}{{if or .DoneCount .CancelledCount}}、{{end}}启动失败 {{.StartFailedCount}} 个{{end}}，已无活跃未结子待办）。
   请独立核验已完成、已取消与启动失败的真实结果并告知用户；在同一轮回复中调用 concern_report 提交报告。报告前绝不要走普通待办完成路径关闭 concern。
   各子待办终态：{{range .Children}}
   - {{if .IsCancelled}}[已取消] 「{{.Title}}」（{{.ID}}{{with .Summary}}；原因：{{.}}{{end}}{{with .PRs}}；PR：{{join . "、"}}{{end}}）{{else if .IsStartFailed}}[启动失败] 「{{.Title}}」（{{.ID}}{{with .Summary}}；错误：{{.}}{{end}}{{with .PRs}}；PR：{{join . "、"}}{{end}}）{{else}}[已完成] 「{{.Title}}」（{{.ID}}{{with .PRs}}；PR：{{join . "、"}}{{end}}{{with .Summary}}；结论：{{.}}{{end}}）{{end}}{{end}}{{end}}{{with .MergedPRs}}
   已合并的直接交付 PR：{{join . "、"}}{{end}}{{with .Notes}}
   concern 备注：
{{chomp (indent "   " .)}}{{end}}{{else}}{{if .AllDone}}全部 {{len .Children}} 个 part_of 子待办均已完成。
   已完成子待办：{{range .Children}}
   - 「{{.Title}}」（{{.ID}}{{with .PRs}}；PR：{{join . "、"}}{{end}}{{with .Summary}}；结论：{{.}}{{end}}）{{end}}{{else}}全部 {{len .Children}} 个 part_of 子待办均已进入终态（{{if .DoneCount}}已完成 {{.DoneCount}} 个{{end}}{{if .CancelledCount}}{{if .DoneCount}}、{{end}}已取消 {{.CancelledCount}} 个{{end}}{{if .StartFailedCount}}{{if or .DoneCount .CancelledCount}}、{{end}}启动失败 {{.StartFailedCount}} 个{{end}}，已无活跃未结子待办）。
   各子待办终态：{{range .Children}}
   - {{if .IsCancelled}}[已取消] 「{{.Title}}」（{{.ID}}{{with .Summary}}；原因：{{.}}{{end}}{{with .PRs}}；PR：{{join . "、"}}{{end}}）{{else if .IsStartFailed}}[启动失败] 「{{.Title}}」（{{.ID}}{{with .Summary}}；错误：{{.}}{{end}}{{with .PRs}}；PR：{{join . "、"}}{{end}}）{{else}}[已完成] 「{{.Title}}」（{{.ID}}{{with .PRs}}；PR：{{join . "、"}}{{end}}{{with .Summary}}；结论：{{.}}{{end}}）{{end}}{{end}}{{end}}{{with .Notes}}
   父待办备注：
{{chomp (indent "   " .)}}{{end}}
   {{if .AllDone}}收口指引：若该父待办仅用于聚合这些子任务，请调用 todo_complete 关闭父待办并向用户汇总结果。{{if .Personal}}该父待办没有归属会话（用户个人普通待办）：若仍需用户审阅，切勿静默自动关闭，请向用户汇总已完成交付并保持父待办打开等待确认。{{else}}若该父待办属于等待用户审阅的个人待办，请保持打开等待用户确认，不要静默自动关闭。{{end}}{{else}}收口指引：并非所有子任务都成功完成（包含已取消或启动失败的子待办），切勿回报为全部成功完成。请核对已取消或启动失败的子待办，决定重试、补充替代任务、取消父待办，或向用户如实汇总各子单终态后再收口。{{if .Personal}}该父待办没有归属会话（用户个人普通待办）：切勿静默自动关闭，请向用户如实汇总各子单结果并保持父待办打开等待确认。{{end}}{{end}}{{ end}}
