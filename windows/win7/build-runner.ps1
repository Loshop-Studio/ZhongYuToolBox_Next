param([string]$Sdk="$env:LOCALAPPDATA/ZhongYuToolBox-Dev/flutter-3.44.9",[string]$Tools="$env:LOCALAPPDATA/ZhongYuToolBox-Dev/llvm-mingw-20261104-ucrt-x86_64/bin")
$ErrorActionPreference='Stop'
$engine="$Sdk/bin/cache/artifacts/engine"
$wrapper="$engine/windows-x64/cpp_client_wrapper"
$native="$engine/windows-x64-release"
$rt='windows/runner'
$files=@("$rt/main.cpp","$rt/flutter_window.cpp","$rt/win32_window.cpp","$rt/tray_icon.cpp","$rt/utils.cpp","windows/win7/plugins.cpp","$wrapper/core_implementations.cc","$wrapper/standard_codec.cc","$wrapper/flutter_engine.cc","$wrapper/flutter_view_controller.cc")
$manifest="$PWD/windows/win7/runner.manifest"
$rc=(Get-Content "$rt/Runner.rc" -Raw).Replace('1,0,0,0','1,6,1,1023').Replace('"1.0.0"','"1.6.1 Win7 preview"')
$rc += [Environment]::NewLine + '1 24 "' + $manifest.Replace('\','/') + '"'
Set-Content build/win7.rc $rc -Encoding utf8
& "$Tools/x86_64-w64-mingw32-windres.exe" -I $rt build/win7.rc build/win7-icon.res
if ($LASTEXITCODE){exit $LASTEXITCODE}
& "$Tools/x86_64-w64-mingw32-clang++.exe" '-std=c++17' '-include' 'iterator' '-include' 'io.h' '-O2' '-municode' '-mwindows' '-static' '-DUNICODE' '-D_UNICODE' '-DNOMINMAX' '-D_WIN32_WINNT=0x0601' '-Iwindows/win7' "-I$wrapper/include" "-I$native" @files build/win7-icon.res "$native/flutter_windows.dll.lib" -ldwmapi -lole32 -lshell32 -ladvapi32 -o build/Next-Win7.exe
exit $LASTEXITCODE
