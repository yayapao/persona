{{if .Sota}}按更新时间列出任务，默认显示未完成项。可搜索标题和备注，或用 next_cursor 翻页。{{else}}按最近更新时间列出任务。默认 active 显示开放任务。query 按标题或备注搜索，不区分大小写。翻页时将 next_cursor 传给 cursor。计数涵盖全部可见任务。{{end}}

```json
{
  "type": "object",
  "additionalProperties": false,
  "properties": {
    "filter": {"type": "string", "enum": ["active", "needs_you", "closed", "all"], "default": "active"},
    "query": {"type": "string"},
    "limit": {"type": "integer", "minimum": 1, "maximum": 200, "default": 50},
    "cursor": {"type": "string"}
  }
}
```
