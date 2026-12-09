<#
================================================================================
 Agent.ps1 — CLI Agent 检测与启动（共享库）
================================================================================
 本文件只提供函数，不单独分发；入口是 use-all.ps1 的 -StartAgent 模式。
 项目根的 启动Agent.cmd 只负责切到项目目录，并调用 PATH 中的 use-all。
 作者：Eden <2864416415@qq.com>
================================================================================
#>

# Git Bash / MSYS 终端按 UTF-8 读取输出；Windows 控制台保持系统代码页（通常 936）。
# 仅在明确处于 MSYS 环境时切换，避免影响原生 Windows 控制台。
if ($env:MSYSTEM) {
    try {
        [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
    } catch {
        # 输出被重定向等场景下可能无法设置，忽略即可
    }
}

# ===== Agent 注册表 =====
# 增删 Agent 只需改这里；Commands 按优先级排列，命中第一个可用项即采用。
# Key 是稳定标识，Name 用于菜单显示，Commands 是 PATH 中的命令名。
# ExcludePathFragments 可选：路径包含这些片段的命中会被跳过（如 VS Code 的 copilot-shim）。
$script:AgentDefinitions = @(
    [pscustomobject]@{ Key = "claude";      Name = "Claude Code";          Commands = @("claude", "claude-code") }
    [pscustomobject]@{ Key = "codex";       Name = "OpenAI Codex CLI";     Commands = @("codex") }
    [pscustomobject]@{ Key = "antigravity"; Name = "Antigravity";          Commands = @("antigravity", "antigravity-cli") }
    [pscustomobject]@{ Key = "opencode";    Name = "OpenCode（v1 / v2）";   Commands = @("opencode", "opencode2") }
    [pscustomobject]@{ Key = "pi";          Name = "Pi";                   Commands = @("pi") }
    [pscustomobject]@{ Key = "gemini";      Name = "Gemini CLI";           Commands = @("gemini") }
    [pscustomobject]@{ Key = "qwen";        Name = "Qwen Code";            Commands = @("qwen") }
    [pscustomobject]@{ Key = "aider";       Name = "Aider";                Commands = @("aider") }
    [pscustomobject]@{ Key = "cursor";      Name = "Cursor Agent";         Commands = @("cursor-agent") }
    [pscustomobject]@{ Key = "copilot";     Name = "GitHub Copilot CLI";   Commands = @("copilot"); ExcludePathFragments = @("\copilot-shim\") }
    [pscustomobject]@{ Key = "crush";       Name = "Crush";                Commands = @("crush") }
    [pscustomobject]@{ Key = "goose";       Name = "Goose";                Commands = @("goose") }
    [pscustomobject]@{ Key = "amp";         Name = "Amp";                  Commands = @("amp") }
    [pscustomobject]@{ Key = "cline";       Name = "Cline";                Commands = @("cline") }
)

$script:AgentHelp = @'
================================================================================
 启动Agent — 自动检测并启动本机 CLI Agent
================================================================================
 用法：
   .\启动Agent                     # 自动检测；仅一个直接启动，多个弹出选择
   .\启动Agent -List               # 只列出检测结果，不启动
   .\启动Agent -Agent claude       # 指定启动（key / 显示名 / 序号）
   .\启动Agent -v                  # 显示套件版本号后退出
   .\启动Agent -h                  # 显示本帮助后退出
 说明：
   - 入口是项目根的 启动Agent.cmd；它调用 PATH 中的 use-all -StartAgent。
   - 因此本机必须能直接运行 use-all（PATH 中有 use-all.cmd）。
   - 只检测 PATH 中可执行的常用 Agent：Claude Code、Codex、Antigravity、
     OpenCode（v1/v2）、Pi、Gemini CLI、Qwen Code、Aider、Cursor Agent、
     GitHub Copilot CLI、Crush、Goose、Amp、Cline。
   - VS Code 自带的 copilot-shim 会被忽略；只有 PATH 中独立的
     GitHub Copilot CLI 才会被识别。
   - 恰好一个：在当前窗口直接启动；多个：列出并让用户选择。
   - 当前目录不变，Agent 在当前目录启动（通常在项目根双击运行）。
   - 启动器由 use-all 生成；use-null 不生成。
 作者：Eden <2864416415@qq.com>
 参数：
   -List          只列出检测结果，不启动
   -Agent <名称>  指定 Agent（key / 显示名 / 序号）
   -v, -Version   显示版本号后退出
   -h, -Help      显示帮助后退出
   其余参数       原样传给被启动的 Agent；Agent 自身参数若与本启动器同名，
                  放在 `--` 之后（例如 .\启动Agent -Agent claude -- --resume）
================================================================================
'@

function Show-AgentHelp {
    Write-Host $script:AgentHelp.Trim()
}

# 排除已知的“启动垫片”路径：它们不是 Agent 本体。
# 例如 VS Code 的 bin\copilot-shim\copilot.exe 只是转调 GitHub Copilot CLI，
# 本机未安装 CLI 本体时运行会报错，不能当作可用 Agent。
function Test-AgentPathExcluded {
    param($Definition, [string]$Path)

    if (-not $Definition.ExcludePathFragments) { return $false }
    foreach ($fragment in @($Definition.ExcludePathFragments)) {
        if ([string]::IsNullOrEmpty($fragment)) { continue }
        if ($Path.IndexOf($fragment, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
            return $true
        }
    }
    return $false
}

# 只接受 PATH 中的可执行程序或脚本，避免把同名函数/别名误判为 Agent。
function Get-AgentCandidates {
    $found = New-Object System.Collections.ArrayList
    $seenPaths = @{}

    foreach ($definition in $script:AgentDefinitions) {
        foreach ($commandName in $definition.Commands) {
            $commands = @(Get-Command -Name $commandName -CommandType Application, ExternalScript -ErrorAction SilentlyContinue)
            if ($commands.Count -eq 0) { continue }

            # 逐个检查 PATH 命中项：跳过被排除的垫片路径，继续尝试后面的命中，
            # 避免垫片排在真正 CLI 前面时漏检。
            $entry = $null
            $fullPath = $null
            foreach ($candidate in $commands) {
                $path = [string]$candidate.Path
                if (-not $path) { $path = [string]$candidate.Source }
                if (-not $path) { continue }

                try {
                    $candidatePath = [IO.Path]::GetFullPath($path)
                } catch {
                    continue
                }
                if (-not $candidatePath) { continue }
                if (Test-AgentPathExcluded -Definition $definition -Path $candidatePath) { continue }

                $entry = $candidate
                $fullPath = $candidatePath
                break
            }
            if (-not $entry) { continue }

            # 同一可执行文件被多个命令名指向时，只保留第一个
            $pathKey = $fullPath.ToLowerInvariant()
            if ($seenPaths.ContainsKey($pathKey)) { break }
            $seenPaths[$pathKey] = $true

            [void]$found.Add([pscustomobject]@{
                Key     = $definition.Key
                Name    = $definition.Name
                Command = $commandName
                Path    = $fullPath
            })
            break
        }
    }

    return $found
}

function Show-AgentList {
    param($Agents)

    Write-Host ""
    Write-Host ("检测到 {0} 个可用的 CLI Agent：" -f $Agents.Count)
    for ($i = 0; $i -lt $Agents.Count; $i++) {
        $item = $Agents[$i]
        Write-Host ("  [{0}] {1}" -f ($i + 1), $item.Name)
        Write-Host ("      命令: {0}" -f $item.Command)
        Write-Host ("      路径: {0}" -f $item.Path)
    }
}

function Find-Agent {
    param($Agents, [string]$Query)

    if ([string]::IsNullOrWhiteSpace($Query)) { return $null }
    $text = $Query.Trim()

    # 支持直接输入菜单序号
    $number = 0
    if ([int]::TryParse($text, [ref]$number)) {
        if ($number -ge 1 -and $number -le $Agents.Count) { return $Agents[$number - 1] }
        return $null
    }

    foreach ($item in $Agents) {
        if ($item.Key -eq $text -or $item.Name -eq $text -or $item.Command -eq $text) {
            return $item
        }
    }
    return $null
}

function Start-AgentProcess {
    param($AgentInfo, [string[]]$ForwardArgs, [Parameter(Mandatory = $true)][ref]$ExitCode)

    Write-Host ""
    Write-Host ("启动 {0}（{1}）..." -f $AgentInfo.Name, $AgentInfo.Command)
    Write-Host ("工作目录: {0}" -f (Get-Location).Path)
    Write-Host ""

    # 直接在当前控制台调用，不新开窗口；Agent 退出后把退出码写回 ref。
    # 不用 return 返回退出码：Agent 自身的标准输出也会进入管道，和返回值混在一起。
    $global:LASTEXITCODE = 0
    try {
        & $AgentInfo.Path @ForwardArgs
    } catch {
        Write-Host ("启动失败: {0}" -f $_.Exception.Message)
        $ExitCode.Value = 1
        return
    }

    $code = 0
    if ($null -ne $LASTEXITCODE) {
        try { $code = [int]$LASTEXITCODE } catch { $code = 0 }
    }
    $ExitCode.Value = $code
}

function Show-NoAgent {
    Write-Host "未检测到可用的 CLI Agent。"
    $names = ($script:AgentDefinitions | ForEach-Object { $_.Name }) -join "、"
    Write-Host ("支持：{0}。" -f $names)
    Write-Host "请先安装，并确认对应命令在 PATH 中。"
}

# 入口函数：解析启动器自己的参数，其余原样转发给 Agent。
# 退出码通过 ref 写回；函数本身不返回退出码，避免与 Agent 的标准输出混进同一管道。
function Invoke-AgentLauncher {
    param(
        [string[]]$Arguments = @(),
        [string]$SuiteVersion = "",
        [Parameter(Mandatory = $true)][ref]$ExitCode
    )

    $ExitCode.Value = 0
    $selectedAgent = $null
    $listOnly = $false
    $showVersion = $false
    $showHelp = $false
    $forwardArgs = @()

    $rawArgs = @($Arguments)
    $index = 0
    while ($index -lt $rawArgs.Count) {
        $token = [string]$rawArgs[$index]
        if ($token -eq "") { $index++; continue }

        if ($token -eq "--") {
            if ($index + 1 -lt $rawArgs.Count) {
                $forwardArgs += @($rawArgs[($index + 1)..($rawArgs.Count - 1)])
            }
            break
        }

        if ($token -match '^(-a|-agent)=(.*)$') {
            $selectedAgent = $Matches[2]
            $index++
            continue
        }

        if ($token -match '^(-a|-agent)$') {
            if ($index + 1 -ge $rawArgs.Count) {
                Write-Host "参数 -Agent 缺少值。"
                $ExitCode.Value = 1
                return
            }
            $selectedAgent = [string]$rawArgs[$index + 1]
            $index += 2
            continue
        }

        if ($token -match '^(-l|-list|--list)$') {
            $listOnly = $true
            $index++
            continue
        }

        if ($token -match '^(-v|-version|--version)$') {
            $showVersion = $true
            $index++
            continue
        }

        if ($token -match '^(-h|-help|--help)$') {
            $showHelp = $true
            $index++
            continue
        }

        # 其余参数（包括 Agent 自身的 -xxx）原样保留
        $forwardArgs += $token
        $index++
    }

    if ($showHelp) { Show-AgentHelp; $ExitCode.Value = 0; return }
    if ($showVersion) { Write-Host $SuiteVersion; $ExitCode.Value = 0; return }

    $agents = @(Get-AgentCandidates)

    if ($listOnly) {
        if ($agents.Count -eq 0) {
            Show-NoAgent
            $ExitCode.Value = 1
            return
        }
        Show-AgentList -Agents $agents
        $ExitCode.Value = 0
        return
    }

    if ($agents.Count -eq 0) {
        Show-NoAgent
        $ExitCode.Value = 1
        return
    }

    if ($selectedAgent) {
        $selected = Find-Agent -Agents $agents -Query $selectedAgent
        if ($null -eq $selected) {
            Write-Host ("未找到 Agent：{0}" -f $selectedAgent)
            Show-AgentList -Agents $agents
            $ExitCode.Value = 1
            return
        }
        Start-AgentProcess -AgentInfo $selected -ForwardArgs $forwardArgs -ExitCode $ExitCode
        return
    }

    # 只有一个：直接在当前窗口启动，不弹菜单。
    if ($agents.Count -eq 1) {
        Start-AgentProcess -AgentInfo $agents[0] -ForwardArgs $forwardArgs -ExitCode $ExitCode
        return
    }

    # 多个：列出并让用户选择。
    Show-AgentList -Agents $agents
    Write-Host ""
    Write-Host "请输入序号启动（直接回车取消）："

    while ($true) {
        try {
            $choice = Read-Host "序号"
        } catch {
            Write-Host "无法读取输入，已取消。"
            $ExitCode.Value = 1
            return
        }

        if ([string]::IsNullOrWhiteSpace($choice)) {
            Write-Host "已取消。"
            $ExitCode.Value = 0
            return
        }

        $selected = Find-Agent -Agents $agents -Query $choice
        if ($null -ne $selected) {
            Start-AgentProcess -AgentInfo $selected -ForwardArgs $forwardArgs -ExitCode $ExitCode
            return
        }

        Write-Host ("无效输入，请输入 1-{0}，或直接回车取消。" -f $agents.Count)
    }
}
