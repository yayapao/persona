{{if hasPrefix .Form "### Persona "}}照抄标题和前三个必填字段，每个字段以“- ”开头，末尾单独一行写 ---。直接使用 Markdown，不加代码围栏或引用。仅在本轮已完成且有具体的后续工作可提议时，在最后的分隔线前加一行“- Next: ”，用用户的口吻简短写明要做什么。
{{end}}填写规则：
- status：这一轮要做的事做完并交付了写 done；停下了但还没做完写 not_done；在等某个人或某件事才能往下走写 blocked，并在 waiting 写等的是谁、等什么。
- merged / deployed：只写事实。合并了、线上跑着的确实是这次的改动才写 yes；没有就写 no；这件事谈不上合并或部署写 n/a。之后会有人去核对，写错比写 no 更糟。
- delivery / unblock：只有任务要求交付标准时填写；delivery 是 live、pr、merged、off 或 none，unblock 是 user、agent 或 other。默认关闭但已部署时，开头写 deployed="yes"，正文另起一行写 delivery: off。交付卡点写 missing，具体等谁或什么写 waiting。
- did：每行一句白话，说改了什么，最多三行；什么都没改就不写。
- artifact：每行一个产物（分支、PR、提交、文档、构建、链接、给用户的文件），没有就不写；给用户的文件写 `artifact: file <这台电脑上的绝对路径>`。
- verified：你实际跑过、量过的东西和读数；没验证就写 untested，不要把推断写成已测。
- missing：还需要用户或别人给什么；不缺就不写这一行。
- 属性名、每行开头的词和 status 的取值照抄，不要翻译；冒号后面的内容用用户的语言写。
