# 本地调试启动器：把签名密钥从环境变量注入，避免 dev 版接口 401 invalid_sign
#
# 用法：
#   $env:TB_SIGN_SECRET = '<管理台 → 版本管理 → secret_client>'
#   pwsh -File tool/run_debug.ps1                 # 默认 Windows debug + dev 通道
#   pwsh -File tool/run_debug.ps1 -Device chrome  # 指定设备
#   pwsh -File tool/run_debug.ps1 -Channel stable # 走 stable 通道

param(
    [string]$Device = 'windows',
    [ValidateSet('stable', 'dev')][string]$Channel = 'dev',
    # 调试更新流程用：把客户端版本号压回真实版本（例如 1.4.0），
    # 否则 dev 分支的占位 9.9.9 会被判定为"比服务端还新"，永远不弹更新
    [string]$Version = ''
)

$ErrorActionPreference = 'Stop'
$root = Resolve-Path (Join-Path $PSScriptRoot '..')
Push-Location $root
try {
    if ([string]::IsNullOrWhiteSpace($env:TB_SIGN_SECRET)) {
        Write-Host '缺少 TB_SIGN_SECRET（= 管理台「版本管理 → 签名密钥 → secret_client」）。' -ForegroundColor Yellow
        Write-Host '未设置时客户端会用占位密钥，所有 /v2 接口都会返回 401 invalid_sign。' -ForegroundColor Yellow
        $typed = Read-Host '直接粘贴 secret_client（回车跳过，用占位密钥启动）'
        if (-not [string]::IsNullOrWhiteSpace($typed)) {
            $env:TB_SIGN_SECRET = $typed.Trim()
        }
    }

    $args = @(
        'run',
        '-d', $Device,
        "--dart-define=TB_CHANNEL=$Channel"
    )
    if (-not [string]::IsNullOrWhiteSpace($env:TB_SIGN_SECRET)) {
        $args += "--dart-define=TB_SIGN_SECRET=$env:TB_SIGN_SECRET"
    }
    if (-not [string]::IsNullOrWhiteSpace($Version)) {
        $args += "--dart-define=TB_VERSION=$Version"
    }
    Write-Host ("flutter " + ($args -join ' ')) -ForegroundColor DarkGray
    & flutter @args
} finally {
    Pop-Location
}
