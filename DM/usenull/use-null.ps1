<#
================================================================================
 use-null.ps1 — 项目极简骨架（只建结构，不含完整规则/文件夹说明）
================================================================================
 用法：
   .\use-null -n <项目名>             # 在当前目录创建极简骨架，项目名=名字（替换 项目.code-workspace 中的"项目"）
   .\use-null -n <项目名> -DryRun     # 只报告将执行的动作，不修改任何文件
   .\use-null -v                      # 显示当前版本号后退出
   .\use-null -h                      # 显示本帮助后退出
   .\use-null                         # 缺省项目名 = "项目"
 只做六件事：
   1. 目录骨架：.ai.log FX DM WD JH ZY CS GZ
   2. desktop.ini：FX DM WD JH ZY CS GZ 七个目录（设隐藏+系统属性，使显示名生效）
   3. AGENTS.md（极简语言规则，来自 data/AGENTS.极简.md）
   4. <项目名>.code-workspace
   5. .gitignore（由模板 .gitignore.bak 生成）
   6. AGENTS.环境.md（检测本机环境生成；内容相同则跳过）
 不做（需要时再跑 use-all 补齐）：
   AGENTS.代码风格规范.md 等完整规则、CLAUDE.md、各目录 README 说明、opencode.json、
   .log 目录、.agents/skills 目录（不处理）、Agent 启动器（仅 use-all 分发）、旧体系迁移清理。
 变更日志：写入项目 .ai.log/骨架日志-<时间戳>.md。
 写入策略：幂等只增——已存在的目录/文件一律跳过，绝不覆盖。
   唯一例外：AGENTS.环境.md 是生成物，执行时按本机环境重写；不要手工编辑该文件。
 作者：Eden <2864416415@qq.com>
 参数：
   -n, -Name     项目名（替换 workspace 文件名中的"项目"，如 -n ABC → ABC.code-workspace）
   -d, -DryRun   只出报告不动文件（由用户显式发起）
   -v, -Version  显示当前版本号（裸版本号）后退出
   -h, -Help     显示本帮助后退出
================================================================================
#>
param(
    [Alias("n")][string]$Name,     # -n <项目名>：替换 项目.code-workspace 中的"项目"
    [switch]$DryRun,        # 只出报告，不动任何文件（由用户显式发起）
    [Alias("v")][switch]$Version,   # -v/-version 显示版本号后退出
    [switch]$Help           # -h/-help 显示帮助后退出（前缀缩写自动绑定）
)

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
# 项目根 = 当前目录（use-null 在项目根运行；-n 只是命名，不涉及路径）
$projectRoot = (Get-Item (Get-Location)).FullName

# ===== 目录常量：与 use-all.ps1 同名同值，改这里要同步 use-all.ps1 =====
$projectDirs = @(".ai.log", "FX", "DM", "WD", "JH", "ZY", "CS", "GZ")   # 8 个；.log 不由 use-null 创建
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

$stat = @{ added = 0; updated = 0; skipped = 0 }
$migratedCount = 0
$logLines = @()
$apply = -not $DryRun   # DryRun 时只报告，不修改任何文件

function Write-Act($mark, $msg) {
    $line = "  [$mark] $msg"
    Write-Host $line
    $script:logLines += $line
}

Write-Host ""
Write-Host "use-null V$scriptVersion：极简骨架模式" $(if ($DryRun) { "（DryRun：仅报告，不修改）" })
Write-Host "作者：$scriptAuthorText"
Write-Host ""

# ===== 1. 目录骨架 =====
foreach ($dirName in $projectDirs) {
    $dirPath = Join-Path $projectRoot $dirName
    if (!(Test-Path $dirPath)) {
        if ($apply) { New-Item -ItemType Directory -Path $dirPath | Out-Null }
        $stat.added++; Write-Act "新增" "$dirName/"
    } else {
        $stat.skipped++; Write-Act "跳过" "$dirName/（已有，保留）"
    }
}

# ===== 2. desktop.ini（缺才建；建后设隐藏+系统属性，所在目录加只读位）=====
foreach ($dirName in $desktopIniDirs) {
    $srcIni = Join-Path $templateDir "$dirName\desktop.ini"
    $dirPath = Join-Path $projectRoot $dirName
    $dstIni = Join-Path $dirPath "desktop.ini"
    if (!(Test-Path $srcIni)) { continue }
    if (!(Test-Path $dirPath)) {
        if ($apply) { New-Item -ItemType Directory -Path $dirPath | Out-Null }
    }
    if (!(Test-Path $dstIni)) {
        if ($apply) { Copy-Item -LiteralPath $srcIni -Destination $dstIni -Force }
        $stat.added++; Write-Act "新增" "$dirName/desktop.ini"
        if ($apply) {
            attrib +h +s $dstIni
            attrib +r $dirPath
        }
    } else {
        $stat.skipped++; Write-Act "跳过" "$dirName/desktop.ini（已有，保留）"
        if ($apply) { attrib +r $dirPath }
    }
}

# ===== 3. AGENTS.md（极简语言规则；缺才建，已有不动）=====
$agentsDst = Join-Path $projectRoot "AGENTS.md"
$agentsSrc = Join-Path $templateDir "AGENTS.极简.md"
if (!(Test-Path $agentsDst)) {
    if (Test-Path $agentsSrc) {
        if ($apply) { Copy-Item -LiteralPath $agentsSrc -Destination $agentsDst -Force }
        $stat.added++; Write-Act "新增" "AGENTS.md（极简语言规则）"
    }
} else {
    $stat.skipped++; Write-Act "跳过" "AGENTS.md（已有，保留）"
}

