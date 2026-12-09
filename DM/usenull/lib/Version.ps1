<#
================================================================================
 Version.ps1 — 套件版本与作者信息读取
================================================================================
 版本号、作者信息的唯一来源是同目录的 manifest.json；use-all / use-null 启动时调用。
   - Get-SuiteVersion  读取并校验版本号（X.Y.Z）
   - Get-SuiteAuthor   读取并校验作者信息（name / email）
   - Format-SuiteAuthor 将作者信息格式化为显示文本
 本文件只提供函数，不直接输出内容。
================================================================================
#>

# 读取并解析 manifest.json；版本号与作者信息共用，避免重复解析
function Get-SuiteManifest {
    param(
        [Parameter(Mandatory = $true)][string]$ToolDir
    )

    $manifestPath = Join-Path $ToolDir "manifest.json"
    if (!(Test-Path -LiteralPath $manifestPath)) {
        throw "版本配置不存在: $manifestPath"
    }

    try {
        return Get-Content -Raw -LiteralPath $manifestPath -Encoding UTF8 | ConvertFrom-Json
    } catch {
        throw "版本配置解析失败: $manifestPath（$($_.Exception.Message)）"
    }
}

# 读取版本号；格式必须为 X.Y.Z
function Get-SuiteVersion {
    param(
        [Parameter(Mandatory = $true)][string]$ToolDir
    )

    $manifest = Get-SuiteManifest -ToolDir $ToolDir
    $version = [string]$manifest.version
    if ($version -notmatch '^\d+\.\d+\.\d+$') {
        throw "版本号格式无效: '$version'（应为 X.Y.Z）"
    }
    return $version
}

# 读取作者信息；manifest.json 须包含 author.name / author.email
function Get-SuiteAuthor {
    param(
        [Parameter(Mandatory = $true)][string]$ToolDir
    )

    $manifest = Get-SuiteManifest -ToolDir $ToolDir
    $author = $manifest.author
    if ($null -eq $author) {
        throw "作者信息缺失: manifest.json 应包含 author.name / author.email"
    }

    $name = ([string]$author.name).Trim()
    $email = ([string]$author.email).Trim()
    if ($name -eq "") {
        throw "作者姓名无效: manifest.json 的 author.name 为空"
    }
    if ($email -notmatch '^[^@\s]+@[^@\s]+\.[^@\s]+$') {
        throw "作者邮箱格式无效: '$email'"
    }

    return [pscustomobject]@{
        Name  = $name
        Email = $email
    }
}

# 将作者信息格式化为 "姓名 <邮箱>"，供控制台与文档统一展示
function Format-SuiteAuthor {
    param(
        [Parameter(Mandatory = $true)]$Author
    )

    return "$($Author.Name) <$($Author.Email)>"
}
