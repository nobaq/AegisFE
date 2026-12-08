# Exporte l'APK Android signé avec la clé de publication.
# Le mot de passe est demandé à chaque fois et ne passe que par une variable
# d'environnement de ce processus : il n'est jamais écrit dans un fichier.
# L'atelier est le dossier qui contient Projets\AegisFE (ici H:\Studio).
param(
    [string]$Cle = "",
    [string]$Alias = "aegisfe",
    [string]$Sortie = ""
)

$ErrorActionPreference = "Stop"
$projet = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$atelier = (Resolve-Path (Join-Path $projet "..\..")).Path
if ($Cle -eq "") { $Cle = Join-Path $atelier "Cles\aegisfe.keystore" }
if ($Sortie -eq "") { $Sortie = Join-Path $atelier "Exports\AegisFE\android\AegisFE.apk" }

$godot = Get-ChildItem (Join-Path $atelier "Outils\Godot") -Filter "Godot_v4*_win64_console.exe" | Select-Object -First 1
if ($null -eq $godot) { Write-Host "Godot introuvable dans $atelier\Outils\Godot"; exit 1 }
if (-not (Test-Path $Cle)) { Write-Host "Clé introuvable : $Cle"; exit 1 }
New-Item -ItemType Directory -Force (Split-Path $Sortie) | Out-Null

$secret = Read-Host "Mot de passe de la clé" -AsSecureString
$env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH = $Cle
$env:GODOT_ANDROID_KEYSTORE_RELEASE_USER = $Alias
$env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = [System.Net.NetworkCredential]::new("", $secret).Password
$debut = Get-Date
try {
    & $godot.FullName --headless --path $projet --export-release "Android" $Sortie
} finally {
    Remove-Item Env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD -ErrorAction SilentlyContinue
}

if ((Test-Path $Sortie) -and (Get-Item $Sortie).LastWriteTime -gt $debut) {
    Write-Host ""
    Write-Host "APK signé : $Sortie"
} else {
    Write-Host "L'export a échoué : relisez les messages ci-dessus."
    exit 1
}
