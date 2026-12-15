; StickyNote / 悬浮笔记 — Inno Setup 6 script
;
; 用法:
;   1. 先在项目根目录执行 `flutter build windows --release`
;   2. 用 Inno Setup 6 打开本文件编译，或运行 installer\build_installer.bat
;
; 说明:
;   - 安装包只打包 build\windows\x64\runner\Release 下的产物；
;     可用 ISCC /DReleaseDir=<path> 覆盖 Release 目录。
;   - 安装时写入 HKCU\Software\SuspensionNote\InstallLanguage，
;     应用首次启动时据此决定界面语言（中文/英文），与旧版安装包保持一致。
;   - 便签数据位于用户「文档\logbox.hive」，卸载不删除（除非用户自己勾选）。

#ifndef AppVersion
  #define AppVersion "0.1.4"
#endif
#ifndef ReleaseDir
  #define ReleaseDir "..\build\windows\x64\runner\Release"
#endif

[Setup]
; AppId 保持稳定，后续版本才能覆盖升级同一安装
AppId={{7B2C0E54-1F6A-4E2B-9D31-5C0A8F6D3A21}
AppName=Suspension Note
AppVersion={#AppVersion}
AppVerName=Suspension Note {#AppVersion}
AppPublisher=SuspensionNote
AppPublisherURL=https://github.com/TMHCastle/StickyNote
AppSupportURL=https://github.com/TMHCastle/StickyNote/issues
DefaultDirName={autopf}\SuspensionNote
DefaultGroupName=Suspension Note
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..\dist
OutputBaseFilename=StickyNote_Setup_{#AppVersion}
SetupIconFile=..\assets\icon_256x256.ico
UninstallDisplayIcon={app}\floating_log_app.exe
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
; 先关掉正在运行的实例再升级，避免替换 exe 被占用
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "chinesesimp"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#ReleaseDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{userprograms}\Suspension Note\Suspension Note"; Filename: "{app}\floating_log_app.exe"; WorkingDir: "{app}"
; 桌面快捷方式沿用旧安装包的英文名 StickyNote
Name: "{userdesktop}\StickyNote"; Filename: "{app}\floating_log_app.exe"; WorkingDir: "{app}"; Tasks: desktopicon
Name: "{userprograms}\Suspension Note\Uninstall"; Filename: "{uninstallexe}"

[Run]
Filename: "{app}\floating_log_app.exe"; Description: "{cm:LaunchProgram,Suspension Note}"; Flags: nowait postinstall skipifsilent

[Registry]
; 应用首次启动读取它来决定默认语言（见 lib/providers/log_provider.dart _detectInstallLocale）
Root: HKCU; Subkey: "Software\SuspensionNote"; ValueType: string; ValueName: "InstallLanguage"; ValueData: "{language}"; Flags: uninsdeletekey

[Code]
// 升级/卸载时提示用户：便签数据在「文档\logbox.hive」，不会随程序删除
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usPostUninstall then
  begin
    // 只清理安装写入的自启项（卸载后不应残留指向已删除 exe 的启动项）
    RegDeleteValue(HKEY_CURRENT_USER,
      'Software\Microsoft\Windows\CurrentVersion\Run', 'StickyNote');
  end;
end;
