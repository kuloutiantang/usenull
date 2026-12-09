<#
================================================================================
 use-all.ps1 — 项目模板初始化/升级（两态：创建/同步，全自动）
================================================================================
 用法：
   .\use-all -n <项目名>              # 在当前目录初始化/升级，项目名=名字（替换 项目.code-workspace 中的"项目"）
   .\use-all -n <项目名> -DryRun      # 只报告将执行的动作，不修改任何文件
   .\use-all -v                       # 显示当前版本号后退出
   .\use-all -h                       # 显示本帮助后退出
   .\use-all                          # 缺省项目名 = "项目"
   .\use-all -StartAgent [参数]        # 启动本机 CLI Agent（供项目根 启动Agent.cmd 调用）
 说明：本命令为「全量骨架 + 升级」；只建目录/desktop.ini/workspace/.gitignore 的极简骨架请用 use-null。
 环境说明：AGENTS.环境.md 不按模板直接复制，而是执行时检测本机环境后生成，每次执行都会刷新。
 附带生成：项目根 启动Agent.cmd（检测并启动本机 CLI Agent；内部调用 use-all -StartAgent；仅 use-all 分发）。
 作者：Eden <2864416415@qq.com>
 版本号：同目录 manifest.json 是唯一来源；帮助与文档不写死当前版本。
 参数：
   -n, -Name       项目名（替换 workspace 文件名中的"项目"，如 -n ABC → ABC.code-workspace）
   -d, -DryRun     只出报告不动文件（由用户显式发起）
   -v, -Version    显示当前版本号（裸版本号）后退出
   -h, -Help       显示本帮助后退出
   -StartAgent     Agent 模式；其后的参数原样交给启动器（-List / -Agent <名称> / -v / -h / --）
================================================================================
#>
# 不使用 param 块：-StartAgent 之后的参数必须原样交给 Agent 启动器，
# 否则 Agent 自己的 -xxx 参数会被 use-all 抢先绑定或报“找不到参数”。
$Name = $null
$DryRun = $false
$Version = $false
$Help = $false
$StartAgent = $false
$agentArgs = @()

$rawArgs = @($args)
$index = 0
while ($index -lt $rawArgs.Count) {
    $token = [string]$rawArgs[$index]

    # Agent 模式下，-StartAgent 之后的全部内容（含 --）都归启动器
    if ($StartAgent) {
        $agentArgs += $token
        $index++
        continue
    }

    if ($token -match '^(-n|-name)[:=](.*)$') {
        $Name = $Matches[2]
        $index++
        continue
    }
    if ($token -match '^(-n|-name)$') {
        if ($index + 1 -ge $rawArgs.Count) {
            Write-Error "参数 -n 缺少项目名"
            exit 1
        }
        $nextToken = [string]$rawArgs[$index + 1]
        if ($nextToken.StartsWith("-")) {
            Write-Error "参数 -n 缺少项目名（项目名以 - 开头时请写成 -n=<名称>）"
            exit 1
        }
        $Name = $nextToken
        $index += 2
        continue
    }
    if ($token -match '^(-d|-dryrun)$') { $DryRun = $true; $index++; continue }
    if ($token -match '^(-v|-version)$') { $Version = $true; $index++; continue }
    if ($token -match '^(-h|-help)$') { $Help = $true; $index++; continue }
    if ($token -match '^(-startagent|-start-agent)$') { $StartAgent = $true; $index++; continue }

    Write-Error "未知参数: $token（用 -h 查看帮助）"
    exit 1
}

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

function Print-Help {
    $t = Get-Content -Raw -LiteralPath $PSCommandPath
    $m = [regex]::Match($t, '(?s)<#(.*?)#>')
    if ($m.Success) { Write-Host $m.Groups[1].Value.Trim() }
}
if ($Help) { Print-Help; exit 0 }

# 版本号唯一来源：manifest.json；-v 须在模板目录检查之前，保证任意目录都能查版本
$versionLib = Join-Path $scriptDir "lib\Version.ps1"
if (!(Test-Path -LiteralPath $versionLib)) {
    Write-Error "版本库不存在: $versionLib"
    exit 1
}
. $versionLib
try {
    $scriptVersion = Get-SuiteVersion -ToolDir $scriptDir
} catch {
    Write-Error $_.Exception.Message
    exit 1
}
if ($Version) { Write-Output $scriptVersion; exit 0 }

