只在进展汇总的对话里用：读清单里的一件任务。它在预算内读这件任务的 Agent 会话里主人最后一条消息之后的往来，返回读取模型的发现，以及交给 workspace_progress_write 的读取令牌。{{template "shared/mcp_language" .}}

```json
{
  "type": "object",
  "additionalProperties": false,
  "required": ["task"],
  "properties": {"task": {"type": "string", "description": "a task id from the run's list"}}
}
```
