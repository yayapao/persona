这是仪表盘「{{.Title}}」（ID：`{{.PageID}}`）的定时刷新。
{{if .Display}}- 检查问题：{{.Question}}
- 展示形式：{{.Display}}{{if .Unit}}（单位：{{.Unit}}）{{end}}{{if .Columns}}（列：{{join .Columns "、"}}）{{end}}
- 请用 `page` 工具的 `action: "patch"`（`id: "{{.PageID}}"`）写入 `reading`：{{if or (eq .Display "number") (eq .Display "trend")}}`{"value": <数字>}`{{else if eq .Display "status"}}`{"status": "ok"|"warning"|"problem", "text": "<可选简短说明>"}`{{else if eq .Display "table"}}`{"rows": [[<单元格>, ...], ...]}`（0–20 行，每行 {{len .Columns}} 列）{{end}}。可选传 `alert_text`（最多 120 字，触发提醒时附带）和 `note`。
- 如需查看当前页面，调用 `page` 的 `action: "get"`（`id: "{{.PageID}}"`）。提醒由 Persona 按规则决定，不要推送通知或发进收件箱。{{else}}- 查看当前页面请用 `page` 的 `action: "get"`（`id: "{{.PageID}}"`），更新已有组件数据请用 `action: "patch"`（`id: "{{.PageID}}"`，`items`）。
- 不要推送通知或发进收件箱。{{end}}{{if .ItemTypes}}
- 用 `page` 的 `action: "patch"` 更新 `items` 时，仅允许以下 `key` 与 `type` 组合。`{{.ItemTypes}}`{{end}}