# Agent 模式：在模板检查、初始化、迁移、日志之前分流；不读 data/，不改项目文件
if ($StartAgent) {
    $agentLib = Join-Path $scriptDir "lib\Agent.ps1"
    if (!(Test-Path -LiteralPath $agentLib)) {
        Write-Error "Agent 共享库不存在: $agentLib"
        exit 1
    }
    . $agentLib
    $agentExitCode = 0
    Invoke-AgentLauncher -Arguments @($agentArgs) -SuiteVersion $scriptVersion -ExitCode ([ref]$agentExitCode)
    exit $agentExitCode
}

# 作者信息唯一来源：manifest.json；与版本号同在启动阶段校验
try {
    $scriptAuthor = Get-SuiteAuthor -ToolDir $scriptDir
} catch {
    Write-Error $_.Exception.Message
    exit 1
}
$scriptAuthorText = Format-SuiteAuthor -Author $scriptAuthor

$templateDir = Join-Path $scriptDir "data"
$envDocLib = Join-Path $scriptDir "lib\EnvDoc.ps1"
$envDocTemplate = Join-Path $templateDir "AGENTS.环境.md"
# 项目根 = 当前目录（use-all 在项目根运行；-n 只是命名，不涉及路径）
$projectRoot = (Get-Item (Get-Location)).FullName

# ===== 同步策略表（计划.升级.md）=====
$overwriteFiles = @(
    "AGENTS.md", "CLAUDE.md", "AGENTS.代码风格规范.md", "AGENTS.流程规范.md",
    "JH/README.md", "FX/README.md", "CS/README.md", "WD/README.md", "ZY/README.md", "GZ/README.md",
    ".ai.log/README.md",
    "启动Agent.cmd"
)
$appendOnlyFiles = @(
    "DM/README.md",
    "JH/基线.md"
)
$projectDirs = @(".ai.log", ".log", "FX", "DM", "WD", "JH", "ZY", "CS", "GZ")
$desktopIniDirs = @("FX", "DM", "WD", "JH", "ZY", "CS", "GZ")

if (!(Test-Path $templateDir)) {
    Write-Error "模板目录不存在: $templateDir"
    exit 1
}
if (!(Test-Path $envDocLib)) {
    Write-Error "共享库不存在: $envDocLib"
    exit 1
}
. $envDocLib

# 自修复：模板自身 data/ 下 desktop.ini 的属性
$needsFix = $false
foreach ($dirName in $desktopIniDirs) {
    $dirPath = Join-Path $templateDir $dirName
    $iniPath = Join-Path $dirPath "desktop.ini"
    if (Test-Path $iniPath) {
        $attr = (Get-Item $iniPath -Force).Attributes
        if ($attr -notmatch "Hidden") {
            attrib +h +s $iniPath
            $needsFix = $true
        }
        attrib +r $dirPath
    }
}
if ($needsFix) { Write-Host "  (检测到首次使用，已完成工具自安装)" }

# ===== 两态判定 =====
$hasContent = @(Get-ChildItem -LiteralPath $projectRoot -Force | Where-Object { $_.Name -ne ".git" }).Count -gt 0
$mode = if ($hasContent) { "同步" } else { "创建" }

# 单字母代识别：无模板元素 + 存在 B/C/P/S
$isSingleLetter = $false
if ($hasContent) {
    $noTemplate = (-not (Test-Path (Join-Path $projectRoot "AGENTS.md"))) -and
                  (-not (Test-Path (Join-Path $projectRoot "DM"))) -and
                  (-not (Test-Path (Join-Path $projectRoot "FX")))
    $singleHit = @("B", "C", "P", "S") | Where-Object { Test-Path (Join-Path $projectRoot $_) } | Select-Object -First 1
    $isSingleLetter = $noTemplate -and ($null -ne $singleHit)
}

$stat = @{ added = 0; updated = 0; skipped = 0; discarded = 0 }
$logLines = @()
$apply = -not $DryRun   # DryRun 时只报告，不修改任何文件
$reportedDirs = @()     # Move-Into 目标目录去重（DryRun 时目录不创建，避免重复"新增"）
$migratedCount = 0      # 迁移计数（初始化须在单字母块之前，单字母块先于旧工具迁移块执行）

function Write-Act($mark, $msg) {
    $line = "  [$mark] $msg"
    Write-Host $line
    $script:logLines += $line
}

function Test-FileSame([string]$a, [string]$b) {
    $ba = [System.IO.File]::ReadAllBytes($a)
    $bb = [System.IO.File]::ReadAllBytes($b)
    if ($ba.Length -ne $bb.Length) { return $false }
    for ($i = 0; $i -lt $ba.Length; $i++) {
        if ($ba[$i] -ne $bb[$i]) { return $false }
    }
    return $true
}

