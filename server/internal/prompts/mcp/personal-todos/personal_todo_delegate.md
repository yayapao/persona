用户要求把个人待办交给 AI 时，返回关联的任务 ID，需要时创建任务。资料引用及已登记的版次会随任务链接传递。执行工作仍走原有计划和审批流程。{{template "shared/mcp_language" .}}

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
