# 中育Toolbox Windows 更新器
#
# 由客户端在下载完更新包后启动：
#   powershell -NoProfile -ExecutionPolicy Bypass -File update.ps1 `
#     -ProcessId <主进程 PID> -Zip <更新包> -Dir <安装目录> -Exe zhongyu_toolbox.exe `
#     [-Version <新版本号>]
#
# 流程：等主进程退出 → 解压覆盖 → 按 manifest.json 删除多余文件
#       → 同步「应用和功能」里的卸载信息版本 → 重启主程序。
# 目标目录不可写（例如装在 Program Files 且无权限）时，自动以管理员身份重新执行自身。
#
# 注意：本文件会被客户端以「UTF-8 带 BOM」写到临时目录再执行，
# Windows PowerShell 5.1 需要 BOM 才能正确解析中文注释。

param(
    [Parameter(Mandatory = $true)][int]$ProcessId,
    [Parameter(Mandatory = $true)][string]$Zip,
    [Parameter(Mandatory = $true)][string]$Dir,
    [Parameter(Mandatory = $true)][string]$Exe,
    [string]$Version = ''
)

$ErrorActionPreference = 'Stop'

function Wait-MainProcessExit {
    $deadline = (Get-Date).AddMinutes(3)
    while ((Get-Date) -lt $deadline) {
        if (-not (Get-Process -Id $ProcessId -ErrorAction SilentlyContinue)) { return $true }
        Start-Sleep -Milliseconds 400
    }
    # 超时不强杀，直接返回；解压失败会走异常分支
    return $false
}

# 增量更新只覆盖文件，注册表里的「应用和功能」条目还是安装时的版本。
# 这里按 InstallLocation 找到对应条目，把版本号同步成新版本。
function Update-UninstallEntry {
    param([string]$InstallDir, [string]$NewVersion)
    if ([string]::IsNullOrWhiteSpace($NewVersion)) { return }
    $target = Resolve-Path -LiteralPath $InstallDir -ErrorAction SilentlyContinue
    if (-not $target) { return }
    $targetPath = $target.Path.TrimEnd('\')

    $roots = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
    )
    foreach ($root in $roots) {
        Get-ChildItem -Path $root -ErrorAction SilentlyContinue | ForEach-Object {
            $props = Get-ItemProperty -Path $_.PSPath -ErrorAction SilentlyContinue
            if (-not $props -or -not $props.InstallLocation) { return }
            if ($props.InstallLocation.TrimEnd('\') -ne $targetPath) { return }
            try {
                Set-ItemProperty -Path $_.PSPath -Name DisplayVersion -Value $NewVersion -ErrorAction Stop
                # DisplayName 形如「中育ToolBox 版本 1.4.1」，把版本尾巴一起换掉
                if ($props.DisplayName -match '版本') {
                    $newName = $props.DisplayName -replace '版本\s*[\d.]+.*$', "版本 $NewVersion"
                    Set-ItemProperty -Path $_.PSPath -Name DisplayName -Value $newName -ErrorAction Stop
                }
                Write-Host "已同步卸载信息版本：$($_.PSPath) -> $NewVersion"
            } catch {
                Write-Warning "同步卸载信息版本失败（可能需要管理员权限）：$($_.Exception.Message)"
            }
        }
    }
}

try {
    if (-not (Test-Path -LiteralPath $Zip)) { throw "更新包不存在: $Zip" }
    [void](Wait-MainProcessExit)
    Start-Sleep -Milliseconds 800

    Expand-Archive -LiteralPath $Zip -DestinationPath $Dir -Force

    $manifestPath = Join-Path $Dir 'manifest.json'
    if (Test-Path -LiteralPath $manifestPath) {
        try {
            $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
            foreach ($rel in @($manifest.removed)) {
                if ([string]::IsNullOrWhiteSpace($rel)) { continue }
                $target = Join-Path $Dir $rel
                if (Test-Path -LiteralPath $target) {
                    Remove-Item -LiteralPath $target -Force -Recurse -ErrorAction SilentlyContinue
                }
            }
        } catch {
            Write-Warning "解析 manifest.json 失败: $_"
        }
        Remove-Item -LiteralPath $manifestPath -Force -ErrorAction SilentlyContinue
    }

    Update-UninstallEntry -InstallDir $Dir -NewVersion $Version

    $exePath = Join-Path $Dir $Exe
    if (Test-Path -LiteralPath $exePath) {
        Start-Process -FilePath $exePath -WorkingDirectory $Dir
    }
} catch [System.UnauthorizedAccessException], [System.IO.IOException] {
    # 没有写权限：提权后重跑自己
    $elevArgs = @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass',
        '-File', "`"$PSCommandPath`"",
        '-ProcessId', $ProcessId,
        '-Zip', "`"$Zip`"",
        '-Dir', "`"$Dir`"",
        '-Exe', "`"$Exe`""
    )
    if (-not [string]::IsNullOrWhiteSpace($Version)) {
        $elevArgs += @('-Version', "`"$Version`"")
    }
    $elevArgs = $elevArgs -join ' '
    try {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $elevArgs
    } catch {
        Write-Error "更新失败（需要管理员权限，但提权被拒绝）: $_"
    }
} catch {
    Write-Error "更新失败: $_"
}