# 可靠删除（PS 5.1 的 Remove-Item -Recurse 对含子目录的目录偶发"目录不是空的"，失败回退 .NET 删除）
function Remove-PathForce([string]$path) {
    if (!(Test-Path $path)) { return $true }
    Remove-Item -LiteralPath $path -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path $path) {
        try { [System.IO.Directory]::Delete($path, $true) } catch { }
    }
    return !(Test-Path $path)
}

# ===== 文件级同步 =====
function Sync-Overwrite([string]$rel) {
    $src = Join-Path $templateDir $rel
    $dst = Join-Path $projectRoot $rel
    if (!(Test-Path $src)) { return }
    if (!(Test-Path $dst)) {
        if ($apply) { Copy-Item -LiteralPath $src -Destination $dst -Force }
        $stat.added++; Write-Act "新增" $rel
    } elseif (!(Test-FileSame $src $dst)) {
        if ($apply) { Copy-Item -LiteralPath $src -Destination $dst -Force }
        $stat.updated++; Write-Act "覆盖" "$rel（项目旧内容被模板替换）"
    } else {
        $stat.skipped++; Write-Act "跳过" $rel
    }
}

function Sync-Append([string]$rel) {
    $src = Join-Path $templateDir $rel
    $dst = Join-Path $projectRoot $rel
    if (!(Test-Path $src)) { return }
    if (!(Test-Path $dst)) {
        if ($apply) { Copy-Item -LiteralPath $src -Destination $dst -Force }
        $stat.added++; Write-Act "新增" $rel
    } else {
        $stat.skipped++; Write-Act "跳过" "$rel（已有保留）"
    }
}

Write-Host ""
Write-Host "use-all V$scriptVersion：$mode 模式" $(if ($DryRun) { "（DryRun：仅报告，不修改）" })
Write-Host "作者：$scriptAuthorText"
if ($isSingleLetter) { Write-Host "识别：单字母目录体系（B/C/P/S）→ 升级双拼骨架" }
Write-Host ""

# ===== 目录骨架 =====
foreach ($dirName in $projectDirs) {
    $dirPath = Join-Path $projectRoot $dirName
    if (!(Test-Path $dirPath)) {
        if ($apply) { New-Item -ItemType Directory -Path $dirPath | Out-Null }
        $stat.added++; Write-Act "新增" "$dirName/"
    }
}

# ===== 全量覆盖类 =====
foreach ($rel in $overwriteFiles) { Sync-Overwrite $rel }

# ===== 旧版启动器提示（不自动删除项目文件）=====
$legacyAgentPath = Join-Path $projectRoot "start-agent.ps1"
if (Test-Path -LiteralPath $legacyAgentPath) {
    Write-Act "提示" "start-agent.ps1 已废弃（启动器已收编到 use-all），确认后可手动删除"
}

# ===== 只增不覆盖类 =====
foreach ($rel in $appendOnlyFiles) { Sync-Append $rel }

# ===== 环境说明（检测本机环境生成，不参与模板覆盖）=====
$envDocDst = Join-Path $projectRoot "AGENTS.环境.md"
$envDocStatus = Update-EnvDoc -TemplatePath $envDocTemplate -DestinationPath $envDocDst `
    -ProjectRoot $projectRoot -ToolName "use-all" -ToolVersion $scriptVersion `
    -ToolAuthorName $scriptAuthor.Name -ToolAuthorEmail $scriptAuthor.Email -DryRun:$DryRun
switch ($envDocStatus) {
    "新增" { $stat.added++; Write-Act "新增" "AGENTS.环境.md（按本机环境生成）" }
    "覆盖" { $stat.updated++; Write-Act "覆盖" "AGENTS.环境.md（按本机环境重新生成）" }
    "跳过" { $stat.skipped++; Write-Act "跳过" "AGENTS.环境.md（环境未变化）" }
    default { Write-Act "警告" "AGENTS.环境.md 生成失败：$envDocStatus" }
}

# ===== .gitignore（只增，缺失才生成）=====
$gitignoreDst = Join-Path $projectRoot ".gitignore"
if (!(Test-Path $gitignoreDst)) {
    $gitignoreSrc = Join-Path $templateDir ".gitignore.bak"
    if (Test-Path $gitignoreSrc) {
        if ($apply) { Copy-Item -LiteralPath $gitignoreSrc -Destination $gitignoreDst -Force }
        $stat.added++; Write-Act "新增" ".gitignore（由模板 .gitignore.bak 生成）"
    }
} else {
    $stat.skipped++; Write-Act "跳过" ".gitignore（已有保留）"
}

