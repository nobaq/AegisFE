# AegisFE — Votre Musée du Jeu

AegisFE est un frontend d'émulation gratuit pour Windows et Android. Il trouve vos jeux,
les range par console, récupère leurs jaquettes et leurs résumés en français, puis les lance
dans vos émulateurs. Tout se fait à la manette, au clavier, à la souris ou au doigt.

AegisFE ne fournit **aucun jeu, aucun BIOS ni aucun émulateur**. Vous utilisez les vôtres.

## Ce qu'il sait faire

- Détecte les jeux de 32 consoles, des multi-disques (`.m3u`, `.cue`) aux dossiers de jeux.
- Récupère titres, résumés, genres, jaquettes, captures et vidéos sur ScreenScraper.fr, en
  français quand ils existent.
- Lance chaque jeu dans l'émulateur de votre choix, compte le temps de jeu et retient les
  derniers jeux lancés.
- Propose les favoris, le statut de chaque jeu (jamais lancé, en cours, terminé), la recherche
  instantanée, des filtres et une vue en grille ou en liste.
- Offre trois thèmes (Bleu Nuit, OLED Noir Pur, Mode Canapé) et trois formats d'écran :
  bureau/TV, console portable et tactile.

## Installation

### Windows

1. Téléchargez `AegisFE.exe` dans la page **Releases** du dépôt.
2. Placez-le dans le dossier de votre choix et lancez-le.
3. L'assistant de premier lancement vous demande où sont vos jeux et où ranger les données
   d'AegisFE (fiches, images, réglages).

Pour une installation portable (clé USB…), créez un fichier vide `portable.txt` à côté de
`AegisFE.exe` : les données iront dans un dossier `data` voisin.

Émulateurs reconnus : RetroArch et les émulateurs autonomes les plus courants (PCSX2,
RPCS3, Dolphin, DuckStation…). Indiquez leur emplacement dans **Paramètres → Émulateurs**.

### Android

1. Téléchargez `AegisFE.apk` dans la page **Releases** et ouvrez-le sur l'appareil.
2. Android demande d'autoriser l'installation depuis votre navigateur ou votre gestionnaire
   de fichiers. Si Play Protect signale une application inconnue, choisissez
   « Installer quand même ».
3. Installez **RetroArch** depuis le Play Store, puis ses cœurs depuis RetroArch
   (Menu principal → Charger un cœur → Télécharger un cœur).
4. Copiez vos jeux dans un dossier de l'appareil, par exemple `ROMs/megadrive`.
5. Au premier lancement, autorisez l'accès aux fichiers et choisissez ce dossier.

RetroArch du Play Store ne peut lire que son propre dossier : AegisFE y copie le jeu
automatiquement avant de le lancer, sans toucher à l'original.

## Jaquettes et résumés (ScreenScraper)

Créez un compte gratuit sur [screenscraper.fr](https://www.screenscraper.fr), puis
saisissez votre identifiant et votre mot de passe dans **Paramètres → ScreenScraper**.
Les quotas de téléchargement sont ceux de votre compte.

## Vos jeux restent intacts

AegisFE lit vos dossiers de jeux mais ne modifie, ne déplace, ne renomme et ne supprime
jamais aucun fichier. Les images téléchargées et vos réglages vont dans son propre dossier
de données.

## Pour les développeurs

- Moteur : [Godot](https://godotengine.org) 4, en GDScript, rendu « Compatibilité ».
- Les commandes des émulateurs sont dans `data/emulateurs_<systeme>.json`, pas dans le code.
- Le catalogue des consoles est dans `data/plateformes.json`.
- Pour changer l'apparence sans toucher au reste, lisez `themes/LISEZMOI.md`.
- Pour le scraping, copiez `secrets.cfg.exemple` sous le nom `secrets.cfg` et mettez-y vos
  identifiants développeur ScreenScraper. Ce fichier n'entre jamais dans le dépôt.
- Tests : `Godot --headless --path . res://tests/test_scan.tscn` (aussi `test_lanceur`,
  `test_navigation`, `test_screenscraper`).

## Crédits

- Données et médias : [ScreenScraper.fr](https://www.screenscraper.fr)
- Polices : Fraunces, Inter et Barlow Condensed, sous licence SIL Open Font License
  (voir `polices/`)
- Moteur : Godot Engine (licence MIT)

AegisFE est et restera gratuit.
