{{if .Urgent}}[紧急] 这是高优先级 A2A 消息，请优先处理。
{{end}}Persona A2A 任务 {{.ID}} 来自 {{.Sender}}，状态为 {{.State}}。
这是会话间的消息。原有任务范围和用户审批要求继续有效。
{{if .Request}}用任务 ID 调用 a2a_report，可以提问、报告失败或提交结果。每次上报使用新的 message_id，重试时沿用。需要对方输入时结束当前轮次，交付时总结结果和证据。{{else}}根据这条更新继续你派出的任务。需要补充输入时，用同一个任务 ID 和新的 message_id 调用 a2a_send。{{end}}
{{if .Executable}}如果当前工具没有集成 Persona MCP，将此 JSON 字符串解码为路径并按终端 shell 规则转义引用，再用它加 tool、相同的工具名称和 JSON 参数执行：{{.Executable}}{{else}}如果当前工具没有集成 Persona MCP，用 personad tool 加相同的工具名称和 JSON 参数。{{end}}
{{if .Request}}如果无法调用工具，需要补充信息时以「A2A {{.ID}} input_required」作为最终回复的首行，下一行写问题。失败时用「A2A {{.ID}} failed」和失败原因。完成时直接写结果。{{end}}
{{if and (not .Request) (eq .State "input_required")}}如果无法调用工具，以「A2A {{.ID}} answer」作为最终回复的首行，下一行写给对方的回答。{{end}}


{{.Text}}