# ===== 项目.code-workspace（-n 命名：替换"项目"二字；已有任意 *.code-workspace 保留自定义）=====
$wsTemplate = Join-Path $templateDir "项目.code-workspace"
$wsName = if ($Name) { "$Name.code-workspace" } else { "项目.code-workspace" }
$wsDst = Join-Path $projectRoot $wsName
$wsDefault = Join-Path $projectRoot "项目.code-workspace"
# 自定义 workspace = 非目标名 且 非默认名（默认名在 -n 时走改名）
$existingWs = @(Get-ChildItem -LiteralPath $projectRoot -Filter "*.code-workspace" -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne $wsName -and $_.Name -ne "项目.code-workspace" })
if ($existingWs.Count -gt 0) {
    $stat.skipped++; Write-Act "跳过" "$wsName（已有 $($existingWs[0].Name)，保留自定义，不新增）"
} elseif (Test-Path $wsDst) {
    $stat.skipped++; Write-Act "跳过" "$wsName（已有）"
} elseif ($Name -and (Test-Path $wsDefault)) {
    # 改名字：项目.code-workspace → <Name>.code-workspace
    if ($apply) { Move-Item -LiteralPath $wsDefault -Destination $wsDst -Force }
    $stat.updated++; Write-Act "迁移" "项目.code-workspace → $wsName（改项目名）"
} elseif (Test-Path $wsTemplate) {
    if ($apply) { Copy-Item -LiteralPath $wsTemplate -Destination $wsDst -Force }
    $stat.added++; Write-Act "新增" $wsName
}

# ===== desktop.ini（全量覆盖）+ attrib =====
foreach ($dirName in $desktopIniDirs) {
    $srcIni = Join-Path $templateDir "$dirName\desktop.ini"
    $dirPath = Join-Path $projectRoot $dirName
    $dstIni = Join-Path $dirPath "desktop.ini"
    if (Test-Path $srcIni) {
        if (!(Test-Path $dirPath)) {
            if ($apply) { New-Item -ItemType Directory -Path $dirPath | Out-Null }
        }
        if (!(Test-Path $dstIni)) {
            if ($apply) { Copy-Item -LiteralPath $srcIni -Destination $dstIni -Force }
            $stat.added++; Write-Act "新增" "$dirName/desktop.ini"
        } elseif (!(Test-FileSame $srcIni $dstIni)) {
            if ($apply) { Copy-Item -LiteralPath $srcIni -Destination $dstIni -Force }
            $stat.updated++; Write-Act "覆盖" "$dirName/desktop.ini（显示名统一为模板）"
        } else {
            $stat.skipped++; Write-Act "跳过" "$dirName/desktop.ini"
        }
        if ($apply) {
            attrib +h +s $dstIni
            attrib +r $dirPath
        }
    }
}

# ===== .agents/skills 不处理 =====
# 旧项目升级时直接忽略 .agents/skills/ 文件夹：不复制、不删除、不逐项报告，
# 该目录及其中的自建技能/旧技能均原样保留。

# ===== .ruler/ 废弃（统一动作，执行时删除）=====
# ===== 单字母语义解析（须在 .ruler/ 废弃【之前】执行）=====
$aliasMap = @{}
$rulerSrc = Join-Path $projectRoot ".ruler"
if (Test-Path $rulerSrc) {
    foreach ($rf in Get-ChildItem -LiteralPath $rulerSrc -Filter "*.md" -ErrorAction SilentlyContinue) {
        try {
            $content = Get-Content -LiteralPath $rf.FullName -Raw -Encoding UTF8
            $matches = [regex]::Matches($content, "\|\s*([A-Z])\s*\|\s*([^|]{1,10}?)\s*\|")
            foreach ($m in $matches) {
                $letter = $m.Groups[1].Value
                $desc = $m.Groups[2].Value.Trim()
                if ($desc -and -not $aliasMap.ContainsKey($letter)) {
                    $aliasMap[$letter] = $desc
                }
            }
        } catch { }
    }
    if ($aliasMap.Count -gt 0) {
        $aliasDesc = (($aliasMap.GetEnumerator() | ForEach-Object { $_.Key + "=" + $_.Value }) -join "、")
        Write-Act "读取" ".ruler 规则文件（单字母语义：$aliasDesc）"
    }
}
# 语义补充：folder-alias.json（目录别名插件产物）
$aliasFile = Join-Path $projectRoot "folder-alias.json"
if (Test-Path $aliasFile) {
    try {
        $alias = Get-Content -LiteralPath $aliasFile -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($prop in $alias.PSObject.Properties) {
            if ($prop.Value.description -and -not $aliasMap.ContainsKey($prop.Name)) {
                $aliasMap[$prop.Name] = [string]$prop.Value.description
            }
        }
    } catch { }
}

