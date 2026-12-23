将后续轮次的结果回贴到原频道消息。请照抄原请求中 channel_reply 的 anchor。多个目标共享会话时必须提供该值。重试时请复用相同的 anchor 和 ref。{{template "shared/mcp_language" .}}

```json
{
  "type": "object",
  "additionalProperties": false,
  "required": ["text"],
  "properties": {
    "text": {"type": "string", "minLength": 1},
    "anchor": {"type": "string", "minLength": 1},
    "ref": {"type": "string", "minLength": 1}
  }
}
```
