<#
================================================================================
 EnvDoc.ps1 — 开发环境检测与 AGENTS.环境.md 生成（use-all / use-null 共用）
================================================================================
 职责：
   1. Get-EnvFacts        采集当前 Windows 机器环境（OS / 内存 / 显存 / 代码页 / Shell / 终端 / 工具链 / Maven / 全局技能）
   2. Expand-EnvTemplate  渲染模板（{{KEY}}、{{#if KEY}}…{{/if}}、{{#unless KEY}}…{{/unless}}）
   3. Update-EnvDoc       比较并写入目标文件（内容相同则跳过，保持幂等）
 模板：data/AGENTS.环境.md（含占位符与条件块，渲染后才写入项目根）
 兼容：Windows 7 / 10 / 11；PowerShell 5.1+（Windows 7 需先安装 WMF 5.1）
 作者：Eden <2864416415@qq.com>
================================================================================
#>

# ---------------------------------------------------------------------------
# 基础工具
# ---------------------------------------------------------------------------

# 布尔判断：空串、0、False 视为假；其余非空值视为真
function Test-EnvTruthy {
    param($Value)
    if ($null -eq $Value) { return $false }
    if ($Value -is [bool]) { return $Value }
    $s = [string]$Value
    return -not ($s -eq "" -or $s -eq "0" -or $s -eq "False" -or $s -eq "false")
}

# 取多行文本的第一行非空内容
function Get-EnvFirstLine {
    param([string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return "" }
    foreach ($line in ($Text -split "`r?`n")) {
        if ($line.Trim() -ne "") { return $line.Trim() }
    }
    return ""
}

# 安全获取可执行命令的路径；只接受 Application / ExternalScript，避免把别名或函数体当路径
function Get-EnvCommandPath {
    param([string]$Name)
    try {
        $cmd = Get-Command $Name -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -eq $cmd) { return "" }
        if ($cmd.CommandType -ne "Application" -and $cmd.CommandType -ne "ExternalScript") { return "" }
        if ($cmd.PSObject.Properties["Path"] -and $cmd.Path) { return [string]$cmd.Path }
        if ($cmd.PSObject.Properties["Definition"] -and $cmd.Definition) { return [string]$cmd.Definition }
        return ""
    } catch {
        return ""
    }
}

# 执行命令并合并捕获 stdout/stderr；失败返回空串
function Invoke-EnvCapture {
    param([string]$FilePath, [string[]]$Arguments)
    if (-not $FilePath) { return "" }
    if ($null -eq $Arguments) { $Arguments = @() }
    try {
        $out = & $FilePath @Arguments 2>&1
        $lines = @()
        foreach ($item in $out) {
            if ($null -ne $item) { $lines += ([string]$item) }
        }
        return (($lines -join "`n").Trim())
    } catch {
        return ""
    }
}

# 安全读取注册表值；键或值不存在时返回 $null
function Get-EnvRegistryValue {
    param([string]$Path, [string]$Name)
    try {
        $item = Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop
        return $item.$Name
    } catch {
        return $null
    }
}

# 代码页编号 → 常用名称
function Get-EnvCodePageName {
    param([string]$CodePage)
    switch ($CodePage) {
        "936"   { return "GBK" }
        "54936" { return "GB18030" }
        "950"   { return "Big5" }
        "65001" { return "UTF-8" }
        "1200"  { return "UTF-16LE" }
        "1252"  { return "Windows-1252" }
        "437"   { return "OEM-US" }
        "20127" { return "US-ASCII" }
        "932"   { return "Shift-JIS" }
        "949"   { return "韩文" }
        default {
            if ($CodePage) { return "代码页 $CodePage" }
            return "未知"
        }
    }
}

# 从可能混有警告文本的输出中截取 JSON 主体（vp 等工具可能向 stderr 写提示）
function Get-EnvJsonText {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return "" }
    $start = $Text.IndexOf("{")
    $end = $Text.LastIndexOf("}")
    if ($start -lt 0 -or $end -le $start) { return "" }
    return $Text.Substring($start, $end - $start + 1)
}

# 安全读取 JSON 文件（找不到或解析失败返回 $null）
function Get-EnvJsonFile {
    param([string]$Path)
    try {
        if (-not (Test-Path -LiteralPath $Path)) { return $null }
        $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
        return ($raw | ConvertFrom-Json)
    } catch {
        return $null
    }
}

# 读取技能的调用名：优先 SKILL.md frontmatter 的 name，缺失时回退目录名
function Get-EnvSkillName {
    param([string]$SkillDir)
    if (-not $SkillDir) { return "" }
    $dirName = Split-Path -Leaf $SkillDir
    $skillMd = Join-Path $SkillDir "SKILL.md"
    if (-not (Test-Path -LiteralPath $skillMd -PathType Leaf)) { return "" }

    try {
        $text = [System.IO.File]::ReadAllText($skillMd, [System.Text.Encoding]::UTF8)
    } catch {
        return $dirName
    }

    # 只解析文件开头的 frontmatter，避免正文中的 name: 误命中
    $front = [regex]::Match($text, '(?s)\A\s*---\s*\r?\n(.*?)\r?\n---')
    if ($front.Success) {
        $m = [regex]::Match($front.Groups[1].Value, '(?m)^\s*name\s*:\s*(.+?)\s*$')
        if ($m.Success) {
            $name = $m.Groups[1].Value.Trim().Trim([char[]]@('"', "'"))
            if ($name) { return $name }
        }
    }
    return $dirName
}

# 扫描常见全局技能目录，返回去重并排序后的技能调用名
function Get-EnvGlobalSkillNames {
    param([string]$UserProfile)

    $roots = @()
    if ($UserProfile) {
        $roots += (Join-Path $UserProfile ".claude\skills")
        $roots += (Join-Path $UserProfile ".agents\skills")
        $roots += (Join-Path $UserProfile ".dsh\skills")
        $roots += (Join-Path $UserProfile ".deepseek\skills")
        $roots += (Join-Path $UserProfile ".copilot\skills")
        $roots += (Join-Path $UserProfile ".codex\skills")
        $roots += (Join-Path $UserProfile ".gemini\skills")
        $roots += (Join-Path $UserProfile ".qwen\skills")
        $roots += (Join-Path $UserProfile ".opencode\skills")
        $roots += (Join-Path $UserProfile ".config\opencode\skills")
        $roots += (Join-Path $UserProfile ".pi\agent\skills")
        $roots += (Join-Path $UserProfile ".cursor\skills")
        $roots += (Join-Path $UserProfile ".lingma\skills")
        $roots += (Join-Path $UserProfile ".trae-cn\skills")
        $roots += (Join-Path $UserProfile ".cc-switch\skills")
    }
    if ($env:CLAUDE_CONFIG_DIR) { $roots += (Join-Path $env:CLAUDE_CONFIG_DIR "skills") }
    if ($env:CODEX_HOME) { $roots += (Join-Path $env:CODEX_HOME "skills") }
    if ($env:XDG_CONFIG_HOME) { $roots += (Join-Path $env:XDG_CONFIG_HOME "opencode\skills") }

    $names = New-Object System.Collections.ArrayList
    $seen = @{}
    foreach ($root in $roots) {
        if (-not $root) { continue }
        if (-not (Test-Path -LiteralPath $root -PathType Container)) { continue }
        foreach ($item in @(Get-ChildItem -LiteralPath $root -Force -ErrorAction SilentlyContinue | Sort-Object Name)) {
            # 符号链接目录也按普通目录处理；SKILL.md 存在即视为技能
            $skillName = Get-EnvSkillName $item.FullName
            if (-not $skillName) { continue }
            $key = $skillName.ToLowerInvariant()
            if ($seen.ContainsKey($key)) { continue }
            $seen[$key] = $true
            [void]$names.Add($skillName)
        }
    }
    return @($names | Sort-Object { $_.ToLowerInvariant() })
}

# 工具检测结果 → Markdown 表格单元
function Format-EnvToolCell {
    param([bool]$Found, [string]$Version, [string]$Path)
    if (-not $Found) { return "未检测到" }
    $safePath = $Path -replace '\|', '\|'
    if ($Version) { return ('`' + $Version + '`（`' + $safePath + '`）') }
    return ('已安装（`' + $safePath + '`）')
}

# 读取 JDK 根目录信息：优先解析 release 文件，缺失时回退 java -version
function Get-EnvJdkInfo {
    param([string]$JdkHome)
    if (-not $JdkHome) { return $null }
    $javaExe = Join-Path $JdkHome "bin\java.exe"
    if (-not (Test-Path -LiteralPath $javaExe)) { return $null }

    $type = "JRE"
    if (Test-Path -LiteralPath (Join-Path $JdkHome "bin\javac.exe")) { $type = "JDK" }
    if ((Split-Path -Leaf $JdkHome) -eq "jbr") { $type = "JBR" }

    $version = ""
    $vendor = ""
    $releasePath = Join-Path $JdkHome "release"
    if (Test-Path -LiteralPath $releasePath) {
        try {
            $releaseText = Get-Content -LiteralPath $releasePath -Raw -Encoding UTF8
            $m = [regex]::Match($releaseText, 'JAVA_VERSION="([^"]+)"')
            if ($m.Success) { $version = $m.Groups[1].Value }
            $m = [regex]::Match($releaseText, 'IMPLEMENTOR="([^"]+)"')
            if ($m.Success) { $vendor = $m.Groups[1].Value }
        } catch { }
    }

    if (-not $version) {
        $line = Get-EnvFirstLine (Invoke-EnvCapture $javaExe @("-version"))
        if ($line -match 'version\s+"([^"]+)"') { $version = $Matches[1] }
        if (-not $vendor -and $line -match '\(([^)]+)\)') { $vendor = $Matches[1] }
    }

    return [pscustomobject]@{
        Home    = $JdkHome
        Version = $version
        Vendor  = $vendor
        Type    = $type
    }
}

# 加入 JDK 候选：按规范化路径去重，路径必须包含 bin\java.exe
function Add-EnvJdkCandidate {
    param($List, [hashtable]$Seen, [string]$JdkHome, [string]$Source)
    if (-not $JdkHome) { return }
    try {
        $full = [IO.Path]::GetFullPath($JdkHome).TrimEnd('\')
    } catch {
        return
    }
    if (-not $full) { return }
    $key = $full.ToLowerInvariant()
    if ($Seen.ContainsKey($key)) { return }

    $info = Get-EnvJdkInfo -JdkHome $full
    if ($null -eq $info) { return }
    $info | Add-Member -NotePropertyName Source -NotePropertyValue $Source
    $Seen[$key] = $true
    [void]$List.Add($info)
}

# 读取 Maven 版本：优先 lib\maven-core-*.jar 文件名，缺失时执行 mvn -v
function Get-EnvMavenVersion {
    param([string]$MavenHome)
    if (-not $MavenHome) { return "" }

    $libDir = Join-Path $MavenHome "lib"
    if (Test-Path -LiteralPath $libDir) {
        $coreJars = @(Get-ChildItem -LiteralPath $libDir -Filter "maven-core-*.jar" -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notmatch '-(sources|javadoc)\.jar$' } |
            Sort-Object Name)
        if ($coreJars.Count -gt 0 -and $coreJars[0].Name -match '^maven-core-(.+)\.jar$') { return $Matches[1] }
    }

    $mvnCmd = Join-Path $MavenHome "bin\mvn.cmd"
    if (-not (Test-Path -LiteralPath $mvnCmd)) { $mvnCmd = Join-Path $MavenHome "bin\mvn" }
    if (Test-Path -LiteralPath $mvnCmd) {
        $line = Get-EnvFirstLine (Invoke-EnvCapture $mvnCmd @("-v"))
        if ($line -match 'Apache Maven\s+([^\s]+)') { return $Matches[1] }
    }
    return ""
}

# 加入 Maven 候选：按规范化路径去重，路径必须包含 bin\mvn.cmd 或 bin\mvn
function Add-EnvMavenCandidate {
    param($List, [hashtable]$Seen, [string]$MavenHome, [string]$Source)
    if (-not $MavenHome) { return }
    try {
        $full = [IO.Path]::GetFullPath($MavenHome).TrimEnd('\')
    } catch {
        return
    }
    if (-not $full) { return }
    $key = $full.ToLowerInvariant()
    if ($Seen.ContainsKey($key)) { return }

    $hasMvn = (Test-Path -LiteralPath (Join-Path $full "bin\mvn.cmd")) -or
              (Test-Path -LiteralPath (Join-Path $full "bin\mvn"))
    if (-not $hasMvn) { return }

    $Seen[$key] = $true
    [void]$List.Add([pscustomobject]@{
        Home    = $full
        Version = (Get-EnvMavenVersion -MavenHome $full)
        Source  = $Source
    })
}

# 读取 CIM/WMI 实例；优先 Get-CimInstance，失败时回退 Get-WmiObject
function Get-EnvCimInstance {
    param([string]$ClassName)
    try {
        return @(Get-CimInstance -ClassName $ClassName -ErrorAction Stop)
    } catch {
        try {
            return @(Get-WmiObject -Class $ClassName -ErrorAction Stop)
        } catch {
            return @()
        }
    }
}

# 字节数 → GB/MB 文本（固定小数点，避免区域设置影响文档）
function Format-EnvBytesSize {
    param([uint64]$Bytes)
    if ($Bytes -le 0) { return "" }
    $invariant = [System.Globalization.CultureInfo]::InvariantCulture
    if ($Bytes -ge 1GB) {
        return (([double]$Bytes / 1GB).ToString("0.0", $invariant) + " GB")
    }
    if ($Bytes -ge 1MB) {
        return (([double]$Bytes / 1MB).ToString("0", $invariant) + " MB")
    }
    return ($Bytes.ToString($invariant) + " B")
}

# SMBIOS 内存类型编号 → 名称
function Get-EnvMemoryTypeName {
    param($Type)
    $map = @{
        20 = "DDR"; 21 = "DDR2"; 22 = "DDR2 FB-DIMM"; 24 = "DDR3"; 25 = "FBD2";
        26 = "DDR4"; 27 = "LPDDR"; 28 = "LPDDR2"; 29 = "LPDDR3"; 30 = "LPDDR4";
        31 = "逻辑非易失内存"; 32 = "HBM"; 33 = "HBM2"; 34 = "DDR5"; 35 = "LPDDR5"; 36 = "HBM3"
    }
    $key = 0
    [void][int]::TryParse([string]$Type, [ref]$key)
    if ($map.ContainsKey($key)) { return $map[$key] }
    return ""
}

# 显卡显存映射：DriverDesc → 字节数（注册表 qwMemorySize 比 WMI AdapterRAM 可靠）
function Get-EnvGpuVramMap {
    $map = @{}
    $classKey = "HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}"
    if (-not (Test-Path -LiteralPath $classKey)) { return $map }
    foreach ($sub in @(Get-ChildItem -LiteralPath $classKey -ErrorAction SilentlyContinue)) {
        if ($sub.PSChildName -notmatch '^\d{4}$') { continue }
        $props = Get-ItemProperty -LiteralPath $sub.PSPath -ErrorAction SilentlyContinue
        if (-not $props) { continue }
        $desc = [string]$props.DriverDesc
        if (-not $desc) { continue }

        $bytes = [uint64]0
        $qw = $props.'HardwareInformation.qwMemorySize'
        $dw = $props.'HardwareInformation.MemorySize'
        if ($null -ne $qw) { try { $bytes = [uint64]$qw } catch { } }
        if ($bytes -le 0 -and $null -ne $dw) { try { $bytes = [uint64]$dw } catch { } }
        if ($bytes -le 0) { continue }

        $key = $desc.ToLowerInvariant()
        if (-not $map.ContainsKey($key)) { $map[$key] = $bytes }
    }
    return $map
}

# ---------------------------------------------------------------------------
# 环境事实采集
# ---------------------------------------------------------------------------

function Get-EnvFacts {
    param(
        [string]$ProjectRoot,
        [string]$ToolName,
        [string]$ToolVersion,
        [string]$ToolAuthorName,
        [string]$ToolAuthorEmail
    )

    $facts = @{}

    # --- 操作系统（注册表；Win7 起字段齐全，Win10/11 增加 UBR / ReleaseId）---
    $cvPath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion"
    $productName = [string](Get-EnvRegistryValue $cvPath "ProductName")
    $currentVersion = [string](Get-EnvRegistryValue $cvPath "CurrentVersion")   # 6.1 / 6.3 / 10.0
    $currentBuild = [string](Get-EnvRegistryValue $cvPath "CurrentBuild")       # 7601 / 18363 / 22631
    if (-not $currentBuild) { $currentBuild = [string](Get-EnvRegistryValue $cvPath "CurrentBuildNumber") }
    $ubr = Get-EnvRegistryValue $cvPath "UBR"
    $releaseId = [string](Get-EnvRegistryValue $cvPath "DisplayVersion")        # Win10 20H2+ / Win11
    if (-not $releaseId) { $releaseId = [string](Get-EnvRegistryValue $cvPath "ReleaseId") }
    $csdVersion = [string](Get-EnvRegistryValue $cvPath "CSDVersion")           # Win7 SP1

    $buildNum = 0
    [void][int]::TryParse($currentBuild, [ref]$buildNum)
    $isServer = ($productName -match "Server")
    $isWin11 = ((-not $isServer) -and ($buildNum -ge 22000))
    $isWin10 = ((-not $isServer) -and (-not $isWin11) -and ($buildNum -ge 10240))
    $isLegacy = (($buildNum -gt 0) -and ($buildNum -lt 10240))

    # 显示名：优先用注册表 ProductName；Win11 的 ProductName 常仍写 "Windows 10"，按 Build 纠正
    $osDisplayName = $productName
    if (-not $osDisplayName) {
        if ($buildNum -ge 22000) { $osDisplayName = "Windows 11" }
        elseif ($buildNum -ge 10240) { $osDisplayName = "Windows 10" }
        elseif ($buildNum -eq 7601) { $osDisplayName = "Windows 7" }
        elseif ($buildNum -eq 9200) { $osDisplayName = "Windows 8" }
        elseif ($buildNum -eq 9600) { $osDisplayName = "Windows 8.1" }
        else { $osDisplayName = "Windows（未知版本）" }
    }
    if ($isWin11 -and ($osDisplayName -match "Windows 10")) {
        $osDisplayName = $osDisplayName -replace "Windows 10", "Windows 11"
    }

    # 版本号：Windows 10/11 的 CurrentVersion 仍写作 6.3，需按 Build 纠正为 10.0.<Build>[.<UBR>]
    if ($buildNum -ge 10240) { $osVersion = "10.0." + $currentBuild }
    elseif ($currentVersion -and $currentBuild) { $osVersion = $currentVersion + "." + $currentBuild }
    elseif ($currentBuild) { $osVersion = $currentBuild }
    else { $osVersion = "未知" }
    if ($null -ne $ubr -and [string]$ubr -ne "") { $osVersion = $osVersion + "." + [string]$ubr }

    $osRelease = ""
    if ($releaseId) { $osRelease = $releaseId }
    elseif ($csdVersion) { $osRelease = $csdVersion }

    # 架构：32 位进程跑在 64 位系统上时，以 PROCESSOR_ARCHITEW6432 为准
    $archRaw = [string]$env:PROCESSOR_ARCHITECTURE
    if ($env:PROCESSOR_ARCHITEW6432) { $archRaw = [string]$env:PROCESSOR_ARCHITEW6432 }
    $archDisplay = switch ($archRaw) {
        "AMD64" { "64 位 (AMD64)" }
        "ARM64" { "64 位 (ARM64)" }
        "x86"   { "32 位 (x86)" }
        default { if ($archRaw) { $archRaw } else { "未知架构" } }
    }
    $osType = switch ($archRaw) {
        "AMD64" { "x64-based PC" }
        "ARM64" { "ARM64-based PC" }
        "x86"   { "x86-based PC" }
        default { if ($archRaw) { "$archRaw-based PC" } else { "未知" } }
    }

    $facts["OS_DISPLAY_NAME"] = $osDisplayName
    $facts["OS_ARCH"] = $archDisplay
    $facts["OS_VERSION"] = $osVersion
    $facts["OS_RELEASE"] = $osRelease
    $facts["OS_TYPE"] = $osType
    $facts["IS_WIN11"] = $isWin11
    $facts["IS_WIN10"] = $isWin10
    $facts["IS_LEGACY_WINDOWS"] = $isLegacy
    $facts["IS_WINDOWS_SERVER"] = $isServer

    # --- 物理内存 / 显卡显存（写入操作系统一节）---
    $memoryModules = @(Get-EnvCimInstance "Win32_PhysicalMemory")
    $memoryTotalBytes = [uint64]0
    $memoryModuleCount = 0
    $memoryGroupCounts = @{}
    $memoryModuleSpecs = @()
    foreach ($memModule in $memoryModules) {
        $capBytes = [uint64]0
        try { $capBytes = [uint64]$memModule.Capacity } catch { }
        if ($capBytes -le 0) { continue }
        $memoryTotalBytes += $capBytes
        $memoryModuleCount++

        $typeRaw = $memModule.SMBIOSMemoryType
        if (-not $typeRaw -or [int]$typeRaw -eq 0) { $typeRaw = $memModule.MemoryType }
        $typeName = Get-EnvMemoryTypeName $typeRaw

        $speedValue = 0
        try {
            if ($memModule.ConfiguredClockSpeed) { $speedValue = [int]$memModule.ConfiguredClockSpeed }
        } catch { }
        if ($speedValue -le 0) {
            try {
                if ($memModule.Speed) { $speedValue = [int]$memModule.Speed }
            } catch { }
        }

        $memoryModuleSpecs += [pscustomobject]@{
            SizeBytes = $capBytes
            TypeName  = $typeName
            Speed     = $speedValue
        }

        $groupLabel = Format-EnvBytesSize $capBytes
        if ($typeName -and $speedValue -gt 0) { $groupLabel += " " + $typeName + "-" + $speedValue }
        elseif ($typeName) { $groupLabel += " " + $typeName }
        elseif ($speedValue -gt 0) { $groupLabel += " " + $speedValue + " MT/s" }
        if (-not $groupLabel) { $groupLabel = "未知规格" }

        if ($memoryGroupCounts.ContainsKey($groupLabel)) {
            $memoryGroupCounts[$groupLabel] = [int]$memoryGroupCounts[$groupLabel] + 1
        } else {
            $memoryGroupCounts[$groupLabel] = 1
        }
    }

    # 模块信息不可用时回退系统总内存
    if ($memoryTotalBytes -le 0) {
        $csInfo = @(Get-EnvCimInstance "Win32_ComputerSystem") | Select-Object -First 1
        if ($csInfo) {
            try { $memoryTotalBytes = [uint64]$csInfo.TotalPhysicalMemory } catch { }
        }
    }

    $memorySummary = ""
    if ($memoryTotalBytes -gt 0) {
        $memorySummary = Format-EnvBytesSize $memoryTotalBytes
        if ($memoryModuleCount -gt 0) {
            $sizes = @($memoryModuleSpecs | ForEach-Object { $_.SizeBytes } | Sort-Object -Unique)
            $types = @($memoryModuleSpecs | ForEach-Object { $_.TypeName } | Sort-Object -Unique)
            $speeds = @($memoryModuleSpecs | ForEach-Object { $_.Speed } | Sort-Object -Unique)

            $commonSpec = ""
            if ($sizes.Count -eq 1) {
                $commonType = ""
                if ($types.Count -eq 1) { $commonType = [string]$types[0] }
                $commonSpeed = 0
                if ($speeds.Count -eq 1) { $commonSpeed = [int]$speeds[0] }
                if ($commonType -and $commonSpeed -gt 0) { $commonSpec = $commonType + "-" + $commonSpeed }
                elseif ($commonType) { $commonSpec = $commonType }
                elseif ($commonSpeed -gt 0) { $commonSpec = $commonSpeed + " MT/s" }
            }

            if ($sizes.Count -eq 1 -and $memoryModuleCount -eq 1) {
                if ($commonSpec) { $memorySummary += "（1 条，" + $commonSpec + "）" }
                else { $memorySummary += "（1 条）" }
            } elseif ($sizes.Count -eq 1) {
                $moduleSizeText = Format-EnvBytesSize ([uint64]$sizes[0])
                $memorySummary += "（" + $memoryModuleCount + " 条 × " + $moduleSizeText
                if ($commonSpec) { $memorySummary += "，" + $commonSpec }
                $memorySummary += "）"
            } else {
                $memoryParts = @()
                foreach ($groupKey in @($memoryGroupCounts.Keys | Sort-Object)) {
                    $groupCount = [int]$memoryGroupCounts[$groupKey]
                    if ($groupCount -gt 1) { $memoryParts += ($groupKey + " ×" + $groupCount) }
                    else { $memoryParts += $groupKey }
                }
                if ($memoryParts.Count -gt 0) {
                    $memorySummary += "（" + $memoryModuleCount + " 条：" + ($memoryParts -join "、") + "）"
                }
            }
        }
    }
    $facts["HAS_MEMORY"] = ($memoryTotalBytes -gt 0)
    $facts["MEMORY_SUMMARY"] = $memorySummary

    # 显卡：名称 + 显存；注册表 qwMemorySize 优先（WMI AdapterRAM 为 UInt32，可能截断）
    $gpuControllers = @(Get-EnvCimInstance "Win32_VideoController")
    $gpuVramMap = Get-EnvGpuVramMap
    $gpuLines = @()
    $gpuSeen = @{}
    $virtualGpuPattern = 'Microsoft Basic Display|Microsoft Remote Display|Remote Display Adapter|Parsec|Virtual Display|Virtual Monitor|ToDesk|Sunlogin|Idd|Indirect Display'
    foreach ($gpu in $gpuControllers) {
        $gpuName = [string]$gpu.Name
        if (-not $gpuName) { continue }
        $gpuKey = $gpuName.ToLowerInvariant()
        if ($gpuSeen.ContainsKey($gpuKey)) { continue }

        $vramBytes = [uint64]0
        if ($gpuVramMap.ContainsKey($gpuKey)) { $vramBytes = [uint64]$gpuVramMap[$gpuKey] }
        if ($vramBytes -le 0) {
            try { $vramBytes = [uint64]$gpu.AdapterRAM } catch { }
            # 4294967295 是 UInt32 上限，通常表示 WMI 截断而非真实显存
            if ($vramBytes -eq [uint64]4294967295) { $vramBytes = 0 }
        }
        if ($vramBytes -le 0 -and ($gpuName -match $virtualGpuPattern)) { continue }
        $gpuSeen[$gpuKey] = $true

        $vramText = Format-EnvBytesSize $vramBytes
        if (-not $vramText) { $vramText = "未检测到" }
        $gpuLine = "  - **" + ($gpuName -replace '\|', '\|') + "**：显存 **" + $vramText + "**"
        $gpuDriver = [string]$gpu.DriverVersion
        if ($gpuDriver) { $gpuLine += "（驱动 ``" + ($gpuDriver -replace '\|', '\|') + "``）" }
        $gpuLines += $gpuLine
    }
    $facts["HAS_GPU"] = ($gpuLines.Count -gt 0)
    $facts["GPU_SUMMARY"] = ($gpuLines -join "`n")

    # --- 代码页 ---
    $nlsPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Nls\CodePage"
    $acp = [string](Get-EnvRegistryValue $nlsPath "ACP")
    $oem = [string](Get-EnvRegistryValue $nlsPath "OEMCP")
    $consoleCp = ""
    try { $consoleCp = [string]([Console]::OutputEncoding.CodePage) } catch { }
    $facts["ACP"] = $acp
    $facts["ACP_NAME"] = (Get-EnvCodePageName $acp)
    $facts["OEMCP"] = $oem
    $facts["CONSOLE_CP"] = $consoleCp
    $facts["CONSOLE_CP_NAME"] = (Get-EnvCodePageName $consoleCp)
    $facts["IS_ACP_UTF8"] = ($acp -eq "65001")

    # --- Bash（Git Bash / MSYS2 / Cygwin；跳过 WSL 的 System32\bash.exe）---
    $hasBash = $false
    $bashPath = ""
    $bashVersion = ""
    $bashRuntime = ""
    $bashLocale = ""
    $bashKind = ""

    $bashCandidates = @()
    $cmdBash = Get-EnvCommandPath "bash.exe"
    if ($cmdBash) { $bashCandidates += $cmdBash }
    if ($env:ProgramFiles) {
        $bashCandidates += (Join-Path $env:ProgramFiles "Git\bin\bash.exe")
        $bashCandidates += (Join-Path $env:ProgramFiles "Git\usr\bin\bash.exe")
    }
    $programFilesX86 = [Environment]::GetEnvironmentVariable("ProgramFiles(x86)")
    if ($programFilesX86) {
        $bashCandidates += (Join-Path $programFilesX86 "Git\bin\bash.exe")
        $bashCandidates += (Join-Path $programFilesX86 "Git\usr\bin\bash.exe")
    }
    if ($env:LOCALAPPDATA) {
        $bashCandidates += (Join-Path $env:LOCALAPPDATA "Programs\Git\bin\bash.exe")
        $bashCandidates += (Join-Path $env:LOCALAPPDATA "Programs\Git\usr\bin\bash.exe")
    }
    $bashCandidates += "C:\msys64\usr\bin\bash.exe"
    $bashCandidates += "C:\msys32\usr\bin\bash.exe"
    $bashCandidates += "C:\cygwin64\bin\bash.exe"
    $bashCandidates += "C:\cygwin\bin\bash.exe"

    foreach ($candidate in $bashCandidates) {
        if (-not $candidate) { continue }
        # WSL 的 bash.exe 不是 Git Bash/MSYS；且调用它可能挂起，直接跳过
        if ($candidate -match '\\System32\\bash\.exe$') { continue }
        if (-not (Test-Path -LiteralPath $candidate)) { continue }
        $ver = Get-EnvFirstLine (Invoke-EnvCapture $candidate @("--version"))
        # 双保险：版本行含 linux-gnu 也判定为 WSL
        $isWsl = ($ver -match "linux-gnu")
        if ($isWsl) { continue }
        $hasBash = $true
        $bashPath = $candidate
        $bashVersion = $ver
        if ($candidate -match '\\Git\\' -or $ver -match 'pc-msys') { $bashKind = "Git Bash" }
        elseif ($ver -match "cygwin") { $bashKind = "Cygwin bash" }
        elseif ($ver -match "msys") { $bashKind = "MSYS2 bash" }
        else { $bashKind = "bash" }
        $bashRuntime = Get-EnvFirstLine (Invoke-EnvCapture $candidate @("-c", "uname -srm 2>/dev/null || true"))
        if (-not $bashRuntime) { $bashRuntime = "未检测到" }
        if (-not $bashVersion) { $bashVersion = "未检测到" }

        # 用 `locale` 的输出提取 LANG / LC_ALL / LC_CTYPE
        # 只传单个单词参数，避免 PowerShell 5.1 向原生程序传递含引号/反斜杠的脚本时被改写
        $localeRaw = ""
        $localeOut = Invoke-EnvCapture $candidate @("-lc", "locale")
        $langValue = ""
        $lcAllValue = ""
        $lcCtypeValue = ""
        foreach ($line in ($localeOut -split "`r?`n")) {
            if ($line -match '^LANG=(.*)$') { $langValue = $Matches[1].Trim() }
            elseif ($line -match '^LC_ALL=(.*)$') { $lcAllValue = $Matches[1].Trim() }
            elseif ($line -match '^LC_CTYPE="?([^"]*)"?\s*$') { $lcCtypeValue = $Matches[1].Trim() }
        }
        if ($langValue) { $localeRaw = $langValue }
        elseif ($lcAllValue) { $localeRaw = $lcAllValue }
        elseif ($lcCtypeValue) { $localeRaw = $lcCtypeValue }
        if (-not $localeRaw) { $localeRaw = "未设置（由 bash 默认值决定）" }
        $bashLocale = $localeRaw
        break
    }

    $facts["HAS_BASH"] = $hasBash
    $facts["BASH_KIND"] = $bashKind
    $facts["BASH_PATH"] = $bashPath
    $facts["BASH_VERSION"] = $bashVersion
    $facts["BASH_RUNTIME"] = $bashRuntime
    $facts["BASH_LOCALE"] = $bashLocale
    $facts["BASH_UTF8_OK"] = ($hasBash -and ($bashLocale -match 'UTF-?8'))
    $facts["BASH_NOT_UTF8"] = ($hasBash -and (-not ($bashLocale -match 'UTF-?8')))

    # --- Git ---
    $gitPath = Get-EnvCommandPath "git.exe"
    if (-not $gitPath) { $gitPath = Get-EnvCommandPath "git" }
    $hasGit = [bool]$gitPath
    $gitVersion = ""
    $gitAutocrlf = ""
    if ($hasGit) {
        $gitVersion = Get-EnvFirstLine (Invoke-EnvCapture $gitPath @("--version"))
        if (-not $gitVersion) { $gitVersion = "未检测到" }
        $autocrlfRaw = Get-EnvFirstLine (Invoke-EnvCapture $gitPath @("-C", $ProjectRoot, "config", "--get", "core.autocrlf"))
        if ($autocrlfRaw) { $gitAutocrlf = $autocrlfRaw } else { $gitAutocrlf = "未设置（默认 false）" }
    }
    $facts["HAS_GIT"] = $hasGit
    $facts["GIT_PATH"] = $gitPath
    $facts["GIT_VERSION"] = $gitVersion
    $facts["GIT_AUTOCRLF"] = $gitAutocrlf
    $facts["GIT_AUTOCRLF_TRUE"] = ($gitAutocrlf -eq "true")

    # --- PowerShell 7（pwsh）---
    $pwshPath = Get-EnvCommandPath "pwsh.exe"
    if (-not $pwshPath) { $pwshPath = Get-EnvCommandPath "pwsh" }
    $hasPwsh7 = [bool]$pwshPath
    $pwshVersion = ""
    if ($hasPwsh7) {
        $pwshVersion = Get-EnvFirstLine (Invoke-EnvCapture $pwshPath @("-NoProfile", "-Command", '$PSVersionTable.PSVersion.ToString()'))
        if (-not $pwshVersion) { $pwshVersion = "未检测到" }
    }
    $facts["HAS_PWSH7"] = $hasPwsh7
    $facts["PWSH7_PATH"] = $pwshPath
    $facts["PWSH7_VERSION"] = $pwshVersion

    # --- Windows PowerShell（powershell.exe）---
    $powershellPath = Get-EnvCommandPath "powershell.exe"
    $hasPowershell = [bool]$powershellPath
    $ps5Version = ""
    $currentEdition = ""
    if ($PSVersionTable.ContainsKey("PSEdition")) { $currentEdition = [string]$PSVersionTable["PSEdition"] }
    if ($hasPowershell -and ($currentEdition -ne "Core")) {
        # 当前进程就是 Windows PowerShell，直接取自身版本，避免多起一个进程
        $ps5Version = [string]$PSVersionTable["PSVersion"]
    } elseif ($hasPowershell) {
        $ps5Raw = Get-EnvFirstLine (Invoke-EnvCapture $powershellPath @("-NoProfile", "-Command", '$PSVersionTable.PSVersion.ToString()'))
        if ($ps5Raw) { $ps5Version = $ps5Raw }
    }
    if (-not $ps5Version) { $ps5Version = "未检测到" }
    $ps5Major = 0
    if ($ps5Version -match '^\s*(\d+)') { $ps5Major = [int]$Matches[1] }
    $ps5SupportsAnd = ($hasPowershell -and ($ps5Major -ge 7))
    # 本工具按 PowerShell 5.1+ 验证；5.0 及以下视为过低
    $ps5TooOld = $false
    if ($hasPowershell -and ($ps5Major -gt 0)) {
        if ($ps5Major -lt 5) {
            $ps5TooOld = $true
        } elseif ($ps5Major -eq 5) {
            $ps5Minor = 0
            $ps5Parts = $ps5Version.Split('.')
            if ($ps5Parts.Length -gt 1) { [void][int]::TryParse($ps5Parts[1], [ref]$ps5Minor) }
            if ($ps5Minor -lt 1) { $ps5TooOld = $true }
        }
    }
    $facts["HAS_POWERSHELL"] = $hasPowershell
    $facts["POWERSHELL_PATH"] = $powershellPath
    $facts["PS5_VERSION"] = $ps5Version
    $facts["PS5_SUPPORTS_AND"] = $ps5SupportsAnd
    $facts["PS5_NO_AND"] = ($hasPowershell -and (-not $ps5SupportsAnd))
    $facts["PS5_TOO_OLD"] = $ps5TooOld

    # --- Viteplus（Vite+ 统一 Web 工具链）---
    # 全局 vp CLI 与项目内 vite-plus 依赖分别检测：前者管运行时/包管理器，后者记录项目工具链版本
    $vpPath = Get-EnvCommandPath "vp.exe"
    if (-not $vpPath) { $vpPath = Get-EnvCommandPath "vp" }
    $hasVp = [bool]$vpPath
    $vpCliVersion = ""
    $vpVersion = ""
    $vpScope = ""
    $vpHome = ""
    $vpNodeVersion = ""
    $vpNodeSource = ""
    $vpNodeMode = ""
    $vpNodePath = ""
    $vpTools = ""
    if ($hasVp) {
        # 全局 CLI 版本：输出形如 "vp v1.9.0"
        $vpVersionRaw = Get-EnvFirstLine (Invoke-EnvCapture $vpPath @("--version"))
        if ($vpVersionRaw -match 'v?(\d+\.\d+\.\d+[^\s]*)') { $vpCliVersion = $Matches[1] }

        # 当前生效工具链（全局或项目本地）及其内置工具版本
        $tcRaw = Get-EnvJsonText (Invoke-EnvCapture $vpPath @("toolchain", "--json"))
        if ($tcRaw) {
            try {
                $tc = $tcRaw | ConvertFrom-Json
                if ($tc.source) {
                    $vpVersion = [string]$tc.source.vitePlusVersion
                    $rawScope = [string]$tc.source.scope
                    if ($rawScope -eq "global") { $vpScope = "全局" }
                    elseif ($rawScope -eq "project") { $vpScope = "项目本地" }
                    else { $vpScope = $rawScope }
                }
                $toolMap = @{}
                foreach ($node in @($tc.nodes)) {
                    if ($node -and $node.id) { $toolMap[[string]$node.id] = [string]$node.version }
                }
                # 只挑对日常使用最有参考价值的几项，避免把整棵依赖树塞进说明
                $toolParts = @()
                foreach ($pair in @(@("vite", "Vite"), @("rolldown", "Rolldown"), @("vitest", "Vitest"), @("oxlint", "Oxlint"), @("oxfmt", "Oxfmt"))) {
                    $vpToolVersion = $toolMap[$pair[0]]
                    if ($vpToolVersion) { $toolParts += ($pair[1] + " " + $vpToolVersion) }
                }
                if ($toolParts.Count -gt 0) { $vpTools = $toolParts -join " / " }
            } catch { }
        }
        if (-not $vpVersion) { $vpVersion = $vpCliVersion }

        # 托管的 Node.js 运行时（vp env 的输出为 JSON，便于稳定解析）
        $vpEnvRaw = Get-EnvJsonText (Invoke-EnvCapture $vpPath @("env", "current", "--json"))
        if ($vpEnvRaw) {
            try {
                $vpEnv = $vpEnvRaw | ConvertFrom-Json
                if ($vpEnv.node) {
                    $vpNodeVersion = [string]$vpEnv.node.version
                    $vpNodeSource = [string]$vpEnv.node.source
                    $vpNodeMode = [string]$vpEnv.node.mode
                    $vpNodePath = [string]$vpEnv.node.bin_path
                }
            } catch { }
        }

        # 安装目录：优先 VP_HOME，其次由 vp 可执行文件路径推导，最后回退到默认目录
        $vpHome = [string]$env:VP_HOME
        if (-not $vpHome) {
            $vpBinDir = Split-Path -Parent $vpPath
            if ((Split-Path -Leaf $vpBinDir) -eq "bin") { $vpHome = Split-Path -Parent $vpBinDir }
        }
        if (-not $vpHome) {
            $defaultVpHome = Join-Path ([Environment]::GetFolderPath("UserProfile")) ".vite-plus"
            if (Test-Path -LiteralPath $defaultVpHome) { $vpHome = $defaultVpHome }
        }
        if (-not $vpScope) { $vpScope = "未知" }
        if (-not $vpCliVersion) { $vpCliVersion = "未检测到" }
        if (-not $vpVersion) { $vpVersion = $vpCliVersion }
        if (-not $vpHome) { $vpHome = "未检测到" }
        if (-not $vpNodeVersion) {
            $vpNodeVersion = "未检测到"
            $vpNodeSource = "—"
            $vpNodeMode = "—"
        }
        if (-not $vpTools) { $vpTools = "未检测到" }
    }
    $facts["HAS_VITEPLUS"] = $hasVp
    $facts["VITEPLUS_PATH"] = $vpPath
    $facts["VITEPLUS_CLI_VERSION"] = $vpCliVersion
    $facts["VITEPLUS_VERSION"] = $vpVersion
    $facts["VITEPLUS_SCOPE"] = $vpScope
    $facts["VITEPLUS_HOME"] = $vpHome
    $facts["VITEPLUS_NODE_VERSION"] = $vpNodeVersion
    $facts["VITEPLUS_NODE_SOURCE"] = $vpNodeSource
    $facts["VITEPLUS_NODE_MODE"] = $vpNodeMode
    $facts["VITEPLUS_NODE_PATH"] = $vpNodePath
    $facts["VITEPLUS_TOOLS"] = $vpTools
    $facts["TOOL_VITEPLUS"] = (Format-EnvToolCell -Found $hasVp -Version $vpCliVersion -Path $vpPath)

    # 项目内 vite-plus 依赖：仅在检测到全局 vp 时采集，未安装 vp 的机器整节隐藏
    $hasVpLocal = $false
    $vpLocalDeclared = ""
    $vpLocalInstalled = ""
    $vpLocalNote = ""
    if ($hasVp) {
        $pkgJsonPath = Join-Path $ProjectRoot "package.json"
        if (Test-Path -LiteralPath $pkgJsonPath) {
            $pkg = Get-EnvJsonFile $pkgJsonPath
            if ($pkg) {
                foreach ($section in @("dependencies", "devDependencies", "optionalDependencies", "peerDependencies")) {
                    $sectionProp = $pkg.PSObject.Properties[$section]
                    if ($sectionProp -and $sectionProp.Value) {
                        $depProp = $sectionProp.Value.PSObject.Properties["vite-plus"]
                        if ($depProp) { $vpLocalDeclared = [string]$depProp.Value; break }
                    }
                }
            }
            $localPkgPath = Join-Path $ProjectRoot "node_modules\vite-plus\package.json"
            $localPkg = Get-EnvJsonFile $localPkgPath
            if ($localPkg -and $localPkg.version) { $vpLocalInstalled = [string]$localPkg.version }

            $hasVpLocal = [bool]($vpLocalDeclared -or $vpLocalInstalled)
            if ($vpLocalDeclared -and $vpLocalInstalled) {
                $vpLocalNote = "已声明 ``vite-plus``：``$vpLocalDeclared``（已安装 ``$vpLocalInstalled``）"
            } elseif ($vpLocalInstalled) {
                $vpLocalNote = "已安装 ``vite-plus``：``$vpLocalInstalled``（package.json 未声明）"
            } elseif ($vpLocalDeclared) {
                $vpLocalNote = "package.json 已声明 ``vite-plus``：``$vpLocalDeclared``（尚未安装）"
            } else {
                $vpLocalNote = "package.json 未声明 ``vite-plus``"
            }
        } else {
            $vpLocalNote = "无 ``package.json``"
        }
    }
    $facts["HAS_VITEPLUS_LOCAL"] = $hasVpLocal
    $facts["VITEPLUS_LOCAL_DECLARED"] = $vpLocalDeclared
    $facts["VITEPLUS_LOCAL_VERSION"] = $vpLocalInstalled
    $facts["VITEPLUS_LOCAL_NOTE"] = $vpLocalNote

    # --- Java / JDK ---
    # 三类来源：PATH / 环境变量、IDEA 常见目录（~/.jdks、内置 JBR）、独立安装常见目录
    $jdkList = New-Object System.Collections.ArrayList
    $jdkSeen = @{}
    $javaEnvLines = @()
    $javaEnvConfigured = 0
    $javaPath = ""
    $javaActiveVersion = ""
    $javaActiveVendor = ""

    # PATH 中的 java.exe（可能不止一个）
    $pathJavaCommands = @(Get-Command "java.exe" -All -ErrorAction SilentlyContinue)
    foreach ($javaCmd in $pathJavaCommands) {
        if (-not $javaCmd) { continue }
        $cmdPath = ""
        if ($javaCmd.PSObject.Properties["Path"]) { $cmdPath = [string]$javaCmd.Path }
        if (-not $cmdPath) { continue }
        if (-not $javaPath) { $javaPath = $cmdPath }
        $homeFromPath = Split-Path -Parent (Split-Path -Parent $cmdPath)
        Add-EnvJdkCandidate -List $jdkList -Seen $jdkSeen -JdkHome $homeFromPath -Source "PATH"
    }

    # 当前 PATH 中 java 的版本（release 文件优先，失败再执行 java -version）
    if ($javaPath) {
        $activeHome = Split-Path -Parent (Split-Path -Parent $javaPath)
        $activeInfo = Get-EnvJdkInfo -JdkHome $activeHome
        if ($activeInfo) {
            $javaActiveVersion = [string]$activeInfo.Version
            $javaActiveVendor = [string]$activeInfo.Vendor
        }
        if (-not $javaActiveVersion) {
            $javaVersionLine = Get-EnvFirstLine (Invoke-EnvCapture $javaPath @("-version"))
            if ($javaVersionLine -match 'version\s+"([^"]+)"') { $javaActiveVersion = $Matches[1] }
        }
    }

    # 环境变量：JAVA_HOME / JDK_HOME / JAVA_HOME_*（后者常见于 CI 与多版本配置）
    $javaEnvNames = @("JAVA_HOME", "JDK_HOME")
    $extraJavaEnv = @(Get-ChildItem Env: -ErrorAction SilentlyContinue | Where-Object { $_.Name -like "JAVA_HOME_*" } | Sort-Object Name)
    foreach ($envItem in $extraJavaEnv) {
        if ($javaEnvNames -notcontains $envItem.Name) { $javaEnvNames += $envItem.Name }
    }
    foreach ($envName in $javaEnvNames) {
        $envValue = [Environment]::GetEnvironmentVariable($envName)
        if (-not $envValue) { continue }
        $javaEnvConfigured++

        # 环境变量可能带首尾空白或引号，先规整再判断
        $envValue = ([string]$envValue).Trim().Trim('"')
        $normalized = $envValue
        try { $normalized = [IO.Path]::GetFullPath($envValue).TrimEnd('\') } catch { }
        $hasJavaExe = $false
        if (Test-Path -LiteralPath $normalized) {
            if (Test-Path -LiteralPath (Join-Path $normalized "bin\java.exe")) { $hasJavaExe = $true }
        }

        if ($hasJavaExe) {
            $javaEnvLines += ('- `' + $envName + '` = `' + $normalized + '`（有效）')
            Add-EnvJdkCandidate -List $jdkList -Seen $jdkSeen -JdkHome $normalized -Source ("环境变量 " + $envName)
        } elseif (Test-Path -LiteralPath $normalized) {
            $javaEnvLines += ('- `' + $envName + '` = `' + $normalized + '`（不是有效 JDK：缺少 `bin\java.exe`）')
        } else {
            $javaEnvLines += ('- `' + $envName + '` = `' + $normalized + '`（目录不存在）')
        }
    }
    if ($javaEnvLines.Count -eq 0) {
        $javaEnvLines += '- 未配置 `JAVA_HOME` / `JDK_HOME` / `JAVA_HOME_*`'
    }

    # IDEA：下载的 JDK 默认放在 ~/.jdks
    $userProfilePath = [string]$env:USERPROFILE
    if (-not $userProfilePath) { $userProfilePath = [Environment]::GetFolderPath("UserProfile") }
    $ideaJdkRoot = Join-Path $userProfilePath ".jdks"
    if (Test-Path -LiteralPath $ideaJdkRoot) {
        foreach ($jdkDir in @(Get-ChildItem -LiteralPath $ideaJdkRoot -Directory -ErrorAction SilentlyContinue | Sort-Object Name)) {
            Add-EnvJdkCandidate -List $jdkList -Seen $jdkSeen -JdkHome $jdkDir.FullName -Source "IDEA .jdks"
        }
    }

    # IDEA / JetBrains 自带 JBR（系统安装、per-user 安装、Toolbox）
    $jbrPatterns = @()
    if ($env:ProgramFiles) { $jbrPatterns += (Join-Path $env:ProgramFiles "JetBrains\*\jbr") }
    $programFilesX86 = [Environment]::GetEnvironmentVariable("ProgramFiles(x86)")
    if ($programFilesX86) { $jbrPatterns += (Join-Path $programFilesX86 "JetBrains\*\jbr") }
    if ($env:LOCALAPPDATA) {
        $jbrPatterns += (Join-Path $env:LOCALAPPDATA "Programs\IntelliJ IDEA*\jbr")
        $jbrPatterns += (Join-Path $env:LOCALAPPDATA "JetBrains\Toolbox\apps\*\*\*\jbr")
    }
    foreach ($jbrPattern in $jbrPatterns) {
        foreach ($jbrDir in @(Get-ChildItem -Path $jbrPattern -Directory -ErrorAction SilentlyContinue)) {
            Add-EnvJdkCandidate -List $jdkList -Seen $jdkSeen -JdkHome $jbrDir.FullName -Source "JetBrains JBR"
        }
    }

    # 独立安装常见目录（Oracle / Adoptium / Corretto / Microsoft / Zulu / Liberica / Semeru / GraalVM 等）
    $standaloneRoots = @()
    if ($env:ProgramFiles) {
        $programFilesRoot = $env:ProgramFiles
        $standaloneRoots += @(
            @{ Path = (Join-Path $programFilesRoot "Java"); Source = "Program Files\Java" },
            @{ Path = (Join-Path $programFilesRoot "Eclipse Adoptium"); Source = "Eclipse Adoptium" },
            @{ Path = (Join-Path $programFilesRoot "Amazon Corretto"); Source = "Amazon Corretto" },
            @{ Path = (Join-Path $programFilesRoot "Microsoft\jdk-*"); Source = "Microsoft OpenJDK" },
            @{ Path = (Join-Path $programFilesRoot "Zulu"); Source = "Azul Zulu" },
            @{ Path = (Join-Path $programFilesRoot "BellSoft"); Source = "BellSoft Liberica" },
            @{ Path = (Join-Path $programFilesRoot "IBM\Semeru"); Source = "IBM Semeru" },
            @{ Path = (Join-Path $programFilesRoot "Semeru"); Source = "IBM Semeru" },
            @{ Path = (Join-Path $programFilesRoot "GraalVM"); Source = "GraalVM" },
            @{ Path = (Join-Path $programFilesRoot "AdoptOpenJDK"); Source = "AdoptOpenJDK" },
            @{ Path = (Join-Path $programFilesRoot "Dragonwell"); Source = "Alibaba Dragonwell" }
        )
    }
    if ($programFilesX86) {
        $standaloneRoots += @(
            @{ Path = (Join-Path $programFilesX86 "Java"); Source = "Program Files (x86)\Java" }
        )
    }
    if ($env:LOCALAPPDATA) {
        $standaloneRoots += @(
            @{ Path = (Join-Path $env:LOCALAPPDATA "Programs\Eclipse Adoptium"); Source = "Eclipse Adoptium（用户安装）" },
            @{ Path = (Join-Path $env:LOCALAPPDATA "Programs\Java"); Source = "Java（用户安装）" }
        )
    }
    $standaloneRoots += @(
        @{ Path = "C:\Java"; Source = "C:\Java" },
        @{ Path = "D:\Java"; Source = "D:\Java" }
    )

    foreach ($rootEntry in $standaloneRoots) {
        foreach ($rootItem in @(Get-Item -Path $rootEntry.Path -ErrorAction SilentlyContinue)) {
            if (-not $rootItem.PSIsContainer) { continue }
            if (Test-Path -LiteralPath (Join-Path $rootItem.FullName "bin\java.exe")) {
                Add-EnvJdkCandidate -List $jdkList -Seen $jdkSeen -JdkHome $rootItem.FullName -Source $rootEntry.Source
            } else {
                foreach ($childItem in @(Get-ChildItem -LiteralPath $rootItem.FullName -Directory -ErrorAction SilentlyContinue)) {
                    Add-EnvJdkCandidate -List $jdkList -Seen $jdkSeen -JdkHome $childItem.FullName -Source $rootEntry.Source
                }
            }
        }
    }

    $javaJdkCount = $jdkList.Count
    $javaJdkTable = ""
    if ($javaJdkCount -eq 0) {
        $javaJdkTable = "未在环境变量、IDEA 目录或常见安装目录中找到可用 JDK。"
    } else {
        $jdkRows = @()
        $jdkRows += "| 版本 / 厂商 | 类型 | 来源 | 路径 |"
        $jdkRows += "|------|------|------|------|"
        $maxJdkRows = 20
        $shownJdkRows = 0
        foreach ($jdkInfo in $jdkList) {
            if ($shownJdkRows -ge $maxJdkRows) { break }
            $jdkVersionCell = [string]$jdkInfo.Version
            if (-not $jdkVersionCell) { $jdkVersionCell = "—" }
            if ($jdkInfo.Vendor) { $jdkVersionCell = $jdkVersionCell + "（" + $jdkInfo.Vendor + "）" }
            $jdkVersionCell = $jdkVersionCell -replace '\|', '\|'
            $jdkPathCell = ([string]$jdkInfo.Home) -replace '\|', '\|'
            $jdkRows += ("| " + $jdkVersionCell + " | " + $jdkInfo.Type + " | " + $jdkInfo.Source + " | ``" + $jdkPathCell + "`` |")
            $shownJdkRows++
        }
        if ($javaJdkCount -gt $shownJdkRows) {
            $jdkRows += ("| … | | | 另有 " + ($javaJdkCount - $shownJdkRows) + " 个未列出 |")
        }
        $javaJdkTable = ($jdkRows -join "`n")
    }

    $javaSummaryLines = @()
    if ($javaPath) {
        $javaLine = '- `java`（PATH）：`' + $javaPath + '`'
        if ($javaActiveVersion) { $javaLine += "，版本 ``" + $javaActiveVersion + "``" }
        if ($javaActiveVendor) { $javaLine += "（" + $javaActiveVendor + "）" }
        $javaSummaryLines += $javaLine
    } else {
        $javaSummaryLines += '- `java` 不在 `PATH` 中'
    }
    $javacPath = Get-EnvCommandPath "javac.exe"
    $javacVersion = ""
    if ($javacPath) {
        $javacRaw = Get-EnvFirstLine (Invoke-EnvCapture $javacPath @("-version"))
        if ($javacRaw -match 'javac\s+([^\s]+)') { $javacVersion = $Matches[1] }
        elseif ($javacRaw) { $javacVersion = $javacRaw }
        $javacLine = '- `javac`（PATH）：`' + $javacPath + '`'
        if ($javacVersion) { $javacLine += "，版本 ``" + $javacVersion + "``" }
        $javaSummaryLines += $javacLine
    } else {
        $javaSummaryLines += '- `javac` 不在 `PATH` 中'
    }

    $hasJava = [bool]($javaPath -or ($javaEnvConfigured -gt 0) -or ($javaJdkCount -gt 0))
    $facts["HAS_JAVA"] = $hasJava
    $facts["JAVA_SUMMARY_LINES"] = ($javaSummaryLines -join "`n")
    $facts["JAVA_ENV_LINES"] = ($javaEnvLines -join "`n")
    $facts["JAVA_JDK_TABLE"] = $javaJdkTable
    $facts["JAVA_JDK_COUNT"] = $javaJdkCount
    $facts["JAVA_ACTIVE_VERSION"] = $javaActiveVersion

    $javaToolPath = $javaPath
    $javaToolVersion = $javaActiveVersion
    if (-not $javaToolPath -and $javaJdkCount -gt 0) { $javaToolPath = Join-Path $jdkList[0].Home "bin\java.exe" }
    if (-not $javaToolVersion -and $javaJdkCount -gt 0) { $javaToolVersion = [string]$jdkList[0].Version }
    if ($javaToolPath) {
        $facts["TOOL_JAVA"] = Format-EnvToolCell -Found $true -Version $javaToolVersion -Path $javaToolPath
    } else {
        $facts["TOOL_JAVA"] = "未检测到"
    }

    # --- Maven（与 Java/JDK 相邻）---
    $mavenList = New-Object System.Collections.ArrayList
    $mavenSeen = @{}
    $mavenEnvLines = @()
    $mavenEnvConfigured = 0

    # PATH 中的 mvn：由 <maven>\bin\mvn.cmd 反推 Maven Home
    $mvnPath = Get-EnvCommandPath "mvn.cmd"
    if (-not $mvnPath) { $mvnPath = Get-EnvCommandPath "mvn" }
    if ($mvnPath) {
        $mvnHomeFromPath = Split-Path -Parent (Split-Path -Parent $mvnPath)
        Add-EnvMavenCandidate -List $mavenList -Seen $mavenSeen -MavenHome $mvnHomeFromPath -Source "PATH"
    }

    # 环境变量：MAVEN_HOME / M2_HOME
    foreach ($envName in @("MAVEN_HOME", "M2_HOME")) {
        $envValue = [Environment]::GetEnvironmentVariable($envName)
        if (-not $envValue) { continue }
        $mavenEnvConfigured++

        $envValue = ([string]$envValue).Trim().Trim('"')
        $normalized = $envValue
        try { $normalized = [IO.Path]::GetFullPath($envValue).TrimEnd('\') } catch { }

        $hasMvnCmd = $false
        if (Test-Path -LiteralPath $normalized) {
            $hasMvnCmd = (Test-Path -LiteralPath (Join-Path $normalized "bin\mvn.cmd")) -or
                         (Test-Path -LiteralPath (Join-Path $normalized "bin\mvn"))
        }

        if ($hasMvnCmd) {
            $mavenEnvLines += ('- `' + $envName + '` = `' + $normalized + '`（有效）')
            Add-EnvMavenCandidate -List $mavenList -Seen $mavenSeen -MavenHome $normalized -Source ("环境变量 " + $envName)
        } elseif (Test-Path -LiteralPath $normalized) {
            $mavenEnvLines += ('- `' + $envName + '` = `' + $normalized + '`（不是有效 Maven：缺少 `bin\mvn.cmd`）')
        } else {
            $mavenEnvLines += ('- `' + $envName + '` = `' + $normalized + '`（目录不存在）')
        }
    }
    if ($mavenEnvLines.Count -eq 0) {
        $mavenEnvLines += '- 未配置 `MAVEN_HOME` / `M2_HOME`'
    }

    # JetBrains IDEA 内置 maven3（系统安装 / per-user 安装 / Toolbox）
    # 旧版 IDEA 位于 plugins\maven\lib\maven3，新版位于 plugins\maven-plugin\lib\maven3
    $mavenIdeaPatterns = @()
    if ($env:ProgramFiles) {
        $mavenIdeaPatterns += (Join-Path $env:ProgramFiles "JetBrains\*\plugins\maven\lib\maven3")
        $mavenIdeaPatterns += (Join-Path $env:ProgramFiles "JetBrains\*\plugins\maven-plugin\lib\maven3")
    }
    if ($programFilesX86) {
        $mavenIdeaPatterns += (Join-Path $programFilesX86 "JetBrains\*\plugins\maven\lib\maven3")
        $mavenIdeaPatterns += (Join-Path $programFilesX86 "JetBrains\*\plugins\maven-plugin\lib\maven3")
    }
    if ($env:LOCALAPPDATA) {
        $mavenIdeaPatterns += (Join-Path $env:LOCALAPPDATA "Programs\IntelliJ IDEA*\plugins\maven\lib\maven3")
        $mavenIdeaPatterns += (Join-Path $env:LOCALAPPDATA "Programs\IntelliJ IDEA*\plugins\maven-plugin\lib\maven3")
        $mavenIdeaPatterns += (Join-Path $env:LOCALAPPDATA "JetBrains\Toolbox\apps\*\*\*\plugins\maven\lib\maven3")
        $mavenIdeaPatterns += (Join-Path $env:LOCALAPPDATA "JetBrains\Toolbox\apps\*\*\*\plugins\maven-plugin\lib\maven3")
    }
    foreach ($mavenPattern in $mavenIdeaPatterns) {
        foreach ($mavenDir in @(Get-ChildItem -Path $mavenPattern -Directory -ErrorAction SilentlyContinue)) {
            Add-EnvMavenCandidate -List $mavenList -Seen $mavenSeen -MavenHome $mavenDir.FullName -Source "IDEA 内置 maven3"
        }
    }

    # 独立安装 / 包管理器 / Maven Wrapper 缓存等常见位置
    $mavenStandaloneRoots = @()
    if ($env:ProgramFiles) {
        $programFilesRoot = $env:ProgramFiles
        $mavenStandaloneRoots += @(
            @{ Path = (Join-Path $programFilesRoot "apache-maven-*"); Source = "Program Files\apache-maven" },
            @{ Path = (Join-Path $programFilesRoot "Apache\maven"); Source = "Program Files\Apache\maven" },
            @{ Path = (Join-Path $programFilesRoot "Apache\apache-maven-*"); Source = "Program Files\Apache" },
            @{ Path = (Join-Path $programFilesRoot "Maven"); Source = "Program Files\Maven" }
        )
    }
    if ($programFilesX86) {
        $mavenStandaloneRoots += @(
            @{ Path = (Join-Path $programFilesX86 "apache-maven-*"); Source = "Program Files (x86)\apache-maven" },
            @{ Path = (Join-Path $programFilesX86 "Apache\maven"); Source = "Program Files (x86)\Apache\maven" }
        )
    }
    if ($env:LOCALAPPDATA) {
        $mavenStandaloneRoots += @(
            @{ Path = (Join-Path $env:LOCALAPPDATA "Programs\apache-maven-*"); Source = "用户安装 apache-maven" }
        )
    }
    if ($userProfilePath) {
        $mavenStandaloneRoots += @(
            @{ Path = (Join-Path $userProfilePath "apache-maven-*"); Source = "用户目录 apache-maven" },
            @{ Path = (Join-Path $userProfilePath "tools\apache-maven-*"); Source = "用户 tools" },
            @{ Path = (Join-Path $userProfilePath "scoop\apps\maven\current"); Source = "Scoop" },
            @{ Path = (Join-Path $userProfilePath ".sdkman\candidates\maven\current"); Source = "SDKMAN" },
            @{ Path = (Join-Path $userProfilePath ".m2\wrapper\dists\apache-maven-*\*\apache-maven-*"); Source = "Maven Wrapper 缓存" }
        )
    }
    $mavenStandaloneRoots += @(
        @{ Path = "C:\apache-maven-*"; Source = "C:\apache-maven" },
        @{ Path = "D:\apache-maven-*"; Source = "D:\apache-maven" },
        @{ Path = "C:\Maven"; Source = "C:\Maven" },
        @{ Path = "D:\Maven"; Source = "D:\Maven" },
        @{ Path = "C:\tools\apache-maven-*"; Source = "C:\tools" },
        @{ Path = "D:\tools\apache-maven-*"; Source = "D:\tools" }
    )
    if ($env:ProgramData) {
        $chocoMavenRoot = Join-Path $env:ProgramData "chocolatey\lib\maven"
        $mavenStandaloneRoots += @(
            @{ Path = (Join-Path $chocoMavenRoot "apache-maven-*"); Source = "Chocolatey" },
            @{ Path = (Join-Path $chocoMavenRoot "tools\apache-maven-*"); Source = "Chocolatey" },
            @{ Path = (Join-Path $chocoMavenRoot "maven-*"); Source = "Chocolatey" }
        )
    }

    foreach ($mavenRootEntry in $mavenStandaloneRoots) {
        foreach ($mavenRootItem in @(Get-Item -Path $mavenRootEntry.Path -ErrorAction SilentlyContinue)) {
            if (-not $mavenRootItem.PSIsContainer) { continue }
            Add-EnvMavenCandidate -List $mavenList -Seen $mavenSeen -MavenHome $mavenRootItem.FullName -Source $mavenRootEntry.Source
            foreach ($mavenChildItem in @(Get-ChildItem -LiteralPath $mavenRootItem.FullName -Directory -ErrorAction SilentlyContinue)) {
                Add-EnvMavenCandidate -List $mavenList -Seen $mavenSeen -MavenHome $mavenChildItem.FullName -Source $mavenRootEntry.Source
            }
        }
    }

    # 当前 PATH 中 mvn 的版本：优先由 Maven Home 的 lib 读取，必要时执行 mvn -v
    $mavenActiveVersion = ""
    if ($mvnPath) {
        $mvnHomeFromPath = Split-Path -Parent (Split-Path -Parent $mvnPath)
        $mavenActiveVersion = Get-EnvMavenVersion -MavenHome $mvnHomeFromPath
        if (-not $mavenActiveVersion) {
            $mvnRaw = Get-EnvFirstLine (Invoke-EnvCapture $mvnPath @("-v"))
            if ($mvnRaw -match 'Apache Maven\s+([^\s]+)') { $mavenActiveVersion = $Matches[1] }
        }
    }

    $mavenCount = $mavenList.Count
    $mavenTable = ""
    if ($mavenCount -eq 0) {
        $mavenTable = "未在环境变量、IDEA 目录或常见安装目录中找到可用 Maven。"
    } else {
        $mavenRows = @()
        $mavenRows += "| 版本 | 来源 | Maven Home |"
        $mavenRows += "|------|------|------|"
        $maxMavenRows = 20
        $shownMavenRows = 0
        foreach ($mavenInfo in $mavenList) {
            if ($shownMavenRows -ge $maxMavenRows) { break }
            $mavenVersionCell = [string]$mavenInfo.Version
            if (-not $mavenVersionCell) { $mavenVersionCell = "—" }
            $mavenVersionCell = $mavenVersionCell -replace '\|', '\|'
            $mavenSourceCell = ([string]$mavenInfo.Source) -replace '\|', '\|'
            $mavenPathCell = ([string]$mavenInfo.Home) -replace '\|', '\|'
            $mavenRows += ("| " + $mavenVersionCell + " | " + $mavenSourceCell + " | ``" + $mavenPathCell + "`` |")
            $shownMavenRows++
        }
        if ($mavenCount -gt $shownMavenRows) {
            $mavenRows += ("| … | | 另有 " + ($mavenCount - $shownMavenRows) + " 个未列出 |")
        }
        $mavenTable = ($mavenRows -join "`n")
    }

    $mavenSummaryLines = @()
    if ($mvnPath) {
        $mavenLine = '- `mvn`（PATH）：`' + $mvnPath + '`'
        if ($mavenActiveVersion) { $mavenLine += "，版本 ``" + $mavenActiveVersion + "``" }
        $mavenSummaryLines += $mavenLine
    } else {
        $mavenSummaryLines += '- `mvn` 不在 `PATH` 中'
    }

    $hasMaven = [bool]($mvnPath -or ($mavenEnvConfigured -gt 0) -or ($mavenCount -gt 0))
    $facts["HAS_MAVEN"] = $hasMaven
    $facts["MAVEN_SUMMARY_LINES"] = ($mavenSummaryLines -join "`n")
    $facts["MAVEN_ENV_LINES"] = ($mavenEnvLines -join "`n")
    $facts["MAVEN_HOME_TABLE"] = $mavenTable
    $facts["MAVEN_COUNT"] = $mavenCount
    $facts["MAVEN_ACTIVE_VERSION"] = $mavenActiveVersion

    $mavenToolPath = $mvnPath
    $mavenToolVersion = $mavenActiveVersion
    if (-not $mavenToolPath -and $mavenCount -gt 0) {
        $mavenToolVersion = [string]$mavenList[0].Version
        $mavenToolPath = Join-Path $mavenList[0].Home "bin\mvn.cmd"
        if (-not (Test-Path -LiteralPath $mavenToolPath)) { $mavenToolPath = Join-Path $mavenList[0].Home "bin\mvn" }
    }
    if ($mavenToolPath) {
        $facts["TOOL_MAVEN"] = Format-EnvToolCell -Found $true -Version $mavenToolVersion -Path $mavenToolPath
    } else {
        $facts["TOOL_MAVEN"] = "未检测到"
    }

    # --- 终端（本次生成时的宿主）---
    $termValue = [string]$env:TERM
    $terminalName = "Windows 控制台 (conhost) 或其他宿主"
    if ($env:WT_SESSION) { $terminalName = "Windows Terminal" }
    elseif ($env:TERM_PROGRAM -eq "vscode") { $terminalName = "VS Code 集成终端" }
    elseif ($env:TERM_PROGRAM) { $terminalName = "其它终端（$($env:TERM_PROGRAM)）" }
    elseif ($termValue -and $termValue -ne "dumb") { $terminalName = "TERM=$termValue 的终端" }

    $wtPath = Get-EnvCommandPath "wt.exe"
    if (-not $wtPath -and $env:LOCALAPPDATA) {
        $wtCandidate = Join-Path $env:LOCALAPPDATA "Microsoft\WindowsApps\wt.exe"
        if (Test-Path -LiteralPath $wtCandidate) { $wtPath = $wtCandidate }
    }
    $hasWt = [bool]$wtPath
    if (-not $hasWt -and $env:WT_SESSION) { $hasWt = $true }   # 当前会话就是 WT，必然已安装
    $wtDisplay = ""
    if ($wtPath) { $wtDisplay = ('`' + $wtPath + '`') }
    elseif ($hasWt) { $wtDisplay = "（当前会话运行于 Windows Terminal，未定位 wt.exe）" }

    $facts["TERMINAL_NAME"] = $terminalName
    $facts["TERM_VALUE"] = $termValue
    $facts["HAS_WINDOWS_TERMINAL"] = $hasWt
    $facts["WT_DISPLAY"] = $wtDisplay

    # --- cmd ---
    $cmdPath = [string]$env:ComSpec
    if (-not $cmdPath) { $cmdPath = Get-EnvCommandPath "cmd.exe" }
    if (-not $cmdPath) { $cmdPath = "C:\Windows\System32\cmd.exe" }
    $facts["CMD_PATH"] = $cmdPath

    # --- 工具链快照 ---
    $gitCell = Format-EnvToolCell -Found $hasGit -Version $gitVersion -Path $gitPath
    $facts["TOOL_GIT"] = $gitCell

    $nodePath = Get-EnvCommandPath "node.exe"
    $nodeVersion = ""
    if ($nodePath) { $nodeVersion = Get-EnvFirstLine (Invoke-EnvCapture $nodePath @("-v")) }
    $facts["TOOL_NODE"] = Format-EnvToolCell -Found ([bool]$nodePath) -Version $nodeVersion -Path $nodePath

    $npmPath = Get-EnvCommandPath "npm.cmd"
    if (-not $npmPath) { $npmPath = Get-EnvCommandPath "npm" }
    $npmVersion = ""
    if ($npmPath) {
        $npmVersion = Get-EnvFirstLine (Invoke-EnvCapture $npmPath @("--version"))
        if (-not $npmVersion) { $npmVersion = Get-EnvFirstLine (Invoke-EnvCapture $npmPath @("-v")) }
    }
    $facts["TOOL_NPM"] = Format-EnvToolCell -Found ([bool]$npmPath) -Version $npmVersion -Path $npmPath

    $pythonPath = Get-EnvCommandPath "python.exe"
    if (-not $pythonPath) { $pythonPath = Get-EnvCommandPath "python" }
    $pythonCell = "未检测到"
    if ($pythonPath) {
        if ($pythonPath -match '\\WindowsApps\\') {
            # Microsoft Store 的 python 别名会拉起应用商店，不执行版本查询
            $pythonCell = "Microsoft Store 别名（未执行版本查询）"
        } else {
            $pythonVersion = Get-EnvFirstLine (Invoke-EnvCapture $pythonPath @("-V"))
            if (-not $pythonVersion) { $pythonVersion = Get-EnvFirstLine (Invoke-EnvCapture $pythonPath @("--version")) }
            $pythonCell = Format-EnvToolCell -Found $true -Version $pythonVersion -Path $pythonPath
        }
    }
    $facts["TOOL_PYTHON"] = $pythonCell

    $pyPath = Get-EnvCommandPath "py.exe"
    $pyVersion = ""
    if ($pyPath) { $pyVersion = Get-EnvFirstLine (Invoke-EnvCapture $pyPath @("-V")) }
    $facts["TOOL_PY"] = Format-EnvToolCell -Found ([bool]$pyPath) -Version $pyVersion -Path $pyPath

    $uvPath = Get-EnvCommandPath "uv.exe"
    $uvVersion = ""
    if ($uvPath) { $uvVersion = Get-EnvFirstLine (Invoke-EnvCapture $uvPath @("--version")) }
    $facts["TOOL_UV"] = Format-EnvToolCell -Found ([bool]$uvPath) -Version $uvVersion -Path $uvPath

    $dotnetPath = Get-EnvCommandPath "dotnet.exe"
    $dotnetVersion = ""
    if ($dotnetPath) { $dotnetVersion = Get-EnvFirstLine (Invoke-EnvCapture $dotnetPath @("--version")) }
    $facts["TOOL_DOTNET"] = Format-EnvToolCell -Found ([bool]$dotnetPath) -Version $dotnetVersion -Path $dotnetPath

    $robocopyPath = Get-EnvCommandPath "robocopy.exe"
    if (-not $robocopyPath -and $env:SystemRoot) {
        $rbCandidate = Join-Path $env:SystemRoot "System32\robocopy.exe"
        if (Test-Path -LiteralPath $rbCandidate) { $robocopyPath = $rbCandidate }
    }
    if ($robocopyPath) { $facts["TOOL_ROBOCOPY"] = ('系统自带（`' + $robocopyPath + '`）') }
    else { $facts["TOOL_ROBOCOPY"] = "未检测到" }

    $tarPath = Get-EnvCommandPath "tar.exe"
    $tarVersion = ""
    if ($tarPath) {
        $tarVersion = Get-EnvFirstLine (Invoke-EnvCapture $tarPath @("--version"))
        if ($tarVersion -match '^(bsdtar|tar)\s+([0-9][^\s]*)') { $tarVersion = $Matches[1] + " " + $Matches[2] }
    }
    $facts["TOOL_TAR"] = Format-EnvToolCell -Found ([bool]$tarPath) -Version $tarVersion -Path $tarPath

    $curlPath = Get-EnvCommandPath "curl.exe"
    $curlVersion = ""
    if ($curlPath) {
        $curlVersion = Get-EnvFirstLine (Invoke-EnvCapture $curlPath @("--version"))
        if ($curlVersion -match 'curl\s+([0-9][^\s]*)') { $curlVersion = "curl " + $Matches[1] }
    }
    $facts["TOOL_CURL"] = Format-EnvToolCell -Found ([bool]$curlPath) -Version $curlVersion -Path $curlPath

    # --- 全局技能（常见全局目录，只记录调用名）---
    $globalSkillNames = @(Get-EnvGlobalSkillNames -UserProfile $userProfilePath)
    $globalSkillCells = @()
    foreach ($skillName in $globalSkillNames) {
        $safeSkillName = ([string]$skillName) -replace '`', ''
        if ($safeSkillName) { $globalSkillCells += ('`' + $safeSkillName + '`') }
    }
    $facts["HAS_GLOBAL_SKILLS"] = ($globalSkillCells.Count -gt 0)
    $facts["GLOBAL_SKILL_COUNT"] = $globalSkillCells.Count
    $facts["GLOBAL_SKILL_NAMES"] = ($globalSkillCells -join "、")

    # --- 生成元数据 ---
    $facts["TOOL_NAME"] = $ToolName
    $facts["TOOL_VERSION"] = $ToolVersion
    $facts["TOOL_AUTHOR_NAME"] = $ToolAuthorName
    $facts["TOOL_AUTHOR_EMAIL"] = $ToolAuthorEmail

    return $facts
}

# ---------------------------------------------------------------------------
# 模板渲染
# ---------------------------------------------------------------------------

# 渲染模板：
#   1. 去掉 <!--TEMPLATE-ONLY-START--> … <!--TEMPLATE-ONLY-END--> 之间的模板说明
#   2. 处理 {{#if KEY}}…{{/if}} 与 {{#unless KEY}}…{{/unless}}（不支持嵌套）
#   3. 替换 {{KEY}} 标量占位符；未定义或空值输出「（未检测到）」
function Expand-EnvTemplate {
    param([string]$Template, [hashtable]$Facts)

    # 去掉模板专用说明块，不进入生成结果
    $text = [regex]::Replace($Template, '(?s)<!--TEMPLATE-ONLY-START-->.*?<!--TEMPLATE-ONLY-END-->', '')

    # 条件块：循环处理同级块（模板约定不允许嵌套）
    $blockPattern = '(?s)\{\{#(if|unless)\s+([A-Za-z0-9_]+)\}\}(.*?)\{\{/\1\}\}'
    while ($true) {
        $match = [regex]::Match($text, $blockPattern)
        if (-not $match.Success) { break }
        $kind = $match.Groups[1].Value
        $key = $match.Groups[2].Value
        $body = $match.Groups[3].Value
        $truthy = Test-EnvTruthy $Facts[$key]
        $keep = if ($kind -eq "if") { $truthy } else { -not $truthy }
        $replacement = if ($keep) { $body } else { "" }
        $text = $text.Substring(0, $match.Index) + $replacement + $text.Substring($match.Index + $match.Length)
    }

    # 标量占位符
    $scalarPattern = '\{\{([A-Za-z0-9_]+)\}\}'
    $result = New-Object System.Text.StringBuilder
    $position = 0
    foreach ($match in [regex]::Matches($text, $scalarPattern)) {
        [void]$result.Append($text.Substring($position, $match.Index - $position))
        $key = $match.Groups[1].Value
        $value = ""
        if ($Facts.ContainsKey($key) -and $null -ne $Facts[$key]) { $value = [string]$Facts[$key] }
        if ($value -eq "") { $value = "（未检测到）" }
        [void]$result.Append($value)
        $position = $match.Index + $match.Length
    }
    [void]$result.Append($text.Substring($position))
    $rendered = $result.ToString()

    # 条件块被剥离后会留下连续空行，压缩为最多一个空行，保证生成结果的 Markdown 结构稳定
    $rendered = [regex]::Replace($rendered, "(\r?\n){3,}", "`n`n")
    return $rendered
}

# ---------------------------------------------------------------------------
# 写入入口
# ---------------------------------------------------------------------------

# 生成并写入环境说明；返回 "新增" / "覆盖" / "跳过" / "缺少模板"
#   -DryRun 时只计算与比较，不写文件
function Update-EnvDoc {
    param(
        [string]$TemplatePath,
        [string]$DestinationPath,
        [string]$ProjectRoot,
        [string]$ToolName,
        [string]$ToolVersion,
        [string]$ToolAuthorName,
        [string]$ToolAuthorEmail,
        [switch]$DryRun
    )

    if (-not (Test-Path -LiteralPath $TemplatePath)) { return "缺少模板" }

    $template = [System.IO.File]::ReadAllText($TemplatePath, [System.Text.Encoding]::UTF8)
    $facts = Get-EnvFacts -ProjectRoot $ProjectRoot -ToolName $ToolName -ToolVersion $ToolVersion `
        -ToolAuthorName $ToolAuthorName -ToolAuthorEmail $ToolAuthorEmail
    $content = Expand-EnvTemplate -Template $template -Facts $facts

    # 渲染后仍有条件标记，说明模板语法有误（未闭合或嵌套），此时不写入以免产出半成品
    if ($content -match '\{\{[#/]') { return "模板错误（条件块未闭合或嵌套）" }

    # 规整首尾换行（LF），避免每次生成因空行差异而重写
    $content = $content.TrimStart([char[]]@("`r", "`n"))
    if (-not $content.EndsWith("`n")) { $content = $content + "`n" }

    $exists = Test-Path -LiteralPath $DestinationPath
    if ($exists) {
        $old = [System.IO.File]::ReadAllText($DestinationPath, [System.Text.Encoding]::UTF8)
        # 旧文件若带 BOM，即使文本相同也重写一次，保证输出统一为 UTF-8 无 BOM
        $oldBytes = [System.IO.File]::ReadAllBytes($DestinationPath)
        $oldHasBom = ($oldBytes.Length -ge 3 -and $oldBytes[0] -eq 0xEF -and $oldBytes[1] -eq 0xBB -and $oldBytes[2] -eq 0xBF)
        if (($old -eq $content) -and (-not $oldHasBom)) { return "跳过" }
    }

    if (-not $DryRun) {
        # UTF-8 无 BOM，与项目内其他 Markdown 保持一致
        $encoding = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($DestinationPath, $content, $encoding)
    }

    if ($exists) { return "覆盖" }
    return "新增"
}
