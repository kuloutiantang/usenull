<!--TEMPLATE-ONLY-START-->
# 模板说明（本段不会写入生成结果）

本文件是 `use-all` / `use-null` 使用的**环境说明模板**，不是最终文档。
执行 `use-all` 或 `use-null` 时，脚本会检测当前机器环境，替换下列占位符后写入项目根 `AGENTS.环境.md`。

占位符规则：

- `{{KEY}}`：替换为检测值；未检测到或为空时输出「（未检测到）」
- `{{#if KEY}}…{{/if}}`：KEY 为真时保留块内容
- `{{#unless KEY}}…{{/unless}}`：KEY 为假时保留块内容
- 条件块**不支持嵌套**，需要组合条件时请在 `lib/EnvDoc.ps1` 中预先算出独立的事实键
- 文件顶部的模板说明块（HTML 注释）会在渲染时整段剥离，不进入生成结果

维护约定：

- 这里的文字会被分发到各项目，避免写入仅本机成立的路径、版本号、用户名
- 需要新增检测项时，在 `lib/EnvDoc.ps1` 的 `Get-EnvFacts` 中补充事实键，再在本文引用
- `use-all` 与 `use-null` 共用同一模板与同一份 `lib/EnvDoc.ps1`
<!--TEMPLATE-ONLY-END-->
# 开发环境说明

> 本文件由 `{{TOOL_NAME}}` v{{TOOL_VERSION}} 执行时**自动检测并生成**，记录执行当时本机的实际环境。
> 换机器、升级软件或调整系统设置后，重新执行一次 `use-all` / `use-null` 即可刷新，无需手工维护。

## 操作系统

