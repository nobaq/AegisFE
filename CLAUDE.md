CLAUDE
CLAUDE.md — AegisFE
Instructions pour Claude Code dans ce dépôt. À placer à la racine du projet : H:\Studio\Projets\AegisFE\CLAUDE.md.
Le projet
AegisFE (« Votre Musée du Jeu ») est un frontend d'émulation, dans l'esprit d'ES-DE mais plus abouti. Il détecte les ROMs et les émulateurs, récupère les métadonnées en français sur ScreenScraper, range les jeux par console et lance les jeux à la manette, au clavier, à la souris ou au tactile.
Moteur : Godot 4 (dernière version 4.x stable), GDScript uniquement (pas de C#).
Rendu : moteur de rendu « Compatibilité » (obligatoire pour Android).
Cibles : Windows (prioritaire) et Android (Galaxy Tab S11 Ultra, Galaxy S26 Ultra). Le Raspberry Pi 5 est mis de côté (décision du 8 décembre 2026).
Utilisateurs : le propriétaire du projet d'abord, puis d'autres personnes. Aucun chemin personnel ne doit être codé en dur.
Licence d'usage ScreenScraper : l'appli doit rester gratuite. Afficher « Données et médias : ScreenScraper.fr » dans l'écran À propos.
Règles absolues
Tout en français : textes de l'interface, messages d'erreur, infobulles, journal visible, données d'exemple. Les identifiants de code (variables, fonctions) peuvent rester en anglais ou en français, mais un fichier doit être cohérent.
Ne jamais écrire sur C: : tout l'atelier est sur H:. N'installe rien globalement, n'utilise pas %APPDATA% pour les données d'AegisFE.
Ne jamais modifier, déplacer, renommer ou supprimer les ROMs de l'utilisateur (H:\Emulateurs\Roms). AegisFE ne fait que les lire.
Aucun secret dans le dépôt : identifiants ScreenScraper (devid, devpassword, mots de passe) dans secrets.cfg, listé dans .gitignore. Le mot de passe utilisateur se saisit dans les Paramètres de l'appli.
Aucune commande d'émulateur dans le code : elles vivent dans data/emulateurs_<systeme>.json.
Demande avant toute action destructive (suppression de fichiers, git reset --hard, git push --force).
Environnement de l'utilisateur
Élément
Chemin
Projet AegisFE
H:\Studio\Projets\AegisFE
Projet de jeu (séparé, autre dépôt)
H:\Studio\Projets\MonJeu
Godot (mode autonome, fichier _sc_)
H:\Studio\Outils\Godot
Git portable
H:\Studio\Outils\Git
ROMs existantes
H:\Emulateurs\Roms\<console>\
BIOS
H:\Retro\bios
Émulateurs
H:\Retro\emulateurs (à confirmer : peut-être H:\Emulateurs)
Données d'AegisFE (base, médias, réglages)
H:\Retro\aegisfe
Exports
H:\Studio\Exports\AegisFE\{windows,android}
JDK 17 / SDK Android (étape V6)
H:\Studio\Outils\JDK17, H:\Studio\Outils\AndroidSDK
Le disque H: peut être en exFAT : pas de liens symboliques ni de jonctions.
Commandes utiles
Adapte le nom exact de l'exécutable à la version installée.
:: Vérifier que le projet s'ouvre et que les scripts compilent (sans fenêtre)
H:\Studio\Outils\Godot\Godot_v4.x-stable_win64_console.exe --headless --path H:\Studio\Projets\AegisFE --import --quit

:: Lancer le projet
H:\Studio\Outils\Godot\Godot_v4.x-stable_win64.exe --path H:\Studio\Projets\AegisFE

:: Exporter la version Windows (préréglage nommé "Windows Desktop")
H:\Studio\Outils\Godot\Godot_v4.x-stable_win64_console.exe --headless --path H:\Studio\Projets\AegisFE --export-release "Windows Desktop" H:\Studio\Exports\AegisFE\windows\AegisFE.exe
​
Après chaque modification de script, relance la vérification sans fenêtre et corrige toute erreur d'analyse avant de rendre la main.
Architecture
Six services en autoload, une couche d'interface qui ne fait qu'afficher ce qu'ils fournissent. L'interface ne lit jamais un fichier directement.
Autoload
Rôle
Données
Config
Réglages : dossier de données, dossiers de ROMs, thème, format, comptes
<données>/config.json
Plateformes
Catalogue des consoles (nom français, constructeur, année, extensions, id ScreenScraper, famille)
res://data/plateformes.json
Bibliotheque
Scan, fiches de jeux, multi-disques (.m3u), favoris, temps de jeu, statut
<données>/jeux/<console>.json
Scraper
Client ScreenScraper, file d'attente reprenable, quotas, cache des médias
<données>/medias/<console>/<type>/
Lanceur
Construit et exécute la commande, met l'appli en veille, mesure la session
res://data/emulateurs_<systeme>.json
Journal
Trace des actions et erreurs
<données>/journal.log
Dossier de données : choisi par l'assistant de premier lancement et mémorisé. Si un fichier portable.txt est à côté de l'exécutable, utiliser un dossier data voisin.
Arborescence
autoload/     config.gd, plateformes.gd, bibliotheque.gd, scraper.gd, lanceur.gd, journal.gd
scenes/       accueil, consoles, liste_jeux, fiche_jeu, lancement, parametres, assistant (.tscn + .gd)
composants/   carte_jeu, carte_console, barre_laterale, barre_recherche, aide_manette (.tscn + .gd)
themes/       musee.tres, oled.tres, canape.tres
data/         plateformes.json, emulateurs_windows.json, emulateurs_linux.json, emulateurs_android.json
polices/      Fraunces, Inter, Barlow Condensed (OFL)
addons/       lecteur vidéo MP4 (GDE GoZen, étape V4), module Android de lancement (étape V6)
tests/        ROMs factices (fichiers vides bien nommés) pour tester le scan
​
Fiche de jeu (<données>/jeux/<console>.json)
{
  "id": "snes/Super Metroid (Europe).zip",
  "fichier": "Super Metroid (Europe).zip",
  "titre": "Super Metroid",
  "annee": 1994,
  "studio": "Nintendo",
  "genre": "Action-exploration",
  "joueurs": "1",
  "resume": "…",
  "medias": { "jaquette": "medias/snes/jaquettes/Super Metroid (Europe).png" },
  "disques": [],
  "favori": false,
  "statut": "jamais",
  "temps_jeu_s": 0,
  "derniere_session": null,
  "coeur": null,
  "screenscraper_id": null,
  "crc32": null
}
​
statut vaut jamais, en-cours ou termine. Les chemins de médias sont relatifs au dossier de données.
Profil d'émulateur (data/emulateurs_windows.json)
{
  "snes": {
    "defaut": "bsnes",
    "profils": {
      "bsnes": { "exe": "{emus}/RetroArch/retroarch.exe", "args": ["-L", "{emus}/RetroArch/cores/bsnes_libretro.dll", "{rom}", "-f"] }
    }
  }
}
​
Variables remplacées au lancement : {emus}, {rom}, {bios}. L'utilisateur peut avoir des émulateurs autonomes plutôt que RetroArch : chaque console accepte plusieurs profils.
Conventions GDScript
Typage statique partout (var titre: String, func scanner(dossier: String) -> Array[Dictionary]:).
Fichiers et scènes en snake_case, classes en PascalCase, signaux au passé (jeu_lance, scan_termine).
Pas de travail lourd sur le fil principal : scan, empreintes (CRC32/MD5/SHA1) et téléchargements dans des Thread ou WorkerThreadPool, avec signaux de progression.
Réseau via HTTPRequest, une file unique dans Scraper, qui respecte maxthreads et la limite quotidienne renvoyées par l'API.
Processus externes : OS.create_process() puis OS.is_process_running() toutes les secondes. Si l'émulateur se ferme en moins de 3 s, afficher une erreur claire et journaliser la commande.
Pendant une partie : OS.low_processor_usage_mode = true et plus aucun rendu inutile.
Toute chaîne visible passe par tr() (fichier de traduction fr), même si seul le français existe.
Commentaires en français, courts, sur le « pourquoi ».
Interface (référence : maquette validée)
Navigation : tout doit être utilisable à la manette seule. Anneau de focus très visible, focus jamais perdu, ui_accept = valider (A / Entrée), ui_cancel = retour (B / Échap), Ctrl+K = recherche.
Formats : bureau/TV (barre latérale complète), console portable (barre réduite à des icônes), tactile (menu en tiroir, cibles ≥ 52 px).
Polices : Fraunces (titres de pages), Inter (texte), Barlow Condensed (titres de jeu et sections de la fiche, direction « cinéma » du 8 décembre 2026).
Thèmes (jetons : Bleu Nuit / OLED Noir Pur / Mode Canapé) :
Fond : #0D1520 / #000000 / #0D1520
Surface (panneaux) : #172432 / #000000 / #172432
Surface 2 : #203246 / #121212 / #203246
Bordure : #2B3E54 / #262626 / #2B3E54
Texte (ivoire) : #FFF3E5 / #F4F4F4 / #FFF3E5
Texte secondaire : #A7B3C1 / #A0A0A0 / #A7B3C1
Accent (cuivre) : #FFAF61 / #FFAF61 / #FFAF61
Texte sur accent : #1C1206 / #140C02 / #1C1206
Anneau de focus : #FFC98F / #FFC98F / #FFC98F
Le cuivre est réservé au bouton Jouer, à la sélection active, au bouton de lecture et à quelques détails.
Le Mode Canapé agrandit aussi toute la typographie d'environ 20 % et élargit les marges.
Couleurs par famille : Nintendo #E8625A, PlayStation #6B97F2, SEGA #3DBDAE, Arcade #BC8CEB.
Chaque console peut aussi avoir sa propre couleur et un sigle (SNES, PS, MD…) dans data/plateformes.json ; la couleur de famille sert de repli.
Disposition (maquette V3) : barre latérale en sections Espace / Ma collection / Plateformes avec compteurs, barre haute (devise, champ Rechercher, bouton Thème), cartes de statistiques, cartes de consoles à bandeau en dégradé.
Scraping ScreenScraper
Identification : empreintes + nom + taille + id de console via jeuInfos. Repli sur jeuRecherche avec choix manuel. Sinon, titre tiré du nom de fichier nettoyé.
Langue : résumé et genre en fr, sinon en. Régions des titres et médias : fr, eu, wor, us, jp, dans cet ordre.
Médias : box-2D (jaquette), ss (capture), wheel (logo), fanart, video-normalized (option désactivée par défaut).
Ne jamais retélécharger un média déjà en cache.
Feuille de route
On avance étape par étape. Ne pas commencer une étape avant que le test de la précédente soit réussi.
Étape
Contenu
Test de validation
V0
Atelier, projet vide, dépôt Git
Fenêtre plein écran, premier commit poussé
V1
Thèmes, barre latérale, accueil, grilles (données d'exemple), navigation manette, 3 formats
Toute l'interface se parcourt à la manette, focus jamais perdu
V2
Assistant, scan réel, multi-disques, recherche, filtres, grille/liste
Les jeux de H:\Emulateurs\Roms apparaissent par console, recherche instantanée sur 1 000+ jeux
V3
Lancement sur Windows, temps de jeu, récents, choix du cœur, erreurs claires
Un jeu par console se lance et rend la main, durée comptée
V4
Scraping FR, cache, choix manuel, vidéos en option
Une console complète, 9 jeux sur 10 reconnus, résumés en français
V5
Finitions Windows : performances, polissage de l'interface, export Windows autonome, sauts de scraping (passer le jeu en cours dans la file, exclure un jeu du scraping depuis sa fiche, choix mémorisé et réversible), vitesse de téléchargement du scraping (téléchargements en parallèle dans la limite maxthreads du compte, médias d'un jeu pendant l'identification du suivant, empreintes calculées d'avance)
La version exportée est fluide sur 1 000+ jeux et chaque console installée lance un jeu
V6
Module Android de lancement (intents), accès aux fichiers, tactile, APK signé
Un jeu Mega Drive se lance depuis la tablette et le S26 Ultra (SNES remplacée le 8 décembre 2026 : pas de ROMs SNES dans la collection)
V7
Profils familiaux (un par enfant) : favoris, temps de jeu, statut et récents propres à chaque profil ; collection, médias et réglages communs ; choix du profil au démarrage, à la manette
Deux profils ont chacun leurs favoris et leur temps de jeu, sans se mélanger
Étape en cours : aucune, feuille de route terminée (V0, V1, V2 et V3 validées le 7 décembre 2026 ; V3 testée sur PS2, PS3, Switch et Switch 2, seuls émulateurs installés à cette date. V4 validée le 8 décembre 2026 sur PlayStation 2 : 74 jeux sur 75 reconnus, 75 résumés en français. V5 validée le 8 décembre 2026 sur l'exécutable exporté. V6 validée le 9 décembre 2026 avec l'APK signé : Mega Drive sur la tablette et le S26 Ultra, et sur le S26 Switch (Eden) et PS2 (AetherSX2) lancés par lien du stockage Android. V7 validée le 9 décembre 2026 : quatre profils, favoris et temps de jeu séparés ; succès RetroAchievements réservés aux profils autorisés, PCSX2 passé en portable sur H:).
Git
Commits petits et fréquents, messages en français à l'impératif (« Ajoute le scan des dossiers de ROMs »).
.gitignore : .godot/, secrets.cfg, export_credentials.cfg. Les fichiers .import de Godot 4 se versionnent.
La clé de signature Android (H:\Studio\Cles) ne va jamais dans le dépôt
