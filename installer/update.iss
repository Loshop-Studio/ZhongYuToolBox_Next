; 增量更新包（Inno Setup）
;
; 只包含相对上一版有变化的文件，安装到已存在的目录里，用 Inno 自己的机制
; 替换文件、删除清单、更新「应用和功能」里的版本号、重启主程序。
; 由 CI 在 delta 任务里编译，产物：zhongyu-toolbox-windows-v<ver>-update.exe
;
; 编译参数示例：
;   ISCC.exe /DMyAppVersion=1.5.3 /DDeltaDir=..\build\delta installer\update.iss

#ifndef MyAppVersion
  #define MyAppVersion "0.0.0"
#endif

; 必须和正式安装包一致，Inno 才能识别为「同一个应用的升级」
#ifndef MyAppId
  #define MyAppId "{{4E33075F-2B2A-4A0A-A973-DA832346F284}"
#endif
#ifndef MyAppName
  #define MyAppName "中育ToolBox"
#endif
#ifndef MyAppExe
  #define MyAppExe "zhongyu_toolbox.exe"
#endif
#ifndef DeltaDir
  #define DeltaDir "..\build\delta"
#endif
#ifndef IconFile
  #define IconFile "assets\update-icon.bmp"
#endif
; 仅供本地测试用：ISCC /DPriv=lowest 可以免 UAC
#ifndef Priv
  #define Priv "admin"
#endif

[Setup]
AppId={#MyAppId}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher=Loshop Studio
DefaultDirName={autopf}\{#MyAppName}
; 必须和主安装包一致，否则 32 位模式会把文件装到 Program Files (x86) 去！
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DisableDirPage=yes
DisableWelcomePage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
DisableFinishedPage=yes
DisableStartupPrompt=yes
ShowLanguageDialog=no
UsePreviousAppDir=yes
Uninstallable=yes
OutputDir=..\build\installer
OutputBaseFilename=zhongyu-toolbox-windows-v{#MyAppVersion}-update
Compression=lzma2/max
SolidCompression=yes
; 运行中的 App 由 Inno 负责关掉；安装完不自动重启，交给 [Run] 拉起新版本
PrivilegesRequired={#Priv}
CloseApplications=yes
RestartApplications=no
WizardStyle=modern

[Languages]
; 用户自己双击运行更新包时，向导用中文
Name: "chinesesimplified"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"

[Files]
; 变更/新增的文件（removed.txt 单独走 dontcopy，不落到安装目录）
Source: "{#DeltaDir}\*"; DestDir: "{app}"; Excludes: "removed.txt"; \
    Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#DeltaDir}\removed.txt"; Flags: dontcopy skipifsourcedoesntexist
; 自绘更新窗口用的图标（不进安装目录）
Source: "{#IconFile}"; Flags: dontcopy

[Run]
Filename: "{app}\{#MyAppExe}"; Flags: nowait postinstall

[Code]
// 双击运行时不显示任何向导：直接以静默方式重新拉起自己，
// 由客户端（App 内更新）或这里的静默副本完成安装，全程无需点击。
function InitializeSetup(): Boolean;
var
  Params: String;
  ResultCode: Integer;
  TargetDir: String;
begin
  Result := True;
  if WizardSilent() then
    Exit;
  TargetDir := ExpandConstant('{param:DIR|}');
  Params := '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /CLOSEAPPLICATIONS';
  if TargetDir <> '' then
    Params := Params + ' /DIR="' + TargetDir + '"';
  if Exec(ExpandConstant('{srcexe}'), Params, '', SW_SHOWNORMAL, ewNoWait, ResultCode) then
    Result := False;
end;

procedure DeleteRemovedFiles();
var
  Lines: TArrayOfString;
  I: Integer;
  Target: String;
  Ignored: Boolean;
begin
  ExtractTemporaryFile('removed.txt');
  if not FileExists(ExpandConstant('{tmp}\removed.txt')) then
    Exit;
  if not LoadStringsFromFile(ExpandConstant('{tmp}\removed.txt'), Lines) then
    Exit;
  for I := 0 to GetArrayLength(Lines) - 1 do
  begin
    if Trim(Lines[I]) = '' then
      Continue;
    Target := ExpandConstant('{app}\') + Lines[I];
    if FileExists(Target) then
      Ignored := DeleteFile(Target);
    if DirExists(Target) then
      Ignored := DelTree(Target, True, True, True);
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  // 先删掉上一版残留，再覆盖文件
  if CurStep = ssInstall then
    DeleteRemovedFiles();
end;