- 本机操作系统：**{{OS_DISPLAY_NAME}}**，{{OS_ARCH}}
  - 版本号：`{{OS_VERSION}}`{{#if OS_RELEASE}}（`{{OS_RELEASE}}`）{{/if}}
  - 系统类型：`{{OS_TYPE}}`
{{#if HAS_MEMORY}}
- 物理内存：**{{MEMORY_SUMMARY}}**
{{/if}}
{{#if HAS_GPU}}
- 显卡与显存：
{{GPU_SUMMARY}}
{{/if}}
{{#if IS_WIN11}}
- 当前为 **Windows 11**：Windows Terminal、`tar`、`curl` 等通常随系统可用，PowerShell 7 需另行安装
{{/if}}
{{#if IS_WIN10}}
- 当前为 **Windows 10**：不同小版本能力差异较大（Windows Terminal 需 1903+（Build 18362+），`tar` / `curl` 需 1803+）
{{/if}}
{{#if IS_LEGACY_WINDOWS}}
- 当前为 **旧版 Windows（Windows 7 / 8 / 8.1）**，使用时注意：
  - 本工具要求 **PowerShell 5.1+**；系统自带版本过低时，请先安装 **WMF 5.1**
  - 默认没有 Windows Terminal、`tar`、`curl` 等较新组件，以「工具链快照」一节的实际检测结果为准
  - 系统已不再接收安全更新，仅在确有必要时使用
{{/if}}
{{#if IS_WINDOWS_SERVER}}
- 当前为 **Windows Server**：命令与桌面版基本一致，但可能未安装部分桌面组件
  - 以「工具链快照」一节的实际检测结果为准
{{/if}}

## 字符编码（系统级）

- 系统活动代码页（ACP）：**{{ACP}}（{{ACP_NAME}}）**
- OEM 代码页（OEMCP）：**{{OEMCP}}**
- 当前控制台输出编码：**{{CONSOLE_CP}}（{{CONSOLE_CP_NAME}}）**
{{#if IS_ACP_UTF8}}
- 系统已启用 **UTF-8** 作为活动代码页，控制台与文件交互一般无需额外转码
{{/if}}
{{#unless IS_ACP_UTF8}}
- 系统活动代码页不是 UTF-8，**原生控制台默认按 {{ACP_NAME}} 显示中文**
  - 在 cmd / 原生控制台中输出 UTF-8 中文可能乱码，跨编码调用时需显式转码
  - Git Bash / MSYS 内部按自身 locale 处理，与系统代码页相互独立
{{/unless}}

## Shell 环境

{{#if HAS_BASH}}
- 已安装 **{{BASH_KIND}}**：`{{BASH_PATH}}`
  - bash 版本：`{{BASH_VERSION}}`
  - 运行时：`{{BASH_RUNTIME}}`
  - locale：`{{BASH_LOCALE}}`
  - bash 中可直接使用 `&&`、`||`、`;` 等 Unix 风格操作符
  - 路径含空格时用双引号包裹；Windows 路径可写成 `/d/...` 形式
  - 本工具自身不依赖 bash，仅在需要 Unix 风格命令时使用
{{/if}}
{{#unless HAS_BASH}}
- **未检测到 Git Bash / MSYS2 / Cygwin**（WSL 的 `bash.exe` 不计入）
  - 需要 Unix 风格命令时，可安装 Git for Windows（自带 Git Bash），或改用 PowerShell
{{/unless}}
{{#if BASH_UTF8_OK}}
- bash 的 locale 为 UTF-8，中文输入输出正常
{{/if}}
{{#if BASH_NOT_UTF8}}
- ⚠️ bash 的 locale 不是 UTF-8，脚本输出中文可能乱码；可在脚本开头显式设置 `LANG=zh_CN.UTF-8`
{{/if}}

## PowerShell

{{#if HAS_PWSH7}}
- **PowerShell 7（`pwsh`）**：`{{PWSH7_VERSION}}`，路径 `{{PWSH7_PATH}}`
  - 支持 `&&`、`||` 等现代操作符
  - 需要跨平台语法或更好的 UTF-8 支持时优先使用
{{/if}}
{{#unless HAS_PWSH7}}
- **未检测到 PowerShell 7（`pwsh`）**
  - 若脚本依赖 `&&` 或 PS 7 专有语法，需先安装 PowerShell 7
{{/unless}}
{{#if HAS_POWERSHELL}}
- **Windows PowerShell（`powershell.exe`）**：`{{PS5_VERSION}}`，路径 `{{POWERSHELL_PATH}}`
  - 默认输出编码可能不是 UTF-8，输出中文前可设置 `[Console]::OutputEncoding`
{{/if}}
{{#unless HAS_POWERSHELL}}
- **未检测到 Windows PowerShell（`powershell.exe`）**，`.cmd` 入口可能无法启动
{{/unless}}
{{#if PS5_NO_AND}}
- ⚠️ Windows PowerShell 不支持 `&&` 操作符（会报 `ParserError: InvalidEndOfLine`），串联命令请用 `;` 或分行执行
{{/if}}
{{#if PS5_TOO_OLD}}
- ⚠️ Windows PowerShell 版本低于 5.1，本工具未在该版本验证，请安装 **WMF 5.1** 后再执行
{{/if}}

## cmd

- 系统命令解释器：`{{CMD_PATH}}`
- `&&` 在 cmd 中可用；仅当项目构建脚本或测试明确要求时使用

## 终端

- 生成本文件时的宿主终端：**{{TERMINAL_NAME}}**{{#if TERM_VALUE}}（`TERM={{TERM_VALUE}}`）{{/if}}
{{#if HAS_WINDOWS_TERMINAL}}
- 已检测到 **Windows Terminal**：{{WT_DISPLAY}}
{{/if}}
{{#unless HAS_WINDOWS_TERMINAL}}
- 未检测到 **Windows Terminal**（该系统版本可能不支持，或尚未安装）
  - 使用原生控制台即可；中文显示取决于系统代码页
{{/unless}}

## 命令执行优先级建议

{{#if HAS_BASH}}
1. 默认使用 **bash（{{BASH_KIND}}）**：兼容 Unix 命令习惯
{{/if}}
{{#unless HAS_BASH}}
1. 默认使用 **PowerShell**：本机未安装 bash
{{/unless}}
{{#if HAS_PWSH7}}
2. 需要读写注册表、WMI、系统信息时，使用 **PowerShell 7**（`pwsh`）
{{/if}}
{{#unless HAS_PWSH7}}
2. 需要读写注册表、WMI、系统信息时，使用 **Windows PowerShell**（`powershell`）
{{/unless}}
3. 仅当项目构建脚本或测试明确要求时，才切到 **cmd**
4. 本工具的 `.cmd` 入口内部固定用 `powershell -ExecutionPolicy Bypass -File` 启动，与当前终端无关

## 工具链快照（生成时检测）

| 工具 | 检测结果 |
|------|----------|
| Git | {{TOOL_GIT}} |{{#if HAS_VITEPLUS}}
| Vite+（`vp`） | {{TOOL_VITEPLUS}} |{{/if}}{{#if HAS_JAVA}}
| Java（`java`） | {{TOOL_JAVA}} |{{/if}}{{#if HAS_MAVEN}}
| Maven（`mvn`） | {{TOOL_MAVEN}} |{{/if}}
| Node.js | {{TOOL_NODE}} |
| npm | {{TOOL_NPM}} |
| Python | {{TOOL_PYTHON}} |
| py 启动器 | {{TOOL_PY}} |
| uv | {{TOOL_UV}} |
| .NET SDK | {{TOOL_DOTNET}} |
| robocopy | {{TOOL_ROBOCOPY}} |
| tar | {{TOOL_TAR}} |
| curl | {{TOOL_CURL}} |

> 以上为生成时的快照，会随安装、升级、`PATH` 调整而变化；需要精确版本时现查（`node -v`、`python -V`、`java -version`、`mvn -v`、`dotnet --version` 等）。
> 「未检测到」表示当前 `PATH` 中找不到，或该工具未安装。

{{#if HAS_VITEPLUS}}
## Viteplus（Vite+）

Vite+ 是 VoidZero 的 Web 统一工具链（The Unified Toolchain for the Web）：把 Vite、Vitest、Oxlint、Oxfmt、Rolldown、tsdown 等收进 `vite-plus` 一个包，全局 `vp` CLI 还负责 Node.js 与包管理器的版本管理。

- 已安装全局 **`vp` CLI**：`{{VITEPLUS_PATH}}`
  - 全局 CLI 版本：`{{VITEPLUS_CLI_VERSION}}`
  - 当前生效工具链：`vite-plus@{{VITEPLUS_VERSION}}`（范围：{{VITEPLUS_SCOPE}}）
  - 安装目录：`{{VITEPLUS_HOME}}`
- 托管的 Node.js：`{{VITEPLUS_NODE_VERSION}}`（来源 `{{VITEPLUS_NODE_SOURCE}}`，模式 `{{VITEPLUS_NODE_MODE}}`）
- 内置工具版本：{{VITEPLUS_TOOLS}}
- 当前项目：{{VITEPLUS_LOCAL_NOTE}}
- 常用命令：`vp create`（新建）、`vp migrate`（迁移）、`vp dev`、`vp check`（格式化 + lint + 类型检查）、`vp test`、`vp build`
- 任务运行：`vp run <script>`（别名 `vpr`）；执行本地依赖的二进制或直接运行 TypeScript：`vpx`
- 运行时与包管理器：`vp env`；查看工具链版本：`vp toolchain`
- 兼容性：官方预编译版覆盖 Windows x64 / arm64，支持范围跟随所托管的 Node.js（当前为 Node.js 24 系列）；Windows 7 / 8 等旧系统可能无法安装
{{/if}}

{{#if HAS_JAVA}}
## Java / JDK

{{JAVA_SUMMARY_LINES}}
{{JAVA_ENV_LINES}}
- 检测到 **{{JAVA_JDK_COUNT}}** 个 JDK / JRE：

{{JAVA_JDK_TABLE}}

- 扫描范围：环境变量 `JAVA_HOME` / `JDK_HOME` / `JAVA_HOME_*`、`PATH`、IDEA 的 `~/.jdks`、JetBrains 内置 `jbr`、`Program Files` 下常见厂商目录（Oracle、Adoptium、Corretto、Microsoft、Zulu、Liberica、Semeru、GraalVM 等）
- 常用命令：`java -version`、`javac -version`；切换版本时优先修改 `JAVA_HOME` 与 `PATH`，而不是直接改这里列出的目录
{{/if}}

{{#if HAS_MAVEN}}
## Maven

{{MAVEN_SUMMARY_LINES}}
{{MAVEN_ENV_LINES}}
- 检测到 **{{MAVEN_COUNT}}** 个 Maven：

{{MAVEN_HOME_TABLE}}

- 扫描范围：环境变量 `MAVEN_HOME` / `M2_HOME`、`PATH`、JetBrains IDEA 内置 `plugins\maven\lib\maven3` 或 `plugins\maven-plugin\lib\maven3`、独立安装常见目录（`apache-maven-*`、Chocolatey、Scoop、Maven Wrapper 缓存等）
- 常用命令：`mvn -v`；切换版本时优先修改 `MAVEN_HOME` 与 `PATH`，而不是直接改这里列出的目录
{{/if}}

## 全局技能（生成时扫描）

- 全局可调用技能：{{GLOBAL_SKILL_NAMES}}

# 字符编码注意事项

推荐统一为 **UTF-8**。

## 控制台与输出编码

- 系统活动代码页为 **{{ACP}}（{{ACP_NAME}}）**，原生控制台中文输出按此编码
{{#if HAS_BASH}}
- bash 的 locale 为 `{{BASH_LOCALE}}`，与系统代码页相互独立
{{/if}}
- 跨编码终端（例如在 Git Bash 中运行 PowerShell 脚本）可能乱码，必要时显式转码

## 文件编码与换行

- 新建文本文件默认使用 **UTF-8**（本文件即为 UTF-8 无 BOM）
- 含中文的 `.ps1` 建议保存为 **UTF-8 带 BOM**，否则 PowerShell 5.1 可能按 ANSI 解码而乱码
- 文本文件默认使用 Windows 的 **CRLF** 换行
{{#if HAS_GIT}}
- 本仓库 `git config core.autocrlf` = **`{{GIT_AUTOCRLF}}`**
{{/if}}
{{#if GIT_AUTOCRLF_TRUE}}
  - 工作区为 CRLF、仓库内为 LF，检出时自动转换
  - `git add` 提示 `LF will be replaced by CRLF` 属正常现象
  - 需要在仓库内保留 LF 的文件，应通过 `.gitattributes` 显式声明
{{/if}}
{{#unless HAS_GIT}}
- 未检测到 Git；如后续安装，重新执行一次 `use-*` 即可刷新本节
{{/unless}}

---

- 生成工具：`{{TOOL_NAME}}` v{{TOOL_VERSION}}
- 工具作者：{{TOOL_AUTHOR_NAME}} <{{TOOL_AUTHOR_EMAIL}}>
- 生成方式：执行时检测本机环境并渲染模板
- 维护方式：**不要手工编辑**，重新执行 `use-all` 或 `use-null` 即可刷新
