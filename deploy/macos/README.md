# macOS 私有 Persona App 链

这一目录维护本机生产替换所需的 arm64 `Persona.app` 构建、安装、回滚和验证链。它与 `deploy/lal/` 不同：LAL 在临时目录构建并启动 Hub/Server，只用于隔离验证，**不能**直接用其中的二进制替换桌面 App；这里生成的 App 是桌面外壳，只加载已安装或隔离测试的 Hub Web，不携带 Hub、`personad`、`persona-node` 或 `persona-link`。

## 固定契约

- bundle ID 始终是 `com.example.persona.desktop`。现有 App 的真实 Electron userData 目录是 `~/Library/Application Support/persona-desktop`，不是显示名对应的 `~/Library/Application Support/Persona`。安装链从随包桌面 `package.json` 的 Electron 应用名推导该目录，不通过改名、`app.setName` 或 `app.setPath` 迁移 profile；这样才能延续现有 Cookie、登录态、偏好和 TCC 权限。
- 包只含 arm64 主程序和 arm64 原生听写/会议转写辅助程序。Apple silicon 必须签名，因此“unsigned 本地包”具体指 ad-hoc 签名、无 Developer ID、无公证；它不是可分发的正式签名包。
- 构建配置只有 `publish: null`，不含 nwverse 更新源，也没有 `app-update.yml`。自动更新默认关闭，只有显式设置 `PERSONA_DESKTOP_ENABLE_UPDATE=1` 才会启用旧控制器，而这个包没有可供它连接的 feed。
- Desktop Bridge 契约版本按 `spec/desktop-bridge.d.ts` 和打包后的 `dist/preload.cjs` 双重核验；当前必须是 v1。

构建机需要 arm64 macOS 15+、Node.js 22.13+、Python 3、Xcode Command Line Tools（`xcrun swiftc`、`vtool`、`codesign`）。仓库中的 `desktop/package-lock.json` 是唯一依赖锁。

## 构建

```bash
bash deploy/macos/build-app.sh \
  --commit "$(git rev-parse HEAD)" \
  --output /absolute/new/output
```

构建入口拒绝 dirty 工作树、与显式 `--commit` 不同的 HEAD、仓库内非 `build/` 输出和已有输出目录。它强制使用临时 `HOME`、`PERSONA_HOME`、`CODEX_HOME` 和 npm cache，然后执行：

1. 仓库源码隐私扫描、`npm ci`、桌面 typecheck 与编译；
2. arm64 electron-builder 打包，再核验 bundle ID、版本、plist、主程序和辅助程序架构、macOS 15.0 目标、ad-hoc 签名、Bridge v1、无更新 feed及桌面能力接线；
3. 先逐个比对 `app.asar` 中全部会被加载的第一方运行时文件（排除类型声明 `.d.ts`）与刚编译出的文件，确认打包没有夹带或替换；再对第一方 `dist/`、桌面 `package.json` 和 unpacked 原生辅助程序运行现有隔离隐私扫描。固定版本的 Electron/Chromium 与 npm 上游文件不混入第一方隐私扫描，避免把其许可证、语言 pak 和示例邮箱/私网地址误判为个人数据；这些上游文件仍由锁文件、包内文件集、签名和清单约束；
4. 生成 `Persona.app`、`Persona-<version>-mac-arm64.zip`、`manifest.json`、`Persona.app.sha256` 和标准 `SHA256SUMS`；
5. 解包 ZIP 到临时目录，重新校验 App，并对解包前后的文件树摘要做比对。

`manifest.json` 记录完整提交、提交时间、固定 bundle ID、Electron userData 目录名、版本、架构、ad-hoc/未公证状态、无需更新 feed 的策略、Bridge 版本和 App/归档 SHA-256。打包检查会确认包内应用名仍与 `desktop/package.json` 推导值一致。清单不记录构建机 home 或仓库绝对路径。

## 验证

纯包检查：

```bash
bash deploy/macos/verify.sh --static --app /path/to/Persona.app
```

连同 Hub 健康探测的完整检查：

```bash
bash deploy/macos/verify.sh \
  --app /path/to/Persona.app \
  --hub-url http://127.0.0.1:28660
```

`--hub-url` 会探测该地址（保留路径前缀）下的 `/healthz`，不读取凭据。`--report <file>` 写出不带头像、Cookie、token 或绝对 home 路径的 JSON 结果；`profile` 字段明确给出推导出的 userData 目录名、实际路径类型和模式，因此缺失 `persona-desktop` 会显示为 `missing`，不会伪装成存在。`--backup-dir` 还会核验备份清单、userData 元数据以及备份内 App/profile/Preferences/hooks 的完整摘要，错误目录名或不完整 profile 备份会被拒绝。

自动检查已经覆盖包结构、签名、版本、userData/bundle 兼容、Hub 可达、Bridge v1，以及窗口、单实例、通知、托盘、deep link、登录启动的打包接线。真实的窗口外观、通知点击、托盘、协议投递和登录后启动依赖系统状态，安装后必须按报告的 `manualAcceptance` 清单逐项确认：

