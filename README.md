# AI 协作项目起步文件夹

> 面向 AI Agent 协作的项目工作区 + 项目初始化工具套件

## 这是什么

本仓库是一个以「目录 + 规约」组织 AI 协作的工作区：把一次工作拆成 **分析 → 计划 → 执行 → 完成** 的可追溯阶段，各阶段产物落在固定目录中，由 `AGENTS.md` 等规则文件约束 AI 的行为。

工作区同时内嵌一套 Windows PowerShell 项目初始化工具 **use-all / use-null**（位于 `DM/usenull/`），用于把同样的目录骨架与规则分发到其他项目或其他电脑。

## 目录结构

| 目录 | 用途 | 规约 |
| --- | --- | --- |
| `FX/` | 分析阶段产物（问题定位、影响面、风险） | `FX/README.md` |
| `JH/` | 计划阶段产物；`基线.md` 记录代码提交基线 | `JH/README.md` |
| `CS/` | 测试证据与可行性研究 | `CS/README.md` |
| `DM/` | 代码开发；本项目的工具套件位于 `DM/usenull/` | `DM/README.md` |
| `WD/` | 进入分析之前的文档：需求、说明书、更新记录 | `WD/README.md` |
| `ZY/` | 不易分类的原始文件与素材（不进 git） | `ZY/README.md` |
| `GZ/` | 交付用文档、使用手册、成品包 | `GZ/README.md` |
| `.ai.log/` | 执行期 AI 记录：实施日志、偏差说明、过程脚本（不进 git） | `.ai.log/README.md` |
| `.log/` | 临时产物与升级日志输出（不进 git） | — |

## 核心规则文件

| 文件 | 说明 |
| --- | --- |
| `AGENTS.md` / `CLAUDE.md` | 根规则：语言、路径规范、提交信息、仓库责任 |
| `AGENTS.环境.md` | 本机开发环境快照，由 `use-all` / `use-null` **自动生成**，不要手工编辑 |
| `AGENTS.代码风格规范.md` | SOLID、编码、注释、编码与换行约定 |
| `AGENTS.流程规范.md` | 任务定义、工作流、各阶段边界 |
| `AI编排.code-workspace` | VS Code / Trae 工作区（主项目 + `DM/usenull`） |
| `启动Agent.cmd` | CLI Agent 启动器，内部调用 `use-all -StartAgent` |

## 工作流

```text
提出问题 → 分析（FX） → 计划（JH） → 执行（DM/、.ai.log/） → 完成
```

- **一级编号即任务编号**：`FX15`、`JH15`、`CS15` 是同一任务在不同阶段的产物，编号沿用、不重新取号
- 新建任务取 `max(FX、JH、CS 一级编号) + 1`
- 任务状态由各阶段目录内的标记文件表示：`未执行.txt` / `完成.txt` / `废弃.txt`；无标记 = 进行中
- 任务清单由 `FX/`、`JH/`、`CS/` 下的一级目录并集自然形成，不设独立登记表

## 内置工具：use-all / use-null

工具本体位于 `DM/usenull/`，当前版本以 `DM/usenull/manifest.json` 为准（`26.10.0`）。两个命令在**当前目录**（项目根）上工作：

| 命令 | 说明 |
| --- | --- |
| `use-all` | 全量初始化 / 升级：完整规则、目录 README、启动器、旧体系迁移、残留清理 |
| `use-null` | 极简骨架：8 个目录 + 极简语言规则 + `desktop.ini` + `.code-workspace` + `.gitignore` + 生成的 `AGENTS.环境.md` |

```bat
:: 在项目根执行（脚本不接收路径）
.\use-all -n ABC -DryRun    :: 先演练
.\use-all -n ABC            :: 再执行
.\use-null -n ABC           :: 只要空骨架时使用
.\use-all -v                :: 查看版本号
.\启动Agent                  :: 检测并启动本机 CLI Agent
```

- 详细参数、同步策略、迁移规则与 FAQ 见 `WD/说明书.md`
- 各版本变更历史见 `WD/更新记录.md`

## 项目约定

- **语言**：始终以简体中文回复
- **路径**：规则文件中一律使用相对项目根的正斜杠路径；编号引用写 `FX15`、`JH15`、`CS15`
- **编码**：文本文件 UTF-8（无 BOM），换行 CRLF；`core.autocrlf = true`
- **仓库**：根目录为本地备份仓库，无远程；**禁止一切涉及远程的操作**（`push` / `pull` / `fetch` / `clone` 等）
- **记忆**：由 `magpie-memory`（MCP）承载

## 备注

本仓库的 `FX/`、`JH/` 目前仍是旧结构（无任务目录），新版目录化编号规约只落进 `DM/usenull/` 模板；老项目由 `use-all` 升级时只输出警告，不自动迁移既有数据。
