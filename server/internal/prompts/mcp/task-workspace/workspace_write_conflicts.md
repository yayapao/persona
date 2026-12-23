查看同一仓库中未关闭任务的声明写入范围和已变更文件的重叠情况。提供 task_id 可只查看涉及该任务的冲突。{{template "shared/mcp_language" .}}

```json
{
  "type": "object",
  "additionalProperties": false,
  "properties": {
    "task_id": {"type": "string"}
  }
}
```
