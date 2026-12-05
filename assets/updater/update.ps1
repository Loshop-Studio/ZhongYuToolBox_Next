# 中育Toolbox Windows 更新器
#
# 由客户端在下载完更新包后启动：
#   powershell -NoProfile -ExecutionPolicy Bypass -File update.ps1 `
#     -ProcessId <主进程 PID> -Zip <更新包> -Dir <安装目录> -Exe zhongyu_toolbox.exe
#
# 流程：等主进程退出 → 解压覆盖 → 按 manifest.json 删除多余文件 → 重启主程序。
# 目标目录不可写（例如装在 Program Files 且无权限）时，自动以管理员身份重新执行自身。

param(
    [Parameter(Mandatory = $true)][int]$ProcessId,
    [Parameter(Mandatory = $true)][string]$Zip,
    [Parameter(Mandatory = $true)][string]$Dir,
    [Parameter(Mandatory = $true)][string]$Exe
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
    ) -join ' '
    try {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $elevArgs
    } catch {
        Write-Error "更新失败（需要管理员权限，但提权被拒绝）: $_"
    }
} catch {
    Write-Error "更新失败: $_"
}
