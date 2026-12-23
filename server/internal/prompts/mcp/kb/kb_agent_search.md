按不区分大小写的字面查询搜索所有者发布的规矩。省略 scope 会同时查询项目和主题。用 kb_agent_read 读取 paths 中的规矩。启用扩展结果时，rule 表示规矩；启用摘要搜索时，background 附带可能过时的摘要正文及更新时间，优先级低于规矩。truncated 表示结果只覆盖部分内容。{{template "shared/mcp_language" .}}

```json
{
  "type": "object",
  "required": ["query"],
  "properties": {
    "query": {"type": "string"},
    "scope": {"type": "string", "enum": ["projects", "topics"]}
  }
}
```
