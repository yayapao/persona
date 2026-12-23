在用户明确要求时，将未关闭的根任务拆成子任务。用从零开始的 after_indices 指向本批前置子任务，用 after 指定已有的同级前置任务。copy_repo_links 将源任务的链接复制为引用。move_blocker_ids 将源任务仍生效的阻塞移给该子任务。{{template "shared/mcp_language" .}}

```json
{
  "type": "object",
  "additionalProperties": false,
  "required": ["id", "children"],
  "properties": {
    "id": {"type": "string"},
    "children": {
      "type": "array",
      "minItems": 1,
      "maxItems": 20,
      "items": {
        "type": "object",
        "additionalProperties": false,
        "required": ["title"],
        "properties": {
          "title": {"type": "string"},
          "notes": {"type": "string"},
          "priority": {"type": "string", "enum": ["high", "normal", "low"]},
          "after_indices": {"type": "array", "items": {"type": "integer", "minimum": 0}},
          "after": {"type": "array", "items": {"type": "string"}},
          "move_blocker_ids": {"type": "array", "items": {"type": "string"}},
          "copy_repo_links": {"type": "boolean"}
        }
      }
    }
  }
}
```
