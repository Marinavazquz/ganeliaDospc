#define MyAppName "Galenia"
#define MyAppVersion "1.0.0"
#define MyAppPublisher "Symetry"
#define MyAppURL "https://www.symetry.com.mx"
#define MyAppExeName "galenia_app.exe"

[Setup]
AppId={{5D294339-F133-4C61-9C1B-9CDFBCDC1C73}}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}
DefaultDirName={autopf}\{#MyAppName}
DisableProgramGroupPage=yes
OutputBaseFilename=galenia
Compression=lzma
SolidCompression=yes
WizardStyle=modern
SetupIconFile=app_icon.ico
UninstallDisplayIcon={app}\app_icon.ico

[Languages]
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "bus\*"; DestDir: "{app}\bus"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "vcredist_x64.exe"; DestDir: "{tmp}"; Flags: deleteafterinstall
Source: "vcredist_x86.exe"; DestDir: "{tmp}"; Flags: deleteafterinstall

[Dirs]
Name: "{app}\bus"; Permissions: users-modify
Name: "{app}"; Permissions: users-modify

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{tmp}\vcredist_x64.exe"; Parameters: "/verysilent"; Flags: waituntilterminated
Filename: "{tmp}\vcredist_x86.exe"; Parameters: "/verysilent"; Flags: waituntilterminated
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#MyAppName}}"; Flags: nowait postinstall skipifsilent
Filename: "{app}\bus\S_SDK.EXE"; Flags: nowait

[Registry]
;Root: HKCU; Subkey: "SOFTWARE\Microsoft\Windows\CurrentVersion\Run"; \
;ValueType: string; ValueName: "SDKSymetryStartup"; ValueData: """{app}\bus\S_SDK.EXE"""; \
;Flags: uninsdeletevalue

[UninstallRun]
Filename: "taskkill.exe"; Parameters: "/im S_SDK.EXE"; Flags: runhidden
Filename: "taskkill.exe"; Parameters: "/f /im S_SDK.EXE"; Flags: runhidden