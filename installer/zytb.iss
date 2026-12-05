#ifndef MyAppVersion
  #define MyAppVersion "0.0.0"
#endif

#define MyAppName "中育ToolBox"
#define MyAppPublisher "Loshop Studio"
#define MyAppURL "https://www.loshop.com.cn"
#define MyAppExeName "zhongyu_toolbox.exe"

[Setup]
AppId={{4E33075F-2B2A-4A0A-A973-DA832346F284}}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}
LicenseFile=c.rtf
DefaultDirName={autopf}\{#MyAppName}
UninstallDisplayIcon={app}\{#MyAppExeName}
UninstallDisplayName={#MyAppName}
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DisableProgramGroupPage=yes
OutputDir=..\build\installer
OutputBaseFilename=zhongyu-toolbox-windows-v{#MyAppVersion}-setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
SolidCompression=yes
Compression=lzma2/max

; —— 外观：MD3E 风格向导 ——
; modern = 白色内容区、隐藏分隔线；6.5+ 再叠加 dynamic（跟随系统亮/暗色）
#if VER >= EncodeVer(6,5,0)
WizardStyle=modern dynamic
#else
WizardStyle=modern
#endif
WizardSizePercent=110
; 左侧欢迎图（1x / 2x，Inno 会按 DPI 选最接近的一张）
WizardImageFile=assets\wizard-328x628.png,assets\wizard-164x314.png
WizardImageBackColor=$FBF6F7
WizardImageStretch=yes
; 右上角小图，保持透明圆角
WizardSmallImageFile=assets\wizard-small-110x110.png,assets\wizard-small-55x55.png
WizardSmallImageBackColor=$FBF6F7

[Languages]
Name: "chinesesimplified"; MessagesFile: "ChineseSimplified.isl"

[Messages]
chinesesimplified.WelcomeLabel2=这将会在你的电脑上安装 [name/ver]。%n%n云笔记、图库、测评、错题本、专栏、随身答，一个客户端搞定；支持本地插件与 MCP，开源无广告。%n%n点击「下一步」继续。
chinesesimplified.FinishedLabel=中育Toolbox 已安装完成。%n%n现在可以直接开始使用；有新版本时客户端会在启动时提示更新。

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式"; GroupDescription: "附加快捷方式:"; Flags: unchecked

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "启动 {#MyAppName}"; Flags: nowait postinstall skipifsilent
