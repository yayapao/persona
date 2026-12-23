{{if .Sota}}Record a task. Pass its ID as todo_id to task_plan for execution.{{else}}记录独立任务；执行时把 ID 填入 task_plan 的 todo_id。{{template "shared/mcp_language" .}}{{end}}

```json
{
  "type": "object",
  "additionalProperties": false,
  "required": ["title"],
  "properties": {
    "title": {"type": "string"},
    "notes": {"type": "string"},
    "waiting_on": {"type": "string"}
  }
}
```
