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
OutputBaseFilename=ZhongYuToolBox-Next-v1.6.1-Windows7-SP1-x64-preview-setup
WizardStyle=modern
Compression=lzma2
SolidCompression=yes

[Languages]
Name: "chinesesimplified"; MessagesFile: "ChineseSimplified.isl"

[Files]
Source: "{#Payload}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式"; Flags: unchecked

[Icons]
Name: "{userprograms}\中育工具箱 Next (Windows 7)"; Filename: "{app}\Next-Win7.exe"; WorkingDir: "{app}"
Name: "{userdesktop}\中育工具箱 Next (Windows 7)"; Filename: "{app}\Next-Win7.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\Next-Win7.exe"; Description: "启动中育工具箱 Next"; Flags: nowait postinstall skipifsilent
