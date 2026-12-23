查看任务的父项和直接子项。part_of 为空表示该任务没有父项。parent 和 child_items 包含标题、当前阶段等任务摘要。children 按相同顺序列出子任务 ID。{{template "shared/mcp_language" .}}

```json
{
  "type": "object",
  "additionalProperties": false,
  "required": ["task_id"],
  "properties": {
    "task_id": {"type": "string"}
  }
}
```