# ===== 4. .gitignore（缺才建）=====
$gitignoreDst = Join-Path $projectRoot ".gitignore"
if (!(Test-Path $gitignoreDst)) {
    $gitignoreSrc = Join-Path $templateDir ".gitignore.bak"
    if (Test-Path $gitignoreSrc) {
        if ($apply) { Copy-Item -LiteralPath $gitignoreSrc -Destination $gitignoreDst -Force }
        $stat.added++; Write-Act "新增" ".gitignore（由模板 .gitignore.bak 生成）"
    }
} else {
    $stat.skipped++; Write-Act "跳过" ".gitignore（已有，保留）"
}

# ===== 5. <项目名>.code-workspace（-n 命名；已有任意 workspace 保留自定义）=====
$wsTemplate = Join-Path $templateDir "项目.code-workspace"
$wsName = if ($Name) { "$Name.code-workspace" } else { "项目.code-workspace" }
$wsDst = Join-Path $projectRoot $wsName
$wsDefault = Join-Path $projectRoot "项目.code-workspace"
$existingWs = @(Get-ChildItem -LiteralPath $projectRoot -Filter "*.code-workspace" -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne $wsName -and $_.Name -ne "项目.code-workspace" })
if ($existingWs.Count -gt 0) {
    $stat.skipped++; Write-Act "跳过" "$wsName（已有 $($existingWs[0].Name)，保留自定义，不新增）"
} elseif (Test-Path $wsDst) {
    $stat.skipped++; Write-Act "跳过" "$wsName（已有）"
} elseif ($Name -and (Test-Path $wsDefault)) {
    if ($apply) { Move-Item -LiteralPath $wsDefault -Destination $wsDst -Force }
    $migratedCount++; Write-Act "迁移" "项目.code-workspace → $wsName（改项目名）"
} elseif (Test-Path $wsTemplate) {
    if ($apply) { Copy-Item -LiteralPath $wsTemplate -Destination $wsDst -Force }
    $stat.added++; Write-Act "新增" $wsName
}

# ===== 6. AGENTS.环境.md（检测本机环境生成；内容相同则跳过）=====
# 唯一一处会覆盖已有文件的地方：该文件是生成物，手工编辑会在下次执行时被刷新。
$envDocDst = Join-Path $projectRoot "AGENTS.环境.md"
$envDocStatus = Update-EnvDoc -TemplatePath $envDocTemplate -DestinationPath $envDocDst `
    -ProjectRoot $projectRoot -ToolName "use-null" -ToolVersion $scriptVersion `
    -ToolAuthorName $scriptAuthor.Name -ToolAuthorEmail $scriptAuthor.Email -DryRun:$DryRun
switch ($envDocStatus) {
    "新增" { $stat.added++; Write-Act "新增" "AGENTS.环境.md（按本机环境生成）" }
    "覆盖" { $stat.updated++; Write-Act "覆盖" "AGENTS.环境.md（按本机环境重新生成）" }
    "跳过" { $stat.skipped++; Write-Act "跳过" "AGENTS.环境.md（环境未变化）" }
    default { Write-Act "警告" "AGENTS.环境.md 生成失败：$envDocStatus" }
}

# ===== 保留清单：本命令不创建/不修改的东西逐项写明（不静默）=====
$handledNames = @{}
foreach ($n in $projectDirs) { $handledNames[$n] = $true }
$handledNames[".gitignore"] = $true
$handledNames["AGENTS.md"] = $true
$handledNames["AGENTS.环境.md"] = $true
$handledNames[".git"] = $true
$handledNames[$wsName] = $true
$handledNames["项目.code-workspace"] = $true
foreach ($item in Get-ChildItem -LiteralPath $projectRoot -Force) {
    if (-not $handledNames.ContainsKey($item.Name)) {
        Write-Act "保留" "$($item.Name)（本命令不创建/不修改）"
    }
}

# ===== git init（无 .git 时）=====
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
Write-Host ("汇总：新增 {0} / 更新 {1} / 迁移 {2} / 跳过 {3}" -f $stat.added, $stat.updated, $migratedCount, $stat.skipped)
if ($stat.added -eq 0 -and $stat.updated -eq 0 -and $migratedCount -eq 0) {
    Write-Host "无需变更（幂等）"
}

# ===== 变更日志（执行模式写 .ai.log/）=====
if (-not $DryRun -and $logLines.Count -gt 0) {
    $logDir = Join-Path $projectRoot ".ai.log"
    if (!(Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir | Out-Null }
    $logFile = Join-Path $logDir ("骨架日志-" + (Get-Date -Format "yyyyMMdd-HHmmss") + ".md")
    $logContent = @("# use-null 变更日志", "", "> 时间：$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')", "> 模式：极简骨架", "> 作者：$scriptAuthorText", "> 骨架：8 目录 + AGENTS.md + AGENTS.环境.md + 7 desktop.ini + workspace + .gitignore", "") + $logLines
    $logContent | Out-File -LiteralPath $logFile -Encoding utf8
    Write-Host ""
    Write-Host "变更日志: $logFile"
}

Write-Host ""
if ($DryRun) {
    Write-Host "DryRun 完成：以上为将执行的动作，未修改任何文件。"
    Write-Host "完整执行：use-null <项目名>"
} else {
    Write-Host "完成。模板来源: $templateDir"
    Write-Host "变更日志在 .ai.log/；需要完整规则与技能：在同一目录再跑 use-all 补齐。"
}