# ===== .ruler/ 废弃 + Ruler 全工具产物清理（仅 Ruler 代：.ruler/ 存在时）=====
$rulerPath = Join-Path $projectRoot ".ruler"
if (Test-Path $rulerPath) {
    if ($DryRun) {
        Write-Act "废弃" ".ruler/（旧版规则体系，执行时删除）"
    } else {
        if (Remove-PathForce $rulerPath) {
            $stat.discarded++; Write-Act "废弃" ".ruler/（已删除）"
        } else {
            Write-Act "保留" ".ruler/（删除失败，请手动处理）"
        }
    }
    # Ruler 生成的全工具规则目录/文件（.gemini/.qwen 等用户工具配置不在清单内，保留）
    $rulerDirs = @(".agent", ".aiassistant", ".amazonq", ".augment", ".codex", ".gemini", ".idx", ".junie", ".kiro", ".openhands", ".qwen", ".roo", ".trae", ".vibe")
    $rulerFiles = @(".aider.conf.yml", ".clinerules", ".goosehints", "CRUSH.md", "WARP.md", "firebender.json", ".crush.json",
        "AGENTS.md.bak", "CLAUDE.md.bak", ".aider.conf.yml.bak", ".clinerules.bak", ".goosehints.bak",
        "CRUSH.md.bak", "WARP.md.bak", "firebender.json.bak", ".crush.json.bak", "opencode.json.bak")
    foreach ($name in ($rulerDirs + $rulerFiles)) {
        $rPath = Join-Path $projectRoot $name
        if (Test-Path $rPath) {
            if ($DryRun) {
                Write-Act "废弃" "$name（Ruler 生成物，执行时删除）"
            } else {
                if (Remove-PathForce $rPath) {
                    $stat.discarded++; Write-Act "废弃" "$name（已删除）"
                } else {
                    Write-Act "保留" "$name（删除失败，请手动处理）"
                }
            }
        }
    }
}

# ===== 单字母代升级（统一动作）=====
# 语义已在上方预解析（$aliasMap：.ruler 规则文件 + folder-alias.json）
# 无来源时使用默认语义表（shncl2 命名体系：B=备份、C=代码、P=计划、S=素材——整体迁移，不拆分）
$defaultAlias = @{
    "B" = "备份"; "C" = "代码"; "P" = "计划"; "S" = "素材"
}
# 中文语义 → 双拼目录（备份 → 保留原状）
$semanticTargets = @{
    "分析" = "FX"; "代码" = "DM"; "文档" = "WD"; "计划" = "JH";
    "资源" = "ZY"; "素材" = "ZY"; "测试" = "CS"; "试验" = "CS";
    "交付" = "GZ"; "工作" = "GZ"; "备份" = "KEEP"
}
# 单字母目录统一处理（A-Z；B/C 有默认语义，其余靠 folder-alias）
$letters = @("A", "B", "C", "D", "E", "F", "G", "I", "J", "K", "L", "M", "N", "O", "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z")
foreach ($letter in $letters) {
    $dirPath = Join-Path $projectRoot $letter
    if (!(Test-Path $dirPath)) { continue }
    $desc = $aliasMap[$letter]
    if (-not $desc -and $defaultAlias.ContainsKey($letter)) { $desc = $defaultAlias[$letter] }
    $target = $null
    if ($desc -and $semanticTargets.ContainsKey($desc)) {
        $target = $semanticTargets[$desc]
    } elseif (-not $desc) {
        # 无任何语义时的保守默认：仅 C=代码 明确
        if ($letter -eq "C") { $target = "DM" }
    }
    if ($target -eq "KEEP") {
        $stat.skipped++
        Write-Act "跳过" "$letter/（$desc，保留原状）"
        continue
    }
    if ($target) {
        $items = @(Get-ChildItem -LiteralPath $dirPath -Force)
        if ($items.Count -eq 0) {
            if ($DryRun) { Write-Act "废弃" "$letter/（空目录，执行时删除）" }
            else { if (Remove-PathForce $dirPath) { $stat.discarded++; Write-Act "废弃" "$letter/（空目录）" } else { Write-Act "保留" "$letter/（删除失败，请手动处理）" } }
        } else {
            if ($DryRun) {
                $script:migratedCount++
                Write-Act "迁移" "$letter/ → $target/（$desc，$($items.Count) 项，执行时自动执行）"
            } else {
                $dstDir = Join-Path $projectRoot $target
                if (!(Test-Path $dstDir)) { New-Item -ItemType Directory -Path $dstDir | Out-Null; $stat.added++ }
                foreach ($item in $items) {
                    $dst = Join-Path $dstDir $item.Name
                    if (Test-Path $dst) {
                        $stat.skipped++
                        Write-Act "跳过" "$letter/$($item.Name)（$target/ 已有同名，保留原处）"
                    } else {
                        Move-Item -LiteralPath $item.FullName -Destination $dst
                        $script:migratedCount++
                        Write-Act "迁移" "$letter/$($item.Name) → $target/"
                    }
                }
                $rest = @(Get-ChildItem -LiteralPath $dirPath -Force)
                if ($rest.Count -eq 0) { if (Remove-PathForce $dirPath) { Write-Act "废弃" "$letter/（迁移完成，已删除）" } else { Write-Act "保留" "$letter/（删除失败，请手动处理）" } }
            }
        }
    } else {
        # 无明确语义 → 建议（参考语义 + 人工确认）
        $names = ((Get-ChildItem -LiteralPath $dirPath -Force | Select-Object -First 5 | ForEach-Object { $_.Name }) -join "、")
        Write-Act "建议" "$letter/ 内容迁移（目录：$names...；参考：代码→DM、分析→FX、计划→JH、文档/需求→WD、素材→ZY、测试/试验→CS；人工确认，脚本不自动移动）"
    }
}

