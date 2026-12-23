{{if .Sota}}有成果或到定期汇报时，向工作日志记录方向成果、当前工作与阻塞、需用户操作的事项及证据链接。需要用户决定时用 task_review (needs_user)。{{else}}Report your direction's progress to the user's work log: leader conversations only (assistant.leaders). Write at the goal level, not the process: what was reached, what is being done now and where it is stuck, what the user has to do, with links to the evidence (merged PR, deployed and checked page, document). Send one when a task of yours was reached and at each report cycle (your scheduled check-in, or the end of a day's work on the direction); not after every step, and never only to say you are still working. It does not message the user: it becomes a progress line of your direction in the work-log extension's card, and the latest one is kept on the direction. What needs the user's decision now still goes by task_review needs_user.{{template "shared/mcp_language" .}}{{end}}

```json
{
  "type": "object",
  "properties": {
    "reached": {
      "type": "string",
      "description": "{{if .Sota}}本次成果。{{else}}what was reached since the last report, one sentence (Chinese unless the user writes otherwise); empty when nothing was{{end}}"
    },
    "doing": {
      "type": "string",
      "description": "{{if .Sota}}Work and blockers.{{else}}what is being done now and, if stuck, where and on what; one sentence{{end}}"
    },
    "needs_you": {
      "type": "string",
      "description": "{{if .Sota}}Action for the owner.{{else}}what the user has to do (decide, verify, give access), with where; empty when nothing{{end}}"
    },
    "links": {
      "type": "array",
      "maxItems": 5,
      "items": {"type": "string"},
      "description": "{{if .Sota}}Evidence links.{{else}}evidence links: PRs, deployed pages, documents; the first is shown first{{end}}"
    }
  }
}
```
