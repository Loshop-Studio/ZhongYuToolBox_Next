# 在「当前 PowerShell 会话」里切到 Flutter OH（OpenHarmony 适配版）工具链。
#
# 用法（必须点源，否则环境变量不会留在当前会话）：
#   . .\tool\ohos\ohos-env.ps1
#   . .\tool\ohos\ohos-env.ps1 -FlutterOhos 'D:\ohos\flutter_flutter' -DevEco 'D:\Huawei\DevEco Studio'
#
# 为什么单独一个脚本：本机还装着 Google Flutter（C:\Users\losho\flutter），
# 全局 PATH 里换成 OH 版会把 flutter build windows 一起改坏。用完这个会话关掉就行。

[CmdletBinding()]
param(
    [string]$FlutterOhos = 'D:\ohos\flutter_flutter',
    [string]$DevEco = 'D:\Huawei\DevEco Studio',
    # OH SDK 硬限制：工程与插件工程必须同盘；本工程在 D:
    [string]$PubCache = 'D:\Pub\Cache',
    [switch]$SkipFlutterConfig,
    [switch]$Verify
)

$ErrorActionPreference = 'Stop'

function Test-Dir([string]$Path, [string]$What) {
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        throw "$What 不存在：$Path（先改脚本参数或完成安装）"
    }
}

Test-Dir $FlutterOhos 'flutter_flutter 仓库目录'
Test-Dir (Join-Path $FlutterOhos 'bin') 'flutter_flutter\bin'
Test-Dir $DevEco 'DevEco Studio 安装目录'

$devecoSdk = Join-Path $DevEco 'sdk'
Test-Dir $devecoSdk 'HarmonyOS SDK（DEVECO_SDK_HOME）'

# ---- 必需的环境变量 -------------------------------------------------------
$env:TOOL_HOME = $DevEco
$env:DEVECO_SDK_HOME = $devecoSdk
$env:HDC_HOME = Join-Path $devecoSdk 'default\openharmony\toolchains'
$env:PUB_CACHE = $PubCache
$env:PUB_HOSTED_URL = 'https://pub.flutter-io.cn'
$env:FLUTTER_STORAGE_BASE_URL = 'https://storage.flutter-io.cn'
# 避免 flutter 用内置的 gitee 地址去拉东西
$env:FLUTTER_GIT_URL = 'https://gitcode.com/CPF-Flutter/flutter_flutter.git'

if (-not (Test-Path -LiteralPath $PubCache)) {
    New-Item -ItemType Directory -Path $PubCache -Force | Out-Null
}

# 工程在 D:，PUB_CACHE 也必须在 D:，否则 hvigor 会报模块跨盘
$projectDir = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$projectDrive = (Get-Item -LiteralPath $projectDir).PSDrive.Name
$cacheDrive = (Get-Item -LiteralPath $PubCache).PSDrive.Name
if ($projectDrive -ne $cacheDrive) {
    Write-Warning "工程在 ${projectDrive}: 而 PUB_CACHE 在 ${cacheDrive}:，OH 构建会失败（必须在同一盘）"
}

# ---- PATH：flutter_flutter / ohpm / hvigor / node 全部前置 ------------------
# 前置顺序决定 flutter 用的是 OH 版而不是 Google 版
$prepend = @(
    (Join-Path $FlutterOhos 'bin'),
    (Join-Path $DevEco 'tools\ohpm\bin'),
    (Join-Path $DevEco 'tools\hvigor\bin'),
    (Join-Path $DevEco 'tools\node'),
    (Join-Path $DevEco 'tools\node\node_modules\npm\bin')
) | Where-Object { Test-Path -LiteralPath $_ }

$current = $env:PATH -split ';' | Where-Object { $_ -and ($_ -notin $prepend) }
$env:PATH = ($prepend + $current) -join ';'

# ---- 让 flutter 记住 SDK 路径（doctor 报 No Hmos SDK 时用） -------------------
if (-not $SkipFlutterConfig) {
    try {
        & (Join-Path $FlutterOhos 'bin\flutter.bat') config --ohos-sdk $devecoSdk | Out-Null
    } catch {
        Write-Warning "flutter config --ohos-sdk 失败（可忽略，doctor 能识别即可）：$($_.Exception.Message)"
    }
}

Write-Host "已切到 Flutter OH：" -ForegroundColor Green
Write-Host "  flutter  : $FlutterOhos"
Write-Host "  DevEco   : $DevEco"
Write-Host "  SDK      : $devecoSdk"
Write-Host "  PUB_CACHE: $PubCache"

if ($Verify) {
    Write-Host "`nflutter --version:" -ForegroundColor Cyan
    & (Join-Path $FlutterOhos 'bin\flutter.bat') --version
    Write-Host "`nflutter doctor -v（重点看 Flutter / HarmonyOS toolchain 两项）:" -ForegroundColor Cyan
    & (Join-Path $FlutterOhos 'bin\flutter.bat') doctor -v
}