# ===== opencode 工具体系迁移（统一动作，执行时迁移；DryRun 报告）=====

function Move-Into([string]$srcItem, [string]$dstDir) {
    if ($script:reportedDirs -notcontains $dstDir) {
        $script:reportedDirs += $dstDir
        if (!(Test-Path $dstDir)) {
            if ($apply) { New-Item -ItemType Directory -Path $dstDir | Out-Null }
            $stat.added++
            Write-Act "新增" "$dstDir/"
        }
    }
    $name = Split-Path -Leaf $srcItem
    $target = Join-Path $dstDir $name
    if (Test-Path $target) {
        $target = Join-Path $dstDir ($name + "-" + (Get-Date -Format "yyyyMMdd"))
    }
    if ($apply) { Move-Item -LiteralPath $srcItem -Destination $target }
    $script:migratedCount++
    $relSrc = $srcItem.Substring($projectRoot.Length).TrimStart('\\')
    $relTgt = $target.Substring($projectRoot.Length).TrimStart('\\')
    Write-Act "迁移" "$relSrc → $relTgt"
}

$planningPath = Join-Path $projectRoot ".planning"
if (Test-Path $planningPath) {
    Write-Act "检测" ".planning/（opencode 规划工作区）→ 迁移归位"
    # research/* → FX/（分析归档）
    $researchSrc = Join-Path $planningPath "research"
    if (Test-Path $researchSrc) {
        foreach ($item in Get-ChildItem -LiteralPath $researchSrc -Force) {
            Move-Into $item.FullName (Join-Path $projectRoot "FX\opencode-planning")
        }
    }
    # quick/*、phases/* → .ai.log/（执行记录/阶段规划归档）
    foreach ($sub in @("quick", "phases")) {
        $subPath = Join-Path $planningPath $sub
        if (Test-Path $subPath) {
            foreach ($item in Get-ChildItem -LiteralPath $subPath -Force) {
                Move-Into $item.FullName (Join-Path $projectRoot ".ai.log\opencode-planning")
            }
        }
    }
    # PROJECT/REQUIREMENTS/ROADMAP/STATE → WD/（需求/项目文档）
    foreach ($doc in @("PROJECT.md", "REQUIREMENTS.md", "ROADMAP.md", "STATE.md")) {
        $docPath = Join-Path $planningPath $doc
        if (Test-Path $docPath) {
            Move-Into $docPath (Join-Path $projectRoot "WD\opencode-planning")
        }
    }
    # config.json（工具配置，随体系废弃）
    $planCfg = Join-Path $planningPath "config.json"
    if (Test-Path $planCfg) {
        if ($DryRun) {
            Write-Act "废弃" ".planning/config.json（工具配置，随体系废弃，执行时删除）"
        } else {
            if (Remove-PathForce $planCfg) {
                $stat.discarded++; Write-Act "废弃" ".planning/config.json（已删除）"
            } else {
                Write-Act "保留" ".planning/config.json（删除失败，请手动处理）"
            }
        }
    }
    # 删 .planning/（仅剩空目录时删除）
    if ($DryRun) {
        Write-Act "废弃" ".planning/（迁移完成后删除）"
    } else {
        $rest = @(Get-ChildItem -LiteralPath $planningPath -Force)
        $restFiles = @($rest | Where-Object { -not $_.PSIsContainer })
        if ($restFiles.Count -eq 0) {
            if (Remove-PathForce $planningPath) {
                $stat.discarded++; Write-Act "废弃" ".planning/（已删除）"
            } else {
                Write-Act "保留" ".planning/（删除失败，请手动处理）"
            }
        } else {
            Write-Act "保留" ".planning/（仍有 $($restFiles.Count) 个文件未迁移，保留）"
        }
    }
}

