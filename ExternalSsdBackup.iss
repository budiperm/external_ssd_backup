#define MyAppName "External SSD Backup"
#define MyAppVersion "1.0.0"
#define MyAppPublisher "Local Tools"
#define MyAppExeName "External SSD Backup.cmd"

[Setup]
AppId={{7D3D39CF-9F38-49A6-A597-F8AA5E07A2E1}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={localappdata}\ExternalSsdBackup
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
OutputDir=dist
OutputBaseFilename=ExternalSsdBackupSetup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest
UninstallDisplayName={#MyAppName}
SetupIconFile=icons\app.ico

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a Desktop shortcut"; GroupDescription: "Additional shortcuts:"; Flags: unchecked

[Files]
Source: "External SSD Backup.cmd"; DestDir: "{app}"; Flags: ignoreversion
Source: "Run Backup Now.cmd"; DestDir: "{app}"; Flags: ignoreversion
Source: "run-backup.cmd"; DestDir: "{app}"; Flags: ignoreversion
Source: "setup.cmd"; DestDir: "{app}"; Flags: ignoreversion
Source: "install-scheduled-task.cmd"; DestDir: "{app}"; Flags: ignoreversion
Source: "install-drive-watcher-task.cmd"; DestDir: "{app}"; Flags: ignoreversion
Source: "install-drive-watcher-task.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "backup.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "backup-indicator.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "setup.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "menu.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "install-scheduled-task.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "watch-drive.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "list-drives.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "remove-scheduled-tasks.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "config.json"; DestDir: "{app}"; Flags: onlyifdoesntexist
Source: "icons\app.ico"; DestDir: "{app}\icons"; Flags: ignoreversion
Source: "icons\run-backup.ico"; DestDir: "{app}\icons"; Flags: ignoreversion

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; IconFilename: "{app}\icons\app.ico"
Name: "{group}\Run Backup Now"; Filename: "{app}\Run Backup Now.cmd"; WorkingDir: "{app}"; IconFilename: "{app}\icons\run-backup.ico"
Name: "{group}\Uninstall {#MyAppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; IconFilename: "{app}\icons\app.ico"; Tasks: desktopicon
Name: "{autodesktop}\Run Backup Now"; Filename: "{app}\Run Backup Now.cmd"; WorkingDir: "{app}"; IconFilename: "{app}\icons\run-backup.ico"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Launch {#MyAppName}"; Flags: postinstall nowait skipifsilent

[UninstallRun]
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\remove-scheduled-tasks.ps1"""; Flags: runhidden; RunOnceId: "RemoveScheduledTasks"

[UninstallDelete]
Type: filesandordirs; Name: "{app}\Logs"
Type: files; Name: "{app}\.watcher-last-run"
Type: files; Name: "{app}\backup-status.json"
