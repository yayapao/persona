# Persona 私有精简版

Persona 是运行在个人服务器上的任务与 Agent Hub。本仓库保留 Hub/Server、内嵌 Web、官方 App 兼容层、当前实际使用的扩展模块、协议与迁移能力，面向 Codex 开发和执行链维护。

## 安装依赖

需要 Go 1.27.1 或更新版本、Node.js 22.13 或更新版本，以及 PostgreSQL 18 客户端/服务端工具。

```bash
cd web
npm ci
cd ..
```

## 构建

```bash
bash deploy/lal/build-isolated.sh
```

产物写入 `build/lal/`，包括服务端二进制、内嵌 Web 和校验清单；不会安装后台服务或执行 release。

## macOS 私有 App

LAL 产物是隔离验证用的 Hub/Server 组合，不能直接替换 macOS `Persona.app`。Persona App 是只加载 Hub Web 的桌面外壳；其 arm64 本地包由独立入口从干净、明确的提交构建：

```bash
bash deploy/macos/build-app.sh --commit "$(git rev-parse HEAD)" \
  --output /absolute/new/output
```

安装默认只做预检；只有同时传入 `--apply` 和仓库外的 `--backup-dir` 才会先正常退出 App、完成并核验备份，再原子替换。回滚只恢复旧 App，不回写切换后新增的用户数据。完整边界、备份内容和人工验收项见 [deploy/macos/README.md](deploy/macos/README.md)。

## 隔离运行

```bash
bash deploy/lal/run-isolated.sh
```

启动后访问 `http://127.0.0.1:28660`。该入口只使用 loopback、独立端口和临时数据，每次启动都会把 `HOME`、`PERSONA_HOME`、`CODEX_HOME` 指向新的临时目录，不会读取或改动真实 `~/.persona`、`~/.codex`。按 `Ctrl-C` 退出并清理临时数据。

健康检查：

```bash
bash deploy/lal/health-check.sh http://127.0.0.1:28660
```

查看部署计划（不执行部署）：

```bash
bash deploy/lal/deploy-dry-run.sh --dry-run
```

## 验证

```bash
bash scripts/test/core-regression.sh
bash scripts/test/acceptance.sh
```

开发约束、目录说明和测试规则见 [AGENTS.md](AGENTS.md)。

## 许可

项目采用 [MIT License](LICENSE)；第三方许可见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
