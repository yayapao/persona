读取 task_id 的生命周期事件并沿已记录的原因向上追溯。每条边将原因连接到引用它的任务事件。truncated 表示追踪已达到深度上限。{{template "shared/mcp_language" .}}

```json
{
  "type": "object",
  "additionalProperties": false,
  "required": ["task_id"],
  "properties": {"task_id": {"type": "string"}}
}
```
