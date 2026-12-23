按路径读取所有者发布的项目或主题工作规矩。规矩优先于任务说明，低于所有者的明确决定和授权。不确定时，先停下来询问。{{template "shared/mcp_language" .}}

```json
{
  "type": "object",
  "required": ["path"],
  "properties": {
    "path": {"type": "string"}
  }
}
```
