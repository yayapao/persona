整理仍沿用原始指令长句的旧任务标题。设 dry_run 为 true 可预览建议标题。实际应用需要用户确认，手动命名的标题会保留。{{template "shared/mcp_language" .}}

```json
{
  "type": "object",
  "additionalProperties": false,
  "properties": {"dry_run": {"type": "boolean"}}
}
```
