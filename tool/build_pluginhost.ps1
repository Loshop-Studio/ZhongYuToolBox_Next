# 构建 Go 插件运行时：Windows 一个 exe，Android 每个 ABI 一个 libzytbhost.so。
#
#   .\tool\build_pluginhost.ps1            # 全平台
#   .\tool\build_pluginhost.ps1 -WindowsOnly
#
# 产物：
#   windows\runner\runtime\pluginhost.exe
#   android\app\src\main\jniLibs\<abi>\libzytbhost.so
param(
  [switch]$WindowsOnly
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path $PSScriptRoot -Parent
$Module = Join-Path $Root 'runtime\pluginhost'
$env:CGO_ENABLED = '0'
$env:GOFLAGS = '-trimpath'

Push-Location $Module
try {
  go mod tidy
  if (-not (Test-Path (Join-Path $Module 'vendor'))) {
    go mod vendor
  }

  # Windows amd64：随安装包放在可执行文件旁。
  $winOut = Join-Path $Root 'windows\runner\runtime'
  New-Item -ItemType Directory -Force -Path $winOut | Out-Null
  $env:GOOS = 'windows'; $env:GOARCH = 'amd64'
  go build -mod=vendor -ldflags '-s -w' -o (Join-Path $winOut 'pluginhost.exe') .
  Write-Host "built windows/amd64 -> $winOut\pluginhost.exe"

  if ($WindowsOnly) { return }

  $abis = @(
    @{ GoArch = 'arm64'; GoArm = ''; Folder = 'arm64-v8a' },
    @{ GoArch = 'arm';   GoArm = '7'; Folder = 'armeabi-v7a' },
    @{ GoArch = 'amd64'; GoArm = ''; Folder = 'x86_64' }
  )
  foreach ($abi in $abis) {
    $env:GOOS = 'android'
    $env:GOARCH = $abi.GoArch
    $env:GOARM = $abi.GoArm
    $target = Join-Path $Root "android\app\src\main\jniLibs\$($abi.Folder)"
    New-Item -ItemType Directory -Force -Path $target | Out-Null
    $out = Join-Path $target 'libzytbhost.so'
    go build -mod=vendor -ldflags '-s -w' -o $out .
    $size = [math]::Round((Get-Item $out).Length / 1MB, 2)
    Write-Host "built android/$($abi.GoArch) -> $out ($size MB)"
  }

  # Windows 目标不要留 GOARM，避免后续命令受影响。
  $env:GOARM = ''
} finally {
  Pop-Location
}
