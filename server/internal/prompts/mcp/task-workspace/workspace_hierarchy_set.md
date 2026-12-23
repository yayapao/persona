在用户明确要求时移动任务。在 part_of 中填写新父项的 ID，填写空字符串可解除父子关系。任务的前置依赖会保留。{{template "shared/mcp_language" .}}

```json
{
  "type": "object",
  "additionalProperties": false,
  "required": ["task_id", "part_of"],
  "properties": {
    "task_id": {"type": "string"},
    "part_of": {"type": "string"}
  }
}
```
