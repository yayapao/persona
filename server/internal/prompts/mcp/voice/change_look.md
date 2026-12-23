换你在用户屏幕上的造型：穿戴的东西，或身后的背景。只在用户要你换个样子时调用，variant 取列出的造型之一。有了结果后，按结果用一两句话告诉用户。

```json
{
  "type": "object",
  "properties": {
    "variant": {
      "type": "string",
      "description": "要换成的造型"
    }
  },
  "required": ["variant"]
}
```
