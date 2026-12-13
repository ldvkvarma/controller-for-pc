; Inno Setup 6 Installer Script for PC Remote Controller (Windows Server)
; Prerequisite: run .\packaging\build_windows_exe.ps1 first to create dist\PCRemoteServer\

#define MyAppName "Controller Server"
#define MyAppVersion "1.0.0"
#define MyAppExeName "PCRemoteServer.exe"

[Setup]
AppId={{8D6B4F9E-4B1C-44D2-A7C2-9B24F51A7E10}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
DefaultDirName={localappdata}\Programs\PCRemoteController
DefaultGroupName=Controller
SetupIconFile=app_logo.ico
PrivilegesRequired=lowest
OutputDir=..\dist\installer
OutputBaseFilename=PCRemoteControllerSetup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a &Desktop shortcut"; GroupDescription: "Additional shortcuts:"
Name: "autostart"; Description: "Start automatically when I sign in to Windows"; GroupDescription: "Startup:"

[Files]
Source: "..\dist\PCRemoteServer\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"
Name: "{group}\Uninstall {#MyAppName}"; Filename: "{uninstallexe}"
Name: "{userdesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; Tasks: desktopicon
Name: "{userstartup}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; Tasks: autostart

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Launch {#MyAppName}"; Flags: nowait postinstall skipifsilent
