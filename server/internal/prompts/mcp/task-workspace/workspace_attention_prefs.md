读取常规任务通知的汇总时间窗口。提供 digest_window_minutes 可请用户确认修改。设为 0 可关闭汇总。先读取当前值，以便恢复。{{template "shared/mcp_language" .}}

```json
{
  "type": "object",
  "additionalProperties": false,
  "properties": {
    "digest_window_minutes": {"type": "integer", "enum": [0, 30, 60, 120]}
  }
}
```
