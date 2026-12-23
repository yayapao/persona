按用户要求完成一条个人待办。关联的 AI 任务仍有自己的完成状态。{{template "shared/mcp_language" .}}

```json
{
  "type": "object",
  "additionalProperties": false,
  "required": ["id"],
  "properties": {
    "id": {"type": "string", "description": "The personal to-do ID."}
  }
}
```
