# 开发环境说明

> 本文件由 `use-all` v26.9.0 执行时**自动检测并生成**，记录执行当时本机的实际环境。
> 换机器、升级软件或调整系统设置后，重新执行一次 `use-all` / `use-null` 即可刷新，无需手工维护。

## 操作系统

- 本机操作系统：**Windows 10 Education**，64 位 (AMD64)
  - 版本号：`10.0.18363.2274`（`1909`）
  - 系统类型：`x64-based PC`

- 物理内存：**16.0 GB（1 条，DDR4-3200）**

- 显卡与显存：
  - **Intel(R) UHD Graphics**：显存 **2.0 GB**（驱动 `32.0.101.7088`）

- 当前为 **Windows 10**：不同小版本能力差异较大（Windows Terminal 需 1903+（Build 18362+），`tar` / `curl` 需 1803+）

## 字符编码（系统级）

- 系统活动代码页（ACP）：**936（GBK）**
- OEM 代码页（OEMCP）：**936**
- 当前控制台输出编码：**65001（UTF-8）**

- 系统活动代码页不是 UTF-8，**原生控制台默认按 GBK 显示中文**
  - 在 cmd / 原生控制台中输出 UTF-8 中文可能乱码，跨编码调用时需显式转码
  - Git Bash / MSYS 内部按自身 locale 处理，与系统代码页相互独立

## Shell 环境

- 已安装 **Git Bash**：`C:\Program Files\Git\usr\bin\bash.exe`
  - bash 版本：`GNU bash, version 5.2.37(1)-release (x86_64-pc-msys)`
  - 运行时：`MINGW64_NT-10.0-18363 3.6.5-22c95533.x86_64 x86_64`
  - locale：`zh_CN.UTF-8`
  - bash 中可直接使用 `&&`、`||`、`;` 等 Unix 风格操作符
  - 路径含空格时用双引号包裹；Windows 路径可写成 `/d/...` 形式
  - 本工具自身不依赖 bash，仅在需要 Unix 风格命令时使用

- bash 的 locale 为 UTF-8，中文输入输出正常

## PowerShell

- **PowerShell 7（`pwsh`）**：`7.6.10`，路径 `C:\Program Files\PowerShell\7\pwsh.exe`
  - 支持 `&&`、`||` 等现代操作符
  - 需要跨平台语法或更好的 UTF-8 支持时优先使用

- **Windows PowerShell（`powershell.exe`）**：`5.1.18362.2212`，路径 `C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe`
  - 默认输出编码可能不是 UTF-8，输出中文前可设置 `[Console]::OutputEncoding`

- ⚠️ Windows PowerShell 不支持 `&&` 操作符（会报 `ParserError: InvalidEndOfLine`），串联命令请用 `;` 或分行执行

## cmd

- 系统命令解释器：`C:\Windows\system32\cmd.exe`
- `&&` 在 cmd 中可用；仅当项目构建脚本或测试明确要求时使用

## 终端

- 生成本文件时的宿主终端：**Windows Terminal**（`TERM=xterm-256color`）

- 已检测到 **Windows Terminal**：`C:\Program Files\WindowsApps\Microsoft.WindowsTerminal_1.12.10982.0_x64__8wekyb3d8bbwe\wt.exe`

## 命令执行优先级建议

1. 默认使用 **bash（Git Bash）**：兼容 Unix 命令习惯

2. 需要读写注册表、WMI、系统信息时，使用 **PowerShell 7**（`pwsh`）

3. 仅当项目构建脚本或测试明确要求时，才切到 **cmd**
4. 本工具的 `.cmd` 入口内部固定用 `powershell -ExecutionPolicy Bypass -File` 启动，与当前终端无关

## 工具链快照（生成时检测）

