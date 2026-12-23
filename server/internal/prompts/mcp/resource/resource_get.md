读取本会话持有或加入的租约；等待时不要重新提交。

```json
{
  "type": "object",
  "properties": {
    "resource": {
      "type": "string"
    },
    "lease_id": {
      "type": "string"
    }
  },
  "required": [
    "resource",
    "lease_id"
  ]
}
```
