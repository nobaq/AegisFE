# Rassemble les chaînes passées à tr(), tr_n(), Affichage.nombre() et Affichage._t() dans i18n/textes.csv.
# Les clés sont les textes français eux-mêmes : la colonne fr les reprend telles quelles.
# Usage : powershell -File outils\extraire_textes.ps1
$racine = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding $false
$motifs = @(
	'\btr\("((?:[^"\\]|\\.)*)"\)',
	'\btr_n\("((?:[^"\\]|\\.)*)",\s*"((?:[^"\\]|\\.)*)"',
	'\bnombre\([^"]*?"((?:[^"\\]|\\.)*)",\s*"((?:[^"\\]|\\.)*)"',
	'\b_t\("((?:[^"\\]|\\.)*)"\)',
	'"texte":\s*"((?:[^"\\]|\\.)*)"'
)
$cles = New-Object 'System.Collections.Generic.SortedSet[string]' ([StringComparer]::Ordinal)
Get-ChildItem -Path $racine -Recurse -Filter *.gd | Where-Object { $_.FullName -notmatch '\\\.godot\\|\\addons\\' } | ForEach-Object {
	$texte = [IO.File]::ReadAllText($_.FullName, $utf8)
	foreach ($motif in $motifs) {
		foreach ($m in [regex]::Matches($texte, $motif)) {
			for ($g = 1; $g -lt $m.Groups.Count; $g++) {
				if ($m.Groups[$g].Success) { [void]$cles.Add(($m.Groups[$g].Value -replace '\\"', '"')) }
			}
		}
	}
}
$lignes = @('keys,fr')
foreach ($cle in $cles) {
	$champ = '"' + ($cle -replace '"', '""') + '"'
	$lignes += "$champ,$champ"
}
$dossier = Join-Path $racine 'i18n'
New-Item -ItemType Directory -Force $dossier | Out-Null
[IO.File]::WriteAllText((Join-Path $dossier 'textes.csv'), (($lignes -join "`n") + "`n"), $utf8)
Write-Output ("{0} textes" -f $cles.Count)
