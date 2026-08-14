; JW Fusion — Windows installer script (Inno Setup)
;
; What this does: packages the output of `flutter build windows` into a
; single, friendly Setup.exe with Start Menu / Desktop shortcuts and a
; real uninstaller. No admin rights required to install (installs to the
; current user's local app data, same pattern VS Code/Discord use) -
; deliberately chosen so this stays usable by anyone, no UAC prompt.
;
; How to build it:
;   1. Install Inno Setup (free): https://jrsoftware.org/isdl.php
;   2. Run `flutter build windows --release` from the project root first,
;      so build\windows\x64\runner\Release\ exists and is current.
;   3. Open this file in Inno Setup and click Compile (or run ISCC.exe
;      against this file from the command line). The finished installer
;      lands in windows\installer\output\.
;
; Note: this build is unsigned (no code-signing certificate), so Windows
; SmartScreen will show a "Windows protected your PC" prompt on first
; run for anyone who downloads it. That's expected for a small free app
; without a paid certificate - clicking "More info" -> "Run anyway"
; proceeds normally. It's not a sign anything is wrong.

#define MyAppName "JW Fusion"
#define MyAppVersion "0.3.0"
#define MyAppPublisher "JW Fusion"
#define MyAppExeName "jw_fusion.exe"
#define MyAppURL "https://jwfusion.org"

[Setup]
AppId={{4D77F28D-61CE-47C4-B285-7ED6E95D3CAC}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
DefaultDirName={localappdata}\Programs\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
UninstallDisplayIcon={app}\{#MyAppExeName}
OutputDir=output
OutputBaseFilename=JWFusion_Setup_{#MyAppVersion}
SetupIconFile=..\runner\resources\app_icon.ico
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
; AppId staying fixed across every version (above) is what makes this an
; in-place upgrade rather than a fresh install each time - Setup looks up
; the existing install by AppId, reuses the same DefaultDirName, and
; [Files]'s `ignoreversion` flag below forces every file to be overwritten
; regardless of version. CloseApplications makes that overwrite actually
; succeed: if JW Fusion (or a leftover process holding its DLLs) is still
; running when you reinstall, Windows can't overwrite locked files, and a
; silent partial overwrite is exactly what looks like "it didn't update."
; This uses Inno Setup's Restart Manager integration to detect and close
; a running instance automatically instead of failing quietly.
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional shortcuts:"; Flags: unchecked

[Files]
; Pulls in everything flutter build windows produced: the exe, the
; bundled Flutter engine DLL, ICU data, and any plugin DLLs
; (sqlite3.dll, etc.) - recursesubdirs/createallsubdirs keeps the
; data\ and any plugin subfolders intact.
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\Uninstall {#MyAppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Launch {#MyAppName}"; Flags: nowait postinstall skipifsilent
