#define ViewerName "LumaLeaf Viewer"
#define ViewerExe "lumaleaf_viewer.exe"
#define ViewerUrl "https://github.com/LumaLeaf/lumaleaf-viewer"

; Registration identity. Keep the stable ProgID, RegisteredApplications name
; and AppId unless a future release deliberately owns a migration.
#ifdef IsolatedTest
  #define ClassesRoot "Software\LumaLeaf\ViewerIsolatedTest\Classes"
  #define CapabilitiesRoot "Software\LumaLeaf\ViewerIsolatedTest\Capabilities"
  #define RegisteredApplicationsRoot "Software\LumaLeaf\ViewerIsolatedTest\RegisteredApplications"
#else
  #define ClassesRoot "Software\Classes"
  #define CapabilitiesRoot "Software\LumaLeaf\Viewer\Capabilities"
  #define RegisteredApplicationsRoot "Software\RegisteredApplications"
#endif

[Setup]
#ifdef IsolatedTest
#ifndef TestAppId
  #define TestAppId "LumaLeaf.Viewer.InstallationTest"
#endif
AppId={#TestAppId}
CreateUninstallRegKey=no
UsePreviousAppDir=no
DefaultDirName={tmp}\LumaLeaf Viewer Isolated Test
#else
AppId={{B9DEC0A7-E021-42D6-9DA1-3444DB23A6A4}
DefaultDirName={localappdata}\Programs\{#ViewerName}
ChangesAssociations=yes
#endif
AppName={#ViewerName}
AppVersion={#ViewerVersion}
AppPublisher=LumaLeaf
AppPublisherURL={#ViewerUrl}
AppSupportURL={#ViewerUrl}/issues
AppUpdatesURL={#ViewerUrl}/releases/latest
VersionInfoVersion={#ViewerVersion}.0
VersionInfoDescription={#ViewerName} Setup
VersionInfoProductName={#ViewerName}
UninstallDisplayIcon={app}\{#ViewerExe}
SetupIconFile=..\runner\resources\app_icon.ico
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
WizardStyle=modern dynamic
DisableProgramGroupPage=yes
DisableDirPage=auto
DisableReadyPage=yes
Compression=lzma2
SolidCompression=yes
CloseApplications=yes
CloseApplicationsFilter={#ViewerExe}
RestartApplications=no
ShowLanguageDialog=no

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "zh"; MessagesFile: "{#ChineseMessages}"

[CustomMessages]
en.AddOpenWith=Show LumaLeaf Viewer in the Open with menu for PNG, JPEG, QWIR and QWB documents
zh.AddOpenWith=在 PNG、JPEG、QWIR 与 QWB 文档的“打开方式”中显示 LumaLeaf Viewer
en.AppDescription=View supported images and projects with LumaLeaf Viewer.
zh.AppDescription=使用 LumaLeaf Viewer 查看受支持的图片与工程。
en.DefaultAppsLink=Set default image app in Windows
zh.DefaultAppsLink=在 Windows 中设置默认图片应用
en.NewerInstalled=A newer version is already installed in this folder. Please use a newer installer.
zh.NewerInstalled=该目录已安装更高版本的 LumaLeaf Viewer，请使用更新的安装包。
en.RemoveAssociationWarning=If LumaLeaf Viewer is your default app for supported image or project documents, removing its registration makes those associations stop working until Windows or another app takes over. Continue?
zh.RemoveAssociationWarning=如果 LumaLeaf Viewer 当前是受支持图片或工程文档的默认应用，撤销注册会使这些关联失效，直到 Windows 或其他应用接管。是否继续？
en.UninstallAssociationWarning=LumaLeaf Viewer is registered for supported image and project documents. Uninstalling removes only its own entries; Windows keeps your current default choices untouched. Continue?
zh.UninstallAssociationWarning=LumaLeaf Viewer 已注册为受支持的图片与工程文档应用。卸载只移除本应用自己的条目，不会改动你在 Windows 中当前的选择。是否继续？

[Files]
Source: "{#ReleaseDir}\{#ViewerExe}"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#ReleaseDir}\*.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#ReleaseDir}\native_assets.json"; DestDir: "{app}"; Flags: ignoreversion skipifsourcedoesntexist
Source: "{#ReleaseDir}\data\*"; DestDir: "{app}\data"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "lumaleaf-installed.marker"; DestDir: "{app}"; Flags: ignoreversion

[Tasks]
#ifndef IsolatedTest
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked
#endif
Name: "openwith"; Description: "{cm:AddOpenWith}"

#ifndef IsolatedTest
[Icons]
Name: "{userprograms}\{#ViewerName}"; Filename: "{app}\{#ViewerExe}"; WorkingDir: "{app}"
Name: "{userdesktop}\{#ViewerName}"; Filename: "{app}\{#ViewerExe}"; WorkingDir: "{app}"; Tasks: desktopicon
#endif

[Registry]
; Offer Viewer as an optional Open with app. Never write a file extension's
; default value, Explorer UserChoice, or another application's ProgID.
; All registration is removed only while this installation still owns it.
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.Image"; ValueType: string; ValueName: ""; ValueData: "Image document"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.Image\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"",-102"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.Image\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"" ""%1"""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\.png\OpenWithProgids"; ValueType: string; ValueName: "LumaLeaf.Viewer.Image"; ValueData: ""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\.jpg\OpenWithProgids"; ValueType: string; ValueName: "LumaLeaf.Viewer.Image"; ValueData: ""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\.jpeg\OpenWithProgids"; ValueType: string; ValueName: "LumaLeaf.Viewer.Image"; ValueData: ""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\.qwir\OpenWithProgids"; ValueType: string; ValueName: "LumaLeaf.Viewer.Image"; ValueData: ""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\.qwb\OpenWithProgids"; ValueType: string; ValueName: "LumaLeaf.Viewer.Image"; ValueData: ""; Tasks: openwith
Root: HKCU; Subkey: "{#RegisteredApplicationsRoot}"; ValueType: string; ValueName: "LumaLeaf Viewer"; ValueData: "{#CapabilitiesRoot}"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}"; ValueType: string; ValueName: "ApplicationName"; ValueData: "LumaLeaf Viewer"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}"; ValueType: string; ValueName: "ApplicationDescription"; ValueData: "{cm:AppDescription}"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}"; ValueType: string; ValueName: "ApplicationIcon"; ValueData: """{app}\{#ViewerExe}"",0"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}"; ValueType: string; ValueName: "InstallPath"; ValueData: "{app}"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}\FileAssociations"; ValueType: string; ValueName: ".png"; ValueData: "LumaLeaf.Viewer.Image"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}\FileAssociations"; ValueType: string; ValueName: ".jpg"; ValueData: "LumaLeaf.Viewer.Image"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}\FileAssociations"; ValueType: string; ValueName: ".jpeg"; ValueData: "LumaLeaf.Viewer.Image"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}\FileAssociations"; ValueType: string; ValueName: ".qwir"; ValueData: "LumaLeaf.Viewer.Image"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}\FileAssociations"; ValueType: string; ValueName: ".qwb"; ValueData: "LumaLeaf.Viewer.Image"; Tasks: openwith

#ifndef IsolatedTest
[Run]
; The finish-page link is a separate opt-in. It never runs after a silent,
; upgrade, repair or unregistered install.
Filename: "ms-settings:defaultapps"; Description: "{cm:DefaultAppsLink}"; Flags: postinstall shellexec runasoriginaluser nowait skipifsilent unchecked; Check: OfferDefaultApps
Filename: "{app}\{#ViewerExe}"; WorkingDir: "{app}"; Description: "{cm:LaunchProgram,{#ViewerName}}"; Flags: postinstall nowait skipifsilent
#endif

[Code]
const
  AssociationClasses = '{#ClassesRoot}';
  AssociationCapabilities = '{#CapabilitiesRoot}';
  AssociationRegisteredApps = '{#RegisteredApplicationsRoot}';
  AssociationProgId = 'LumaLeaf.Viewer.Image';
  AssociationRegisteredName = 'LumaLeaf Viewer';
#ifdef IsolatedTest
  IsolatedBuild = True;
#else
  IsolatedBuild = False;
#endif

var
  WasInstalled: Boolean;

function InitializeSetup(): Boolean;
begin
  WasInstalled := False;
  Result := True;
end;

function OwnsAssociation(): Boolean;
var
  InstalledTo: String;
begin
  // The install path is written next to the capabilities and compared with
  // this installation's own directory, never with another app's command.
  Result := RegQueryStringValue(HKCU, AssociationCapabilities, 'InstallPath',
    InstalledTo) and
    (CompareText(InstalledTo, ExpandConstant('{app}')) = 0);
end;

function IsDefaultFor(Extension: String): Boolean;
var
  Value: String;
  UserChoicePath: String;
begin
  UserChoicePath := 'Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\' +
    Extension + '\UserChoice';
  Result := RegQueryStringValue(HKCU, UserChoicePath, 'ProgId', Value) and
    (CompareText(Value, AssociationProgId) = 0);
end;

function MayBeDefault(): Boolean;
begin
  Result := IsDefaultFor('.png') or IsDefaultFor('.jpg') or
    IsDefaultFor('.jpeg') or IsDefaultFor('.qwir') or IsDefaultFor('.qwb');
end;

procedure RemoveOwnedAssociation();
begin
  Log('Association cleanup for: ' + ExpandConstant('{app}'));
  // A newer copy may own the same ProgID. If its command is registered, the
  // old uninstaller or an unselected optional task must leave everything alone.
  if not OwnsAssociation() then
  begin
    Log('Association not owned; nothing removed.');
    Exit;
  end;
  Log('Association owned; removing this copy''s values.');
  RegDeleteValue(HKCU, AssociationClasses + '\.png\OpenWithProgids', AssociationProgId);
  RegDeleteValue(HKCU, AssociationClasses + '\.jpg\OpenWithProgids', AssociationProgId);
  RegDeleteValue(HKCU, AssociationClasses + '\.jpeg\OpenWithProgids', AssociationProgId);
  RegDeleteValue(HKCU, AssociationClasses + '\.qwir\OpenWithProgids', AssociationProgId);
  RegDeleteValue(HKCU, AssociationClasses + '\.qwb\OpenWithProgids', AssociationProgId);
  RegDeleteValue(HKCU, AssociationRegisteredApps, AssociationRegisteredName);
  if RegKeyExists(HKCU, AssociationCapabilities) then
    RegDeleteKeyIncludingSubkeys(HKCU, AssociationCapabilities);
  if RegKeyExists(HKCU, AssociationClasses + '\' + AssociationProgId) then
    RegDeleteKeyIncludingSubkeys(HKCU, AssociationClasses + '\' + AssociationProgId);
end;

function OfferDefaultApps(): Boolean;
begin
  Result := (not WasInstalled) and WizardIsTaskSelected('openwith');
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if IsolatedBuild or WizardSilent or (CurPageID <> wpSelectTasks) then
    Exit;
  WasInstalled := FileExists(ExpandConstant('{app}\lumaleaf-installed.marker'));
  if (not WizardIsTaskSelected('openwith')) and OwnsAssociation() and
     MayBeDefault() then
    Result := MsgBox(ExpandConstant('{cm:RemoveAssociationWarning}'),
      mbConfirmation, MB_YESNO) = IDYES;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  Log('CurStepChanged: ' + IntToStr(Ord(CurStep)));
  if CurStep = ssInstall then
    WasInstalled := FileExists(ExpandConstant('{app}\lumaleaf-installed.marker'));
  if (CurStep = ssPostInstall) and (not WizardIsTaskSelected('openwith')) then
    RemoveOwnedAssociation();
end;

function InitializeUninstall(): Boolean;
begin
  Result := True;
  if IsolatedBuild or UninstallSilent then
    Exit;
  if OwnsAssociation() and MayBeDefault() then
    Result := MsgBox(ExpandConstant('{cm:UninstallAssociationWarning}'),
      mbConfirmation, MB_YESNO) = IDYES;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
    RemoveOwnedAssociation();
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Existing, Incoming: Int64;
begin
  Result := '';
  { Compare the three release components only, allowing same-version repairs. }
  if GetPackedVersion(ExpandConstant('{app}\{#ViewerExe}'), Existing) and
     StrToVersion('{#ViewerVersion}.65535', Incoming) and
     (ComparePackedVersion(Existing, Incoming) > 0) then
    Result := CustomMessage('NewerInstalled');
end;
