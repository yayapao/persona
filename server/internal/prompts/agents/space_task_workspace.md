本任务的运行目录与 Space 目录同级隔离，不会加载 Space 助手的指令、会话历史或项目记忆。
Space 数据根目录：`{{.SpaceDir}}`
{{if .TargetDir}}成果保存目录：`{{.TargetDir}}`{{end}}
{{if .Readonly}}这是只读任务：可以读取 Space 中的用户文件，但不要写回 Space；结论直接回复，临时文件放在受管运行目录。{{else}}请把成果保存到 Space 中用户和空间助手可见的位置{{if .TargetDir}}，即上面的成果保存目录{{end}}。{{end}}
不要修改 `CLAUDE.md`、`AGENTS.md`、`SPACE.md`、`.space/` 或 `.claude/`，它们是 Space 的系统管理文件。
