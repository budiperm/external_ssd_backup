# External SSD Backup for Windows 11

This package backs up selected folders to a BitLocker-protected external SSD.

## App Menu

Double-click:

```text
External SSD Backup.cmd
```

This opens the main menu for setup, manual backup, scheduling, drive listing, and task status.

## Install Like an App

Double-click:

```text
install-app.cmd
```

This installs the tool to:

```text
%LOCALAPPDATA%\ExternalSsdBackup
```

It also creates Start Menu and Desktop shortcuts named `External SSD Backup`.
It also creates a `Run Backup Now` shortcut so manual backups can be started directly without opening the menu.
The shortcuts use separate backup-themed icons for the main menu and manual backup launcher.

To uninstall the app files and shortcuts, run:

```text
uninstall-app.cmd
```

Uninstalling does not remove backup data from the external SSD.

## Build Windows Installer

This repo includes an Inno Setup script:

```text
ExternalSsdBackup.iss
```

To build the installer:

1. Install Inno Setup.
2. Double-click `build-installer.cmd`.

You can also open `ExternalSsdBackup.iss` in Inno Setup Compiler and click Compile.

The installer output is created in:

```text
dist\ExternalSsdBackupSetup.exe
```

The Inno installer installs to `%LOCALAPPDATA%\ExternalSsdBackup`, creates Start Menu shortcuts, optionally creates a Desktop shortcut, and removes scheduled tasks during uninstall. It does not delete backup data from the external SSD.

It creates:

- `Backups\Current` - fast incremental mirror using Robocopy.
- `Backups\Archives` - full ZIP archives by schedule period, retaining the latest 3.
- `Backups\Logs` - run logs on the external SSD.
- `Backups\BACKUP_IN_PROGRESS_DO_NOT_UNPLUG.json` - temporary marker while a backup is running.

During backup, a small indicator window appears saying not to unplug the SSD. It closes automatically when the backup finishes.

## 1. Configure

Run the interactive setup:

```text
setup.cmd
```

It lets you choose source folders with a browse dialog, select the connected external SSD, and save `config.json`.

You can also edit `config.json` manually.

To see your current drive letters and volume labels, run:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\list-drives.ps1
```

Set your source folders:

```json
"SourcePaths": [
  "C:\\Users\\permadi.budiman\\Documents",
  "C:\\Users\\permadi.budiman\\Pictures"
]
```

Set either the external SSD drive letter:

```json
"DriveLetter": "E",
"VolumeLabel": ""
```

Or the external SSD volume label:

```json
"DriveLetter": "",
"VolumeLabel": "BACKUPSSD"
```

Using `VolumeLabel` is usually better because Windows can change external drive letters.

## 2. Manual Run

Double-click:

```text
run-backup.cmd
```

The app must be configured first using `setup.cmd` or the main menu. The external SSD must be connected and BitLocker-unlocked first. Auto-unlock is recommended for scheduled backups.

If an archive already exists for the current archive period, manual backup asks whether to skip archive creation or overwrite the existing archive. Scheduled and backup-on-connect runs skip the existing archive automatically.

## 3. Install Backup Schedule

Double-click:

```text
install-scheduled-task.cmd
```

Or open PowerShell in this folder and run:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\install-scheduled-task.ps1 -At 20:00
```

This creates a Windows Scheduled Task named `External SSD Daily Backup`. The interactive installer supports daily, every N days, weekly, and monthly schedules. The schedule choice also controls the archive period used by manual backups. Monthly schedules use a daily Windows trigger with an app-side monthly guard because this Windows ScheduledTasks module does not expose a native monthly trigger.

## 4. Install Drive-Connected Backup

To run backup when the configured SSD is connected while you are signed in:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\install-drive-watcher-task.ps1
```

This installs a watcher that starts at logon and reacts to newly connected drives. It uses a per-user Startup registration, so it does not need administrator rights.

After installing the watcher, it starts immediately. In the status view, `Backup-on-connect watcher process` should show `Running` while you are signed in.

The connect watcher runs when the configured SSD appears. It is not a live file-sync watcher. If the SSD is already connected and you add files to a source folder, run option 2 or wait for the configured schedule.

The watcher checks every 5 seconds. When testing reconnect behavior, leave the SSD disconnected for at least 5 seconds before plugging it back in. A short 15-second cooldown prevents accidental duplicate runs.

Running menu option 4 again restarts the watcher process, so updates to the watcher script take effect immediately.

## 5. BitLocker Notes

For automatic runs, the external SSD must be unlockable without manual input. In Windows:

1. Connect and unlock the SSD.
2. Open Control Panel.
3. Go to BitLocker Drive Encryption.
4. Enable auto-unlock for the external SSD.

You can also use:

```powershell
manage-bde -autounlock -enable E:
```

Replace `E:` with the external SSD drive letter.

## Restore

The latest mirror is in:

```text
ExternalSSD:\Backups\Current
```

ZIP archives are in:

```text
ExternalSSD:\Backups\Archives
```
