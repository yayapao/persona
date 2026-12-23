读取任务的决策记录，或用 question 和 choice 记录已观察到的结果。用户对待处理决策的答复请用 task_decided。{{template "shared/mcp_language" .}}

```json
{
  "type": "object",
  "additionalProperties": false,
  "required": ["id", "action"],
  "properties": {
    "id": {"type": "string"},
    "action": {"type": "string", "enum": ["list", "record"]},
    "all": {"type": "boolean", "description": "Include superseded decisions when listing."},
    "question": {"type": "string"},
    "choice": {"type": "string"},
    "reason": {"type": "string"}
  }
}
```
