在用户确认后批量调整任务的父任务或方向。请指定 part_of 或 direction_id，空字符串表示清除，省略则保留原值。include_children 将方向变更应用到后代任务。仅当用户希望把督办移交给目标方向时使用 transfer_supervision。{{template "shared/mcp_language" .}}

```json
{
  "type": "object",
  "additionalProperties": false,
  "required": ["ids"],
  "properties": {
    "ids": {"type": "array", "items": {"type": "string"}, "minItems": 1, "maxItems": 100},
    "part_of": {"type": "string"},
    "direction_id": {"type": "string"},
    "include_children": {"type": "boolean"},
    "transfer_supervision": {"type": "boolean"}
  }
}
```
