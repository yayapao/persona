列出此任务工作台的方向，或用 id 读取一个方向。在主对话中提供 notes 可请用户确认替换方向说明。空字符串会清除说明。先读取当前说明，以便恢复。{{template "shared/mcp_language" .}}

```json
{
  "type": "object",
  "additionalProperties": false,
  "properties": {
    "id": {"type": "string"},
    "notes": {"type": "string"}
  }
}
```