| 工具 | 检测结果 |
|------|----------|
| Git | `git version 2.52.0.windows.1`（`C:\Program Files\Git\mingw64\bin\git.exe`） |
| Vite+（`vp`） | `1.9.0`（`C:\Users\YITUPC_P7K9\.vite-plus\bin\vp.exe`） |
| Java（`java`） | `1.8.0_492`（`C:\Users\YITUPC_P7K9\.jdks\temurin-1.8.0_492\bin\java.exe`） |
| Maven（`mvn`） | `3.9.16`（`C:\Users\YITUPC_P7K9\AppData\Local\Programs\IntelliJ IDEA\plugins\maven-plugin\lib\maven3\bin\mvn.cmd`） |
| Node.js | `v26.14.0`（`C:\Users\YITUPC_P7K9\.vite-plus\js_runtime\node\26.14.0\node.exe`） |
| npm | `11.21.3`（`C:\Users\YITUPC_P7K9\.vite-plus\js_runtime\node\26.14.0\npm.cmd`） |
| Python | `Python 3.14.3`（`C:\Users\YITUPC_P7K9\AppData\Roaming\uv\python\cpython-3.14-windows-x86_64-none\python.exe`） |
| py 启动器 | 未检测到 |
| uv | `uv 0.11.16 (135a36367 2026-05-21 x86_64-pc-windows-msvc)`（`C:\Users\YITUPC_P7K9\.local\bin\uv.exe`） |
| .NET SDK | `8.0.422`（`C:\Program Files\dotnet\dotnet.exe`） |
| robocopy | 系统自带（`C:\Windows\system32\Robocopy.exe`） |
| tar | `tar (GNU tar) 1.35`（`C:\Program Files\Git\usr\bin\tar.exe`） |
| curl | `curl 8.17.0`（`C:\Program Files\Git\mingw64\bin\curl.exe`） |

> 以上为生成时的快照，会随安装、升级、`PATH` 调整而变化；需要精确版本时现查（`node -v`、`python -V`、`java -version`、`mvn -v`、`dotnet --version` 等）。
> 「未检测到」表示当前 `PATH` 中找不到，或该工具未安装。

## Viteplus（Vite+）

Vite+ 是 VoidZero 的 Web 统一工具链（The Unified Toolchain for the Web）：把 Vite、Vitest、Oxlint、Oxfmt、Rolldown、tsdown 等收进 `vite-plus` 一个包，全局 `vp` CLI 还负责 Node.js 与包管理器的版本管理。

- 已安装全局 **`vp` CLI**：`C:\Users\YITUPC_P7K9\.vite-plus\bin\vp.exe`
  - 全局 CLI 版本：`1.9.0`
  - 当前生效工具链：`vite-plus@1.9.0`（范围：全局）
  - 安装目录：`C:\Users\YITUPC_P7K9\.vite-plus`
- 托管的 Node.js：`26.14.0`（来源 `lts`，模式 `managed`）
- 内置工具版本：Vite 8.4.0 / Rolldown 1.3.4 / Vitest 5.1.2 / Oxlint 1.96.0 / Oxfmt 0.81.0
- 当前项目：无 `package.json`
- 常用命令：`vp create`（新建）、`vp migrate`（迁移）、`vp dev`、`vp check`（格式化 + lint + 类型检查）、`vp test`、`vp build`
- 任务运行：`vp run <script>`（别名 `vpr`）；执行本地依赖的二进制或直接运行 TypeScript：`vpx`
- 运行时与包管理器：`vp env`；查看工具链版本：`vp toolchain`
- 兼容性：官方预编译版覆盖 Windows x64 / arm64，支持范围跟随所托管的 Node.js（当前为 Node.js 24 系列）；Windows 7 / 8 等旧系统可能无法安装

## Java / JDK

- `java`（PATH）：`C:\Users\YITUPC_P7K9\.jdks\temurin-1.8.0_492\bin\java.exe`，版本 `1.8.0_492`（Eclipse Adoptium）
- `javac`（PATH）：`C:\Users\YITUPC_P7K9\.jdks\temurin-1.8.0_492\bin\javac.exe`，版本 `1.8.0_492`
- `JAVA_HOME` = `C:\Users\YITUPC_P7K9\.jdks\temurin-1.8.0_492`（有效）
- 检测到 **10** 个 JDK / JRE：

