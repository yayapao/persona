读取之后的任务所用的命名规则和独立工作区偏好。提供 edit 可请用户确认修改。省略某条规则会保留它，设为 null 会恢复该条规则的默认值。先读取当前配置，以便恢复。{{template "shared/mcp_language" .}}

```json
{
  "type": "object",
  "additionalProperties": false,
  "properties": {
    "edit": {
      "type": "object",
      "additionalProperties": false,
      "properties": {
        "workspace_rules": {
          "type": ["object", "null"],
          "additionalProperties": false,
          "properties": {
            "base_directory": {"type": ["string", "null"]},
            "task_directory_template": {"type": ["string", "null"]},
            "branch_template": {"type": ["string", "null"]}
          }
        },
        "task_workspace_preference": {"type": "string", "enum": ["prefer-existing", "prefer-new"]}
      }
    }
  }
}
```
