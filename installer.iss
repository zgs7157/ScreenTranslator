; ScreenTranslator 安装包脚本（Inno Setup 6）
; 约定：不创建桌面/开始菜单快捷方式，卸载走“设置 → 应用”里的条目

#define MyAppName "ScreenTranslator"
#define MyAppVersion "1.0.2"
#define MyAppPublisher "zgsppp"
#define MyAppURL "https://gitee.com/zgsppp/ScreenTranslator"
#define MyAppExeName "ScreenTranslator.exe"

[Setup]
AppId={{8E4B2A61-5C3D-4F7A-9B21-7D6E3C1A5F42}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}/releases
VersionInfoVersion=1.0.2.0
VersionInfoDescription=指定窗口画面实时翻译
VersionInfoProductName={#MyAppName}
DefaultDirName={code:GetDefaultDir}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
DisableDirPage=no
AllowNoIcons=yes
LicenseFile=LICENSE
OutputDir=installer
OutputBaseFilename=ScreenTranslator-Setup-{#MyAppVersion}
SetupIconFile=app.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
UninstallDisplayName={#MyAppName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
CloseApplications=yes
RestartApplications=no
Uninstallable=yes

[Languages]
Name: "chs"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "创建桌面图标"; GroupDescription: "可选："; Flags: unchecked
Name: "startmenu"; Description: "创建开始菜单图标"; GroupDescription: "可选："; Flags: unchecked

[Files]
Source: "release2\ScreenTranslator\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "使用说明.txt"; DestDir: "{app}"; Flags: ignoreversion isreadme

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: startmenu
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "现在启动 {#MyAppName}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
Type: filesandordirs; Name: "{app}\config.json"
Type: filesandordirs; Name: "{app}\selftest.log"

[Code]
function GetDefaultDir(Param: string): string;
begin
  { 有 D 盘就装 D:\app，否则落 Program Files }
  if DirExists('D:\') then
    Result := 'D:\app\ScreenTranslator'
  else
    Result := ExpandConstant('{autopf}\ScreenTranslator');
end;
