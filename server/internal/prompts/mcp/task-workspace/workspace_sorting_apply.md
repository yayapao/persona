处理这批里的条目，每条写一句理由（用主人的语言）。可以自己定的：not_task、attach（task 填 t… 或 new:<条目>）、keep（以前自动建的任务）。只有主人在这段对话的 ask_user 卡上答过才能做的（question 填你问的那句原话）：create（title；with 把别的条目并进这件任务）和 close。asked 标记你已经问了主人的条目。每条单独返回结果；主人可以在卡片上撤销。{{template "shared/mcp_language" .}}

```json
{
  "type": "object",
  "additionalProperties": false,
  "required": ["items"],
  "properties": {
    "items": {
      "type": "array",
      "minItems": 1,
      "maxItems": 30,
      "items": {
        "type": "object",
        "additionalProperties": false,
        "required": ["item", "do"],
        "properties": {
          "item": {"type": "string"},
          "do": {"type": "string", "enum": ["attach", "not_task", "keep", "create", "close", "asked"]},
          "task": {"type": "string"},
          "title": {"type": "string"},
          "with": {"type": "array", "items": {"type": "string"}},
          "question": {"type": "string"},
          "why": {"type": "string", "maxLength": 300}
        }
      }
    }
  }
}
```
