# 构建 Go 插件并打包成 .zytbplugin
#
#   .\tool\build_go_plugin.ps1 -Dir plugin\go-example
#
# 产物：<Dir>\dist\<id>.zytbplugin
# 包内：manifest.json + static.json + bin\<platform>\...
param(
  [Parameter(Mandatory = $true)][string]$Dir,
  [switch]$SkipAndroid
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path $PSScriptRoot -Parent
$PluginDir = (Resolve-Path $Dir).Path
$MetaFile = Join-Path $PluginDir 'plugin.json'
if (-not (Test-Path $MetaFile)) { throw "缺少 plugin.json：$MetaFile" }
$Meta = Get-Content $MetaFile -Raw | ConvertFrom-Json
$Id = $Meta.id
$Dist = Join-Path $PluginDir 'dist'
$Stage = Join-Path $PluginDir 'build\package'

if (Test-Path $Stage) { Remove-Item $Stage -Recurse -Force }
New-Item -ItemType Directory -Force -Path $Stage | Out-Null

Push-Location $PluginDir
try {
  $env:CGO_ENABLED = '0'

  $winDir = Join-Path $Stage 'bin\windows-amd64'
  New-Item -ItemType Directory -Force -Path $winDir | Out-Null
  $env:GOOS = 'windows'; $env:GOARCH = 'amd64'
  go build -trimpath -ldflags '-s -w' -o (Join-Path $winDir 'plugin.exe') .
  if ($LASTEXITCODE -ne 0) { throw 'Windows 构建失败' }

  if (-not $SkipAndroid) {
    $armDir = Join-Path $Stage 'bin\arm64-v8a'
    New-Item -ItemType Directory -Force -Path $armDir | Out-Null
    $env:GOOS = 'android'; $env:GOARCH = 'arm64'
    go build -trimpath -ldflags '-s -w' -o (Join-Path $armDir 'plugin') .
    if ($LASTEXITCODE -ne 0) { throw 'Android arm64 构建失败' }
  }

  # 用 Windows 二进制生成 static.json（安装期宿主也会重新生成）
  $psi = [System.Diagnostics.ProcessStartInfo]::new()
  $psi.FileName = (Join-Path $winDir 'plugin.exe')
  $psi.UseShellExecute = $false
  $psi.RedirectStandardInput = $true
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  $proc = [System.Diagnostics.Process]::Start($psi)
  $init = @{
    t       = 'init'
    payload = @{ api = 2; pluginId = $Id; dataDir = (Join-Path $Stage 'data') }
  } | ConvertTo-Json -Compress -Depth 5
  $proc.StandardInput.WriteLine($init)
  $proc.StandardInput.WriteLine('{"t":"declare","id":"1"}')
  $ready = $proc.StandardOutput.ReadLine()
  $declare = $proc.StandardOutput.ReadLine()
  $proc.StandardInput.Close()
  $proc.WaitForExit()
  if (-not $declare) { throw "declare 失败：$($proc.StandardError.ReadToEnd())" }
  $declared = $declare | ConvertFrom-Json
  $payload = if ($declared.PSObject.Properties.Name -contains 'payload') {
    $declared.payload
  } else {
    $declared
  }
  $payload | ConvertTo-Json -Depth 20 -Compress | Set-Content -Path (Join-Path $Stage 'static.json') -Encoding utf8

  $manifest = [ordered]@{
    id          = $Meta.id
    name        = $Meta.name
    version     = $Meta.version
    runtime     = 'go'
    description = $Meta.description
    author      = $Meta.author
    bin         = $Meta.bin
  }
  $manifest | ConvertTo-Json -Depth 6 | Set-Content -Path (Join-Path $Stage 'manifest.json') -Encoding utf8

  New-Item -ItemType Directory -Force -Path $Dist | Out-Null
  $zip = Join-Path $Dist "$Id.zytbplugin"
  if (Test-Path $zip) { Remove-Item $zip -Force }
  Compress-Archive -Path (Join-Path $Stage '*') -DestinationPath $zip
  Write-Host "built $zip"
  Write-Host ("size MB=" + [math]::Round((Get-Item $zip).Length / 1MB, 2))
} finally {
  Pop-Location
}