# 工具残留清理（统一动作，执行时删除）
foreach ($residual in @(".opencode", ".lingma", ".claude", ".playwright", ".playwright-cli")) {
    $resPath = Join-Path $projectRoot $residual
    if (Test-Path $resPath) {
        if ($DryRun) {
            Write-Act "废弃" "$residual/（工具残留，执行时删除）"
        } else {
            if (Remove-PathForce $resPath) {
                $stat.discarded++; Write-Act "废弃" "$residual/（已删除）"
            } else {
                Write-Act "保留" "$residual/（删除失败，请手动处理）"
            }
        }
    }
}
$opencodeJson = Join-Path $projectRoot "opencode.json"
if (Test-Path $opencodeJson) {
    if ($DryRun) {
        Write-Act "废弃" "opencode.json（工具残留，执行时删除）"
    } else {
        if (Remove-PathForce $opencodeJson) {
            $stat.discarded++; Write-Act "废弃" "opencode.json（已删除）"
        } else {
            Write-Act "保留" "opencode.json（删除失败，请手动处理）"
        }
    }
}

# 工具工作数据归档 → .ai.log/（统一动作）
foreach ($archiveItem in @(".sisyphus", ".continue-here.md")) {
    $ap = Join-Path $projectRoot $archiveItem
    if (Test-Path $ap) { Move-Into $ap (Join-Path $projectRoot ".ai.log") }
}

