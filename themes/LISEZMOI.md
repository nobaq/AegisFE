# Modifier la direction artistique d'AegisFE

Ce guide sert à toute personne, ou toute IA, qui veut changer l'apparence d'AegisFE
sans toucher au fonctionnement (scan, scraping, lancement des jeux).

## Fichiers autorisés

| Quoi | Où |
|---|---|
| Couleurs des 3 thèmes, taille du texte, marges | `themes/musee.tres` (Bleu Nuit), `themes/oled.tres` (OLED Noir Pur), `themes/canape.tres` (Mode Canapé) |
| Liste des jetons de couleur et teintes dérivées | `themes/palette.gd` |
| Forme des boutons, cartes, champs, arrondis, ombres, tailles de police | `themes/fabrique_theme.gd` |
| Polices | `polices/` (licence libre OFL uniquement) |
| Icônes (SVG) et images | `icones/`, `images/` |
| Couleur et sigle de chaque console, couleurs de famille | `data/plateformes.json` (champs `couleur`, `sigle`, `familles` seulement) |

Toutes les couleurs de l'interface viennent des jetons de `palette.gd`. Les scènes
n'écrivent plus de couleur en dur : elles demandent `Config.palette()`.

## Fichiers interdits

- `autoload/` : services (réglages, bibliothèque, scraping, lancement, journal)
- `data/emulateurs_*.json` : commandes des émulateurs
- `export_presets.cfg`, `project.godot`, `secrets.cfg`
- la logique des scènes (`scenes/*.gd`, `composants/*.gd`), sauf pour ajuster la
  mise en page d'un élément précis

## Règles à garder

- Tous les textes restent en français.
- Moteur de rendu « Compatibilité » (Android) : pas de shaders avancés.
- Anneau de focus très visible : l'appli se parcourt à la manette seule.
- Cibles tactiles d'au moins 52 px en format tactile.
- Le Mode Canapé agrandit le texte d'environ 20 % (`echelle = 1.2`).

## Vérifier après une modification

```powershell
H:\Studio\Outils\Godot\Godot_v4.7.2-stable_win64_console.exe --headless --path H:\Studio\Projets\AegisFE --import --quit
H:\Studio\Outils\Godot\Godot_v4.7.2-stable_win64_console.exe --headless --path H:\Studio\Projets\AegisFE res://tests/test_navigation.tscn
H:\Studio\Outils\Godot\Godot_v4.7.2-stable_win64_console.exe --path H:\Studio\Projets\AegisFE res://tests/captures.tscn
```

La dernière commande enregistre des captures de tous les écrans dans `tests/captures/`.
