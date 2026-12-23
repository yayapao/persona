批量提交用户选定的答复。每条只填写 option 或 reply 之一，并把 workspace_decision_groups 返回的 ask_id 和 asked_at 原样传入 expected_ask_id 与 expected_asked_at。用户确认后，工具逐条返回处理结果。问题若已过期，请刷新并重新取得用户答复。{{template "shared/mcp_language" .}}

```json
{
  "type": "object",
  "additionalProperties": false,
  "required": ["items"],
  "properties": {
    "items": {
      "type": "array",
      "minItems": 1,
      "maxItems": 50,
      "items": {
        "type": "object",
        "additionalProperties": false,
        "required": ["task_id", "expected_ask_id", "expected_asked_at"],
        "properties": {
          "task_id": {"type": "string"},
          "expected_ask_id": {"type": "string"},
          "expected_asked_at": {"type": "string", "format": "date-time"},
          "option": {"type": "string"},
          "reply": {"type": "string"}
        }
      }
    }
  }
}
```
