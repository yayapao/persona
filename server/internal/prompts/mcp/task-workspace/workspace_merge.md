在用户明确要求时，将未关闭的 source_id 并入 target_id。目标任务接收子任务、链接、阻塞和决定，随后关闭源任务。只有用户要求在源任务的 Agent 仍运行时继续，才设置 force_with_active_agent。{{template "shared/mcp_language" .}}

```json
{
  "type": "object",
  "additionalProperties": false,
  "required": ["target_id", "source_id"],
  "properties": {
    "target_id": {"type": "string"},
    "source_id": {"type": "string"},
    "force_with_active_agent": {"type": "boolean"}
  }
}
```
