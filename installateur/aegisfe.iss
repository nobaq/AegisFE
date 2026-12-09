; Installateur Windows d'AegisFE (Inno Setup 6).
; Compilation : ISCC.exe installateur\aegisfe.iss
; Par défaut, l'exécutable est pris dans l'export Windows voisin du projet
; (..\..\Exports\AegisFE\windows) ; autre emplacement : ISCC /DSource=<dossier> …
; Installation pour l'utilisateur courant, sans droits administrateur ; le
; dossier d'installation se choisit (n'importe quel disque). Les données
; d'AegisFE (base, médias, réglages) restent dans le dossier choisi par
; l'assistant de premier lancement : la désinstallation n'y touche pas.

#define Nom "AegisFE"
#ifndef Version
  #define Version "0.2.0"
#endif
#ifndef Source
  #define Source "..\..\..\Exports\AegisFE\windows"
#endif
#ifndef Sortie
  #define Sortie "..\..\..\Exports\AegisFE\installateur"
#endif

[Setup]
AppId={{892BF723-BF0A-4AAD-AA1A-2F163712510E}
AppName={#Nom}
AppVersion={#Version}
AppPublisher={#Nom}
AppComments=Frontend d'émulation. Données et médias : ScreenScraper.fr
DefaultDirName={autopf}\{#Nom}
DefaultGroupName={#Nom}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
OutputDir={#Sortie}
OutputBaseFilename=AegisFE-{#Version}-installation
SetupIconFile=..\images\icone.ico
UninstallDisplayIcon={app}\AegisFE.exe
Compression=lzma2/ultra
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"

[Tasks]
Name: "bureau"; Description: "Créer un raccourci sur le Bureau"; Flags: unchecked
Name: "demarrage"; Description: "Lancer AegisFE à l'ouverture de la session Windows"; Flags: unchecked

[Files]
Source: "{#Source}\AegisFE.exe"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#Nom}"; Filename: "{app}\AegisFE.exe"
Name: "{autodesktop}\{#Nom}"; Filename: "{app}\AegisFE.exe"; Tasks: bureau

[Registry]
; Même valeur que le réglage « Lancer avec Windows » de l'appli (Paramètres › Apparence).
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "AegisFE"; ValueData: """{app}\AegisFE.exe"""; Tasks: demarrage; Flags: uninsdeletevalue

[Run]
Filename: "{app}\AegisFE.exe"; Description: "Lancer AegisFE"; Flags: nowait postinstall skipifsilent