| 版本 / 厂商 | 类型 | 来源 | 路径 |
|------|------|------|------|
| 1.8.0_492（Eclipse Adoptium） | JDK | PATH | `C:\Users\YITUPC_P7K9\.jdks\temurin-1.8.0_492` |
| 1.8.0_472（Alibaba） | JDK | IDEA .jdks | `C:\Users\YITUPC_P7K9\.jdks\dragonwell-1.8.0_472` |
| 1.8.0_472（Eclipse Adoptium） | JDK | IDEA .jdks | `C:\Users\YITUPC_P7K9\.jdks\temurin-1.8.0_472` |
| 11.0.29（Eclipse Adoptium） | JDK | IDEA .jdks | `C:\Users\YITUPC_P7K9\.jdks\temurin-11.0.29` |
| 17.0.17（Eclipse Adoptium） | JDK | IDEA .jdks | `C:\Users\YITUPC_P7K9\.jdks\temurin-17.0.17` |
| 21.0.10（Eclipse Adoptium） | JDK | IDEA .jdks | `C:\Users\YITUPC_P7K9\.jdks\temurin-21.0.10` |
| 21.0.9（Eclipse Adoptium） | JDK | IDEA .jdks | `C:\Users\YITUPC_P7K9\.jdks\temurin-21.0.9` |
| 25.0.1（Eclipse Adoptium） | JDK | IDEA .jdks | `C:\Users\YITUPC_P7K9\.jdks\temurin-25.0.1` |
| 25.0.2（Eclipse Adoptium） | JDK | IDEA .jdks | `C:\Users\YITUPC_P7K9\.jdks\temurin-25.0.2` |
| 25.0.3（JetBrains s.r.o.） | JBR | JetBrains JBR | `C:\Users\YITUPC_P7K9\AppData\Local\Programs\IntelliJ IDEA\jbr` |

- 扫描范围：环境变量 `JAVA_HOME` / `JDK_HOME` / `JAVA_HOME_*`、`PATH`、IDEA 的 `~/.jdks`、JetBrains 内置 `jbr`、`Program Files` 下常见厂商目录（Oracle、Adoptium、Corretto、Microsoft、Zulu、Liberica、Semeru、GraalVM 等）
- 常用命令：`java -version`、`javac -version`；切换版本时优先修改 `JAVA_HOME` 与 `PATH`，而不是直接改这里列出的目录

## Maven

- `mvn` 不在 `PATH` 中
- `MAVEN_HOME` = `D:\Eden\P\JB\IntelliJ IDEA\plugins\maven\lib\maven3`（目录不存在）
- 检测到 **2** 个 Maven：

| 版本 | 来源 | Maven Home |
|------|------|------|
| 3.9.16 | IDEA 内置 maven3 | `C:\Users\YITUPC_P7K9\AppData\Local\Programs\IntelliJ IDEA\plugins\maven-plugin\lib\maven3` |
| 3.9.12 | Maven Wrapper 缓存 | `C:\Users\YITUPC_P7K9\.m2\wrapper\dists\apache-maven-3.9.12-bin\7v3camr5asa67op289n7tbbbh2\apache-maven-3.9.12` |

- 扫描范围：环境变量 `MAVEN_HOME` / `M2_HOME`、`PATH`、JetBrains IDEA 内置 `plugins\maven\lib\maven3` 或 `plugins\maven-plugin\lib\maven3`、独立安装常见目录（`apache-maven-*`、Chocolatey、Scoop、Maven Wrapper 缓存等）
- 常用命令：`mvn -v`；切换版本时优先修改 `MAVEN_HOME` 与 `PATH`，而不是直接改这里列出的目录

## 全局技能（生成时扫描）

- 全局可调用技能：`deep-skill-finder`、`ego-browser`、`frontend-design`、`short-video-script`、`simple-video`、`skill-creator`、`vid-motion-graphics`

# 字符编码注意事项

推荐统一为 **UTF-8**。

## 控制台与输出编码

- 系统活动代码页为 **936（GBK）**，原生控制台中文输出按此编码

- bash 的 locale 为 `zh_CN.UTF-8`，与系统代码页相互独立

- 跨编码终端（例如在 Git Bash 中运行 PowerShell 脚本）可能乱码，必要时显式转码

## 文件编码与换行

- 新建文本文件默认使用 **UTF-8**（本文件即为 UTF-8 无 BOM）
- 含中文的 `.ps1` 建议保存为 **UTF-8 带 BOM**，否则 PowerShell 5.1 可能按 ANSI 解码而乱码
- 文本文件默认使用 Windows 的 **CRLF** 换行

- 本仓库 `git config core.autocrlf` = **`true`**

  - 工作区为 CRLF、仓库内为 LF，检出时自动转换
  - `git add` 提示 `LF will be replaced by CRLF` 属正常现象
  - 需要在仓库内保留 LF 的文件，应通过 `.gitattributes` 显式声明

---

- 生成工具：`use-all` v26.9.0
- 工具作者：Eden <2864416415@qq.com>
- 生成方式：执行时检测本机环境并渲染模板
- 维护方式：**不要手工编辑**，重新执行 `use-all` 或 `use-null` 即可刷新