# ===== 退休清单（工具自身的退休件：命中即删除）=====
# 清单来自 data/.retired.txt，登记"曾由本工具分发、现已退休"的项目内路径；
# 第三方工具残留由上面的清理段负责，两类不混用。只删清单写明的路径本身，不删父目录。
$retiredNames = @()                                    # 已退休路径的顶层名，供保留清单去重
$retiredListFile = Join-Path $templateDir ".retired.txt"
if (Test-Path $retiredListFile) {
    foreach ($line in [System.IO.File]::ReadAllLines($retiredListFile, [System.Text.Encoding]::UTF8)) {
        $rel = $line.Trim()
        if ($rel -eq "" -or $rel.StartsWith("#")) { continue }   # 跳过注释与空行
        $rel = $rel.Replace('/', '\')                            # 清单统一用正斜杠书写
        $retiredNames += ($rel -split '\\')[0]
        $target = Join-Path $projectRoot $rel
        $exists = $false
        try { $exists = Test-Path -LiteralPath $target -ErrorAction Stop }
        catch { Write-Act "保留" "$rel（无法访问，请手动处理）"; continue }   # 权限被拒：显式报出，不静默
        if (!$exists) { continue }                               # 项目里没有该退休件，静默跳过
        if ($DryRun) {
            Write-Act "废弃" "$rel（已退休，执行时删除）"
        } else {
            if (Remove-PathForce $target) {
                $stat.discarded++; Write-Act "废弃" "$rel（已退休，已删除）"
            } else {
                Write-Act "保留" "$rel（退休项删除失败，请手动处理）"
            }
        }
    }
}

# ===== 旧结构检测（仅警告，不迁移、不删除、不改名）=====
# 新版编号规约要求产物为 <编号>[-<名称>]/ 目录 + 主文件；旧版是平铺文件 + 中心表。
# 本工具不做迁移（迁移涉及业务数据重排），只在升级时提示，由人工决定。
$legacyHits = @()
foreach ($prefix in @("FX", "JH", "CS")) {
    $prefixDir = Join-Path $projectRoot $prefix
    if (Test-Path $prefixDir) {
        $flatMd = @(Get-ChildItem -LiteralPath $prefixDir -Filter "*.md" -File -ErrorAction SilentlyContinue |
                    Where-Object { $_.Name -match '^\d' })   # 旧版平铺产物形如 1.xxx.md；README/基线 等不算
        if ($flatMd.Count -gt 0) { $legacyHits += "$prefix/ 下有 $($flatMd.Count) 个平铺 .md 文件" }
    }
}
if (Test-Path (Join-Path $projectRoot "JH\STATUS.md")) { $legacyHits += "JH/STATUS.md 存在" }
if (Test-Path (Join-Path $projectRoot ".ai.memory\编号.md")) { $legacyHits += ".ai.memory/编号.md 存在" }
if ($legacyHits.Count -gt 0) {
    Write-Act "警告" "检测到旧版编号结构（$($legacyHits -join '；')）"
    Write-Act "警告" "新版要求 <编号>[-<名称>]/ 目录 + 主文件；本工具不迁移，请人工决定是否整理"
}

# ===== 保留清单：未定义处理项逐一写明（不静默）=====
$handledNames = @{}
foreach ($n in ($overwriteFiles + $appendOnlyFiles + $projectDirs)) { $handledNames[($n -split '/')[0]] = $true }
foreach ($n in $retiredNames) { $handledNames[$n] = $true }     # 退休清单已处理的顶层名不算"未定义项"
$handledNames[".gitignore"] = $true
$handledNames["AGENTS.环境.md"] = $true
$handledNames[".git"] = $true
if ($wsName) { $handledNames[$wsName] = $true }
$handledNames["项目.code-workspace"] = $true
$handledNames[".planning"] = $true
$handledNames[".ruler"] = $true
$handledNames[".opencode"] = $true
$handledNames[".lingma"] = $true
$handledNames[".claude"] = $true
$handledNames[".playwright"] = $true
$handledNames[".playwright-cli"] = $true
$handledNames[".sisyphus"] = $true
$handledNames[".continue-here.md"] = $true
$handledNames[".agents"] = $true
$handledNames["opencode.json"] = $true
if (Test-Path (Join-Path $projectRoot ".ruler")) {
    foreach ($n in $rulerDirs) { $handledNames[$n] = $true }
    foreach ($n in $rulerFiles) { $handledNames[$n] = $true }
}
foreach ($l in $letters) { $handledNames[$l] = $true }
$keptCount = 0
foreach ($item in Get-ChildItem -LiteralPath $projectRoot -Force) {
    if (-not $handledNames.ContainsKey($item.Name)) {
        $keptCount++
        Write-Act "保留" "$($item.Name)（未定义处理，业务数据保留）"
    }
}

# .agents 内除 skills 外的内容逐项报「保留」；.agents/skills 整目录直接忽略
$agentsDir = Join-Path $projectRoot ".agents"
if (Test-Path $agentsDir) {
    foreach ($en in @(Get-ChildItem -LiteralPath $agentsDir -Force)) {
        if ($en.Name -eq "skills") { continue }
        $keptCount++
        Write-Act "保留" ".agents/$($en.Name)（非预设内容，保留）"
    }
}

# ===== git init（创建态/无 .git 时）=====
if (!(Test-Path (Join-Path $projectRoot ".git"))) {
    if ($DryRun) {
        Write-Act "计划" "git init（创建仓库）"
    } else {
        Write-Host ""
        Write-Host "正在初始化 Git 仓库..."
        git init
        if ($LASTEXITCODE -ne 0) {
            Write-Error "git init 失败"
            exit $LASTEXITCODE
        }
    }
}

# ===== 汇总 =====
Write-Host ""
Write-Host ("汇总：新增 {0} / 更新(覆盖) {1} / 跳过 {2} / 迁移 {3} / 废弃 {4}" -f $stat.added, $stat.updated, $stat.skipped, $migratedCount, $stat.discarded)
if ($stat.added -eq 0 -and $stat.updated -eq 0 -and $stat.discarded -eq 0) {
    Write-Host "无需变更（幂等）"
}

# ===== 变更日志（执行模式写 .log/）=====
if (-not $DryRun -and $logLines.Count -gt 0) {
    $logDir = Join-Path $projectRoot ".log"
    if (!(Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir | Out-Null }
    $logFile = Join-Path $logDir ("升级日志-" + (Get-Date -Format "yyyyMMdd-HHmmss") + ".md")
    $logContent = @("# use-all 变更日志", "", "> 时间：$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')", "> 模式：$mode", "> 作者：$scriptAuthorText", "") + $logLines
    $logContent | Out-File -LiteralPath $logFile -Encoding utf8
    Write-Host ""
    Write-Host "变更日志: $logFile"
}

Write-Host ""
if ($DryRun) {
    Write-Host "DryRun 完成：以上为将执行的动作，未修改任何文件。"
    Write-Host "完整执行（全自动）：use-all <项目名>"
} else {
    Write-Host "完成。模板来源: $templateDir"
}