1. 启动后主窗口加载 Hub，原登录态和偏好仍存在。
2. 关闭窗口后托盘仍在，可从托盘重新打开并退出。
3. Hub 测试通知可显示，点击后进入对应路由。
4. `persona://open/...` 会把路由交给现有窗口。
5. 再次启动不会留下第二个主进程或第二份窗口。
6. “登录时启动”开关退出重登后仍保持，且没有覆盖原偏好文件。

隔离测试不会启动已安装 App，因为启动会注册 LaunchServices/deep link 并触碰托盘或登录项，不属于本阶段的隔离范围。

## 安装：默认只预检

```bash
bash deploy/macos/install.sh \
  --package /absolute/build/output \
  --backup-dir /absolute/outside/backup
```

上面的命令只打印目标、备份路径、数据是否在运行和将执行的步骤，不创建备份、不退出进程、不替换 App。真正执行必须同时给 `--apply`：

```bash
bash deploy/macos/install.sh \
  --package /absolute/build/output \
  --backup-dir /absolute/outside/backup \
  --apply
```

约束和执行顺序：

- `--package` 必须先通过 manifest、SHA-256 和包内校验；目标必须是现有的 `Persona.app` 且 bundle ID 相同。
- dry-run 与 apply 都会先检查推导出的 `~/Library/Application Support/persona-desktop`。它必须是已存在的真实目录；缺失、文件或符号链接会在退出 App 或写备份前明确失败。`~/Library/Application Support/Persona` 只属于历史误写，不会被当作替代目录或已备份数据。
- `--backup-dir` 必须是绝对路径，真实路径不能位于仓库、目标 App、Electron profile 或 `CODEX_HOME` 内；已有目录只能为空。
- 若目标 App 正在运行，先用 AppleScript 请求正常退出并等待最多 20 秒；拒绝退出或超时不会继续替换。
- 备份完整写入并校验后才换包。`persona-desktop` profile 必须存在，备份布局为 `app/Persona.app`、`profile/persona-desktop`、`preferences/com.example.persona.desktop.plist`、`hooks/hooks.json` 和 `backup.json`。退出 App 后会再次检查 profile，再以类型、模式、完整文件树摘要和清单中的 `userDataDirectory` 元数据校验备份；不会把缺失目录记成成功备份。Preferences 与 hooks 可以不存在，并会以确定性的 `missing` 摘要记录；hooks 快照只对应 `$CODEX_HOME/hooks.json`（默认 `~/.codex/hooks.json`）。
- 备份存放真实个人数据，目录权限从 `umask 077` 开始；不要提交到仓库、发给他人或放进云端同步目录。
- 替换使用 macOS `renameatx_np(RENAME_SWAP)` 在同一文件系统上原子交换 staging App 与 `Persona.app`。交换后再次验证；任何失败都会原子换回旧 App。成功后才删除 App 的旧 staging 副本，备份保留。
- 安装只读原 profile、Preferences 和 hooks 来制作备份，自己不写入或还原这些数据。它不触碰 `~/.persona`、`persona-node`/`persona-link` 二进制、LaunchAgents 或 M100，也从不停止后台服务；安装完成后 App 保持关闭，由操作者决定何时启动。

实际运营时可显式传入 `--applications-dir /Applications`；参数默认已是该路径。不存在旧 App 时不支持“首次安装”，因为这个入口只承担生产替换。

## 回滚：只恢复 App，不覆盖新数据

回滚也默认预检：

```bash
bash deploy/macos/rollback.sh \
  --backup-dir /absolute/outside/backup
```

确认计划后执行：

```bash
bash deploy/macos/rollback.sh \
  --backup-dir /absolute/outside/backup \
  --apply
```

回滚先核验备份中的 `profile/persona-desktop`、App 摘要和签名，再检查当前真实 `~/Library/Application Support/persona-desktop` 并正常退出当前 App；随后把备份 App 复制到同卷 staging 并再次核验，用同一个原子交换恢复旧 App。切换后产生的 profile、Preferences、hooks 文件保持原位；回滚前后会对当前正确路径做内容/模式摘要比较，任何变化都会让验证失败并自动换回当前 App。当前预期 profile 缺失时回滚会明确失败，不会声称受保护数据已验证。`backup/rollback-verification.json` 记录结果。

备份中的 profile、Preferences 和 hooks 只用于审计与人工恢复，回滚命令不会自动回写它们，从而避免覆盖切换后新增数据。人工恢复必须在退出 App 后单独进行，并明确选择 `profile/persona-desktop`；不要把备份内容回填到错误的历史 `Persona` 目录。备份包含个人数据，不应提交、共享或放入云同步目录。

## 隔离测试

```bash
bash deploy/macos/test-isolated.sh
```

测试要求干净的已提交工作树，并强制把 `HOME`、`PERSONA_HOME`、`CODEX_HOME`、输出、备份、Hub 和临时目录放在新的系统临时目录下。它在隔离 home 中建立正确的 `Application Support/persona-desktop` profile 和错误 `Application Support/Persona` 诱饵，覆盖缺失 profile 拒绝、dry-run/apply/回滚/状态/验证的目录选择、完整备份、错误目录拒绝以及切换后数据不回写；同时仍执行构建、隐私/打包检查、静态验证、临时 Hub 可达探测和失败自动恢复。测试不会启动真实 App，不会读取或改动真实用户目录、服务、LaunchAgents 或 M100。`scripts/test/acceptance.sh` 在 arm64 macOS 上调用这个入口。
