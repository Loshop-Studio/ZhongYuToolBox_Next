#ifndef Payload
  #error Supply the extracted Windows 7 release directory using /DPayload
#endif

[Setup]
AppId={{E1A42D40-48E4-49DC-85A6-B6B75438CCDA}
AppName=中育工具箱 Next (Windows 7)
AppVersion=1.6.1 Win7 Preview 1
AppPublisher=Loshop Studio
AppSupportURL=https://github.com/Loshop-Studio/ZhongYuToolBox_Next
VersionInfoVersion=1.6.1.1
MinVersion=6.1sp1
ArchitecturesAllowed=x64
ArchitecturesInstallIn64BitMode=x64
PrivilegesRequired=lowest
DefaultDirName={localappdata}\Programs\ZhongYuToolBox-Next-Win7
DisableProgramGroupPage=yes
UninstallDisplayIcon={app}\Next-Win7.exe
SetupIconFile=..\windows\runner\resources\app_icon.ico
LicenseFile=c.rtf
#ifdef WebView2OfflineInstaller
OutputBaseFilename=ZhongYuToolBox-Next-v1.6.1-Windows7-SP1-x64-preview-webview2-offline-setup
#else
OutputBaseFilename=ZhongYuToolBox-Next-v1.6.1-Windows7-SP1-x64-preview-setup
#endif
WizardStyle=modern
Compression=lzma2
SolidCompression=yes

[Languages]
Name: "chinesesimplified"; MessagesFile: "ChineseSimplified.isl"

[Files]
#ifdef WebView2OfflineInstaller
; Signed payload from Microsoft Update Catalog 322eb0af-cdbc-4a17-a8ca-f0ace4d4adc8.
Source: "{#WebView2OfflineInstaller}"; DestDir: "{tmp}"; DestName: "MicrosoftEdgeWebview_X64_109.0.1518.140.exe"; Flags: dontcopy nocompression
#endif
Source: "{#Payload}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式"; Flags: unchecked

[Icons]
Name: "{userprograms}\中育工具箱 Next (Windows 7)"; Filename: "{app}\Next-Win7.exe"; WorkingDir: "{app}"
Name: "{userdesktop}\中育工具箱 Next (Windows 7)"; Filename: "{app}\Next-Win7.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\Next-Win7.exe"; Description: "启动中育工具箱 Next"; Flags: nowait postinstall skipifsilent

#ifdef WebView2OfflineInstaller
[Code]
const
  WebView2Client = 'Software\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}';
  RuntimeFile = 'MicrosoftEdgeWebview_X64_109.0.1518.140.exe';
  RuntimeHash = '70d496873a0a1ca14ae0a038d25856b2121b1b4b7bad9801ce639b144bac41f8';

function HasCompatibleRuntimeAt(Root: Integer): Boolean;
var
  Version: String;
begin
  Result := RegQueryStringValue(Root, WebView2Client, 'pv', Version) and
    (StrToIntDef(Copy(Version, 1, Pos('.', Version) - 1), 0) >= 109);
end;

function HasCompatibleRuntime: Boolean;
begin
  Result := HasCompatibleRuntimeAt(HKLM32) or HasCompatibleRuntimeAt(HKCU32)
    or HasCompatibleRuntimeAt(HKCU64);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  OS: TWindowsVersion;
  Path: String;
  ExitCode: Integer;
begin
  Result := '';
  GetWindowsVersionEx(OS);
  if (OS.Major <> 6) or (OS.Minor <> 1) then exit;
  if HasCompatibleRuntime then exit;

  ExtractTemporaryFile(RuntimeFile);
  Path := ExpandConstant('{tmp}\') + RuntimeFile;
  if CompareText(GetSHA256OfFile(Path), RuntimeHash) <> 0 then begin
    Result := '内置 WebView2 安装文件校验失败，请重新下载安装包。';
    exit;
  end;
  if not Exec(Path, '--msedgewebview --user-level --do-not-launch-msedge --verbose-logging',
      '', SW_HIDE, ewWaitUntilTerminated, ExitCode) or not HasCompatibleRuntime then
    Result := Format('WebView2 109 离线安装未完成（返回码 %d）。请检查当前用户的安装权限后重试。', [ExitCode]);
end;
#endif
