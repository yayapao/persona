仅使用用户已确认的沟通授权。列出自己的有效授权、发消息或读取授权后的新消息。不能用于花钱、删除或审批。范围被拒绝后不能换工具绕过。

```json
{"type":"object","properties":{"action":{"type":"string","enum":["list","send","read"]},"authorization_id":{"type":"string"},"target":{"type":"string"},"text":{"type":"string"},"idempotency_key":{"type":"string"},"mentions":{"type":"array","items":{"type":"object","properties":{"user_id":{"type":"string"},"name":{"type":"string"}},"required":["user_id","name"],"additionalProperties":false}}},"required":["action"],"additionalProperties":false}
```
