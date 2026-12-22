# Persona 私有精简版开发说明

本仓库只维护 Persona Hub/Server、内嵌 Web、官方 App 兼容层，以及当前实际使用的扩展、协议和部署资产。

## 范围与边界

- 主入口是 `server/`；Web 源码在 `web/`，构建后会嵌入 Hub。
- `desktop/` 只保留当前 macOS 私有桌面包的最小运行源码与打包资源；不要恢复已删除的测试面、其他桌面端或 Apple/Claude 客户端。
- `deploy/macos/` 构建、安装、回滚和验证一个只加载 Hub Web 的本地 App；它不能使用或替代 LAL 的 Hub/Server 产物。
- `schema/`、`spec/` 和 `sdk/` 是协议、配置、扩展接口的兼容契约，改动必须保持向后兼容并更新对应验证。
- `native/iphone-bridge/` 是官方 iPhone 兼容层，不要删除或替换为其他设备的实现。
- 备份、恢复、迁移、认证、权限、隐私、hooks/status bridge 属于核心能力。
- 开发 Agent 只保留 Codex。不要再添加 Claude Code、Cursor、Antigravity 等 Agent 的定义、启动器、插件或专用文档。
- 开发规范只写在本文件。根 `README.md` 只保留项目简介、安装和运行入口。
- 不提交真实密钥、token、聊天记录、`~/.persona` 数据、证书或本机配置。测试只能使用合成数据和临时目录。
- `ensureCodexHooks` 会把活动的 Codex homes 中的 `hooks.json` 重写为当前 Node 的 `selfProgram` 路径。LAL/私有构建的启动和所有验证必须无条件把 `HOME`、`PERSONA_HOME`、`CODEX_HOME` 指向新建的临时目录，不能沿用调用者的值；绝不能扫描或改写真实 `~/.persona` 与 `~/.codex`，否则 Codex 已持久信任的 hooks 会因路径变化而失效。

## 构建与运行

依赖：Go 1.27.1 或更新版本、Node.js 22.13 或更新版本、PostgreSQL 18 客户端/服务端工具。首次使用 Web 构建前在 `web/` 安装锁定依赖。

标准本地构建：

```bash
bash deploy/lal/build-isolated.sh
```

构建产物只写入 `build/lal/`，其中包含 `personad`、`persona-node`、`persona-hub`、`persona-manager`、内嵌 Web 资产和校验清单。构建不运行官方 release，也不安装服务。

隔离启动：

```bash
bash deploy/lal/run-isolated.sh
```

该入口强制使用 loopback、独立端口、临时 PostgreSQL，以及临时 `HOME`、`PERSONA_HOME`、`CODEX_HOME`。其中 `CODEX_HOME` 固定为临时 `HOME` 下的 `.codex`，不沿用调用者环境，也不会读取或改写真实 `~/.persona`、`~/.codex` 数据。默认地址为 `http://127.0.0.1:28660`，PostgreSQL 为 `127.0.0.1:28661`；可用 `PERSONA_LAL_PORT`、`PERSONA_LAL_PG_PORT` 改到其他独立端口。

检查当前隔离实例：

```bash
bash deploy/lal/health-check.sh http://127.0.0.1:28660
```

只输出部署计划、不执行部署：

```bash
bash deploy/lal/deploy-dry-run.sh --dry-run
```

清理隔离构建产物：

```bash
bash deploy/lal/clean-isolated.sh
```

LAL 配置在 `.lal.json`。它只允许上述本机隔离入口，不得添加 `releaseCommand`、真实凭据、生产数据目录或线上端口，也不得接管官方 release 流程。

macOS 私有 App 的构建、安装、回滚和验证入口都在 `deploy/macos/`。它只生成 arm64、无 Developer ID 的本机包，固定 bundle ID `com.example.persona.desktop`，不得带更新 feed 或连接 nwverse 上游更新源，自动更新默认关闭。真实 Electron userData 目录固定为 `~/Library/Application Support/persona-desktop`，由桌面包元数据推导；不得通过改名、`app.setName` 或 `app.setPath` 把它迁移到显示名 `Persona`。构建要求干净工作树和显式完整提交；安装默认 dry-run，只有 `--apply` 与仓库外 `--backup-dir` 同时存在时才替换 `/Applications/Persona.app`。安装和回滚只原子切换 App bundle，不得还原或覆盖 Electron profile、Preferences、Codex hooks，也不得触碰 `~/.persona`、服务二进制或 LaunchAgents。

## 验证规则

新功能和缺陷修复默认先用临时文件或临时目录验证。只有稳定、最小、能防止真实回归的测试才可作为永久测试保留。一次性测试、录屏、大快照、生成数据和测试用真实数据不得提交。

测试面固定为两层：

```bash
bash scripts/test/core-regression.sh
bash scripts/test/acceptance.sh
```

核心回归覆盖配置契约、协议/扩展接口、官方 App 兼容、Codex hooks receipt、数据迁移和备份恢复。5 项验收依次覆盖：

1. 干净构建、二进制完整性、Hub 启动、内嵌 Web 和健康检查；在 arm64 macOS 上还运行 `deploy/macos/test-isolated.sh` 验证私有 App 链。
2. 隔离 home 下的 Codex hooks/status 输入边界和核心任务（`personad office`）执行。
3. 全新 PostgreSQL 上的 schema 与迁移。
4. 官方 App 的健康/协议契约及兼容层回归。
5. LAL 使用临时 `HOME`、`PERSONA_HOME`、`CODEX_HOME` 启动、健康检查和 deploy dry-run。

验证必须使用临时数据目录、独立端口和显式隔离的 `HOME`、`PERSONA_HOME`、`CODEX_HOME`。测试脚本不得依赖调用者可能设置的这些变量。不要对 M100-Hub、真实数据库、证书或生产进程执行启动、重启、升级、恢复或切换。

`deploy/macos/test-isolated.sh` 也不得启动已安装 App；真实窗口、单实例、通知、托盘、deep link 和登录启动会在安装阶段改变 LaunchServices 或系统状态，因此由明确的安装后人工验收项覆盖。隔离测试只执行包静态检查、临时 Hub 可达性、临时目录内的安装/回滚和原子交换。

## 实现约定

- 优先复用现有模块、协议和迁移，不增加与需求无关的抽象。
- 修改代码时保持改动贴合目标，不顺手重构无关代码。
- 每次改动先明确验收条件；完成后运行相关核心回归和受影响验收项。
- 不得仅凭 `testdata`、test helper、mock 等文件名批量删除。必须先区分纯测试资产与构建、运行、迁移、协议、备份恢复、安全扫描实际引用的文件；大量删除前必须核对引用并做构建检查。保留核心回归依赖的共享 helper 和必要 fixture。
- `LICENSE`、`THIRD_PARTY_NOTICES.md`、`schema/` 与迁移、协议定义、安全隐私检查不得作为测试或开发工具裁剪掉。
- 自动化输出不能包含凭据。需要调试重要错误时只输出脱敏后的路径和错误类别。
- Git 提交身份使用 `yayapao <luckyyoung666@gmail.com>`。不推送、不合并 `main`、不改写历史、不 force push。
