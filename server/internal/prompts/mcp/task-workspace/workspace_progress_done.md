只在进展汇总的对话里用：结束这次汇总，给下一次留一段简短说明：告诉了主人什么、还在等着看什么。{{template "shared/mcp_language" .}}

```json
{
  "type": "object",
  "additionalProperties": false,
  "required": ["note"],
  "properties": {"note": {"type": "string", "description": "at most 2,000 characters"}}
}
```
