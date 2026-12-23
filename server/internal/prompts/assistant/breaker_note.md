{{ if eq .Kind "auth"}}后台督办触发工具权限拒绝（assistant_denied: {{.Tool}}），已暂停后台重试并转交主对话处理。{{else}}后台督办在 all_stopped 信号上连续 {{.Rounds}} 轮无进展（{{.Reason}}），已熔断暂停重试并转交主对话处理。{{ end }}
