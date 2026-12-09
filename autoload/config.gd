extends Node
## Réglages : dossier de données, dossiers de ROMs, thème, format, affichage.
# Les réglages vivent dans <données>/config.json. L'emplacement du dossier de
# données est noté dans emplacement_donnees.txt, à côté de l'exécutable (ou du
# projet dans l'éditeur). Avec un fichier portable.txt à côté de l'exécutable,
# les données vont dans le dossier « data » voisin. Jamais dans %APPDATA%.

signal theme_change(nom: String)
## Porte le format effectif (jamais « auto »).
signal format_change(format: String)
## Couleur ou image d'une console modifiée par l'utilisateur.
signal consoles_changees
## Réglage de la musique d'ambiance modifié.
signal ambiance_changee

const THEMES: Array = ["musee", "oled", "canape"]
const FORMATS: Array = ["auto", "bureau", "portable", "tactile"]
const AFFICHAGES: Array = ["grille", "liste"]
const FICHIER_POINTEUR: String = "emplacement_donnees.txt"
const FICHIER_PORTABLE: String = "portable.txt"
# Sous cette largeur de fenêtre (pixels réels), le format auto réduit la barre latérale.
const LARGEUR_PORTABLE: int = 1400

var theme_nom: String = "musee"
var format: String = "auto"
var affichage: String = "grille"
## Économiseur d'écran : minutes sans rien toucher avant qu'il démarre (0 : jamais).
var veille_minutes: int = 5
## Manette du joueur 1 (numéro Godot/SDL, -1 : la première branchée) et style des boutons affichés.
var manette_joueur1: int = -1
var style_boutons: String = "auto"
## Aperçu vidéo muet quand le focus reste sur une carte de jeu.
var apercu_video: bool = true
## Son de l'aperçu vidéo (sinon lecture muette).
var son_apercu: bool = true
## Musique d'ambiance des thèmes de console.
var musique_ambiance: bool = true
## Copie des sauvegardes de jeux après chaque partie (voir CopiesSauvegardes).
var copie_sauvegardes: bool = true
## Petits sons de l'interface (déplacement, validation, retour, erreur).
var sons_interface: bool = true
## Recherche des jeux ajoutés ou retirés à chaque démarrage, en arrière-plan.
var scan_demarrage: bool = true
## Dernière version d'AegisFE ouverte : sert à montrer « Quoi de neuf » une fois après une mise à jour.
var version_vue: String = ""
## Filtre d'écran RetroArch par console : "crt", "lisse", "net" (absent = d'origine).
var filtres_ecran: Dictionary = {}
const DELAIS_VEILLE: Array[int] = [0, 3, 5, 10, 20]
var dossiers_roms: PackedStringArray = []
var dossier_donnees: String = ""
## Dossiers où sont rangés les émulateurs ({emus} dans data/emulateurs_<systeme>.json) :
## plusieurs sont permis, chacun range ses émulateurs à sa façon.
var dossiers_emulateurs: PackedStringArray = []
## Dossier des BIOS ({bios}).
var dossier_bios: String = ""
## Dossier de jaquettes locales (Artbox : <console>/covers/<nom du jeu>.<ext>).
var dossier_artbox: String = ""
## Exécutables trouvés ou choisis : "console/profil" -> chemin complet.
var executables: Dictionary = {}
## Émulateur choisi pour chaque console : id -> profil (sinon le défaut du profil JSON).
var emulateurs_consoles: Dictionary = {}
## Apparence propre à chaque console : id -> {"couleur": "#rrggbb", "image": chemin relatif aux données}.
var consoles_perso: Dictionary = {}
var portable: bool = false
## Compte membre ScreenScraper (saisi dans les Paramètres, jamais dans le dépôt).
var ss_identifiant: String = ""
var ss_mot_de_passe: String = ""
## Compte RetroAchievements (nom et clé d'API web), pour afficher les succès sur les fiches.
var ra_utilisateur: String = ""
var ra_cle: String = ""
## Dossier partagé entre appareils (OneDrive, Google Drive, Syncthing…) pour synchroniser profils et progression.
var dossier_synchro: String = ""
## Identifiant de cet appareil dans le dossier partagé (créé une fois).
var appareil_id: String = ""
## Ce que ScreenScraper doit fournir : élément -> actif. Vidéos (lourdes) désactivées par défaut.
const SS_ELEMENTS_DEFAUT: Dictionary = {
	"titre": true, "resume": true, "infos": true,
	"jaquette": true, "capture": true, "titre_ecran": true, "logo": true, "fanart": true, "manuel": true, "video": false,
}
var ss_elements: Dictionary = SS_ELEMENTS_DEFAUT.duplicate()
## Consoles à chercher sur ScreenScraper ; vide = toute la collection.
var ss_consoles: PackedStringArray = []
## Programme ffmpeg qui convertit les vidéos en .ogv, le seul format que Godot lit seul.
var ffmpeg: String = ""
## Bibliothèque d'exemple, rien n'est enregistré (tests, captures).
var mode_demo: bool = false

var _palettes: Dictionary = {}
var _format_effectif_precedent: String = ""


func _ready() -> void:
	TranslationServer.set_locale("fr")
	_installer_actions()
	_localiser_donnees()
	_charger()
	_format_effectif_precedent = format_effectif()
	get_tree().root.size_changed.connect(_sur_redimensionnement)


## Bibliothèque d'exemple pour les tests et captures : rien n'est écrit,
## ni réglages, ni fiches, ni journal, même si un dossier de données existe.
func activer_demo() -> void:
	mode_demo = true
	Journal.definir_fichier("")


func est_configure() -> bool:
	return mode_demo or (not dossier_donnees.is_empty() and not dossiers_roms.is_empty())


func chemin_donnees(relatif: String = "") -> String:
	return dossier_donnees.path_join(relatif) if not relatif.is_empty() else dossier_donnees


## Dossier de l'appli : là où se trouvent portable.txt et le fichier d'emplacement.
func dossier_base() -> String:
	if OS.has_feature("editor"):
		return Fichiers.normaliser_chemin(ProjectSettings.globalize_path("res://"))
	if OS.get_name() == "Android":
		return OS.get_user_data_dir()
	return OS.get_executable_path().get_base_dir()


func palette() -> Palette:
	if not _palettes.has(theme_nom):
		_palettes[theme_nom] = load("res://themes/%s.tres" % theme_nom)
	return _palettes[theme_nom]


# --- Modification ---

func definir_theme(nom: String) -> void:
	if nom == theme_nom or not THEMES.has(nom):
		return
	theme_nom = nom
	Journal.info("Thème choisi : %s" % nom)
	enregistrer()
	theme_change.emit(nom)


func definir_format(nouveau: String) -> void:
	if nouveau == format or not FORMATS.has(nouveau):
		return
	format = nouveau
	Journal.info("Format choisi : %s" % nouveau)
	enregistrer()
	_annoncer_format()


func definir_affichage(mode: String) -> void:
	if mode == affichage or not AFFICHAGES.has(mode):
		return
	affichage = mode
	enregistrer()


## Renvoie un message d'erreur, ou "" si le dossier est accepté.
func ajouter_dossier_roms(chemin: String) -> String:
	var propre: String = Fichiers.normaliser_chemin(chemin)
	if propre.is_empty() or not DirAccess.dir_exists_absolute(propre):
		return tr("Dossier introuvable : %s") % chemin
	for existant: String in dossiers_roms:
		if Fichiers.est_dans(propre, existant) or Fichiers.est_dans(existant, propre):
			return tr("Ce dossier est déjà couvert par %s.") % existant
	if not dossier_donnees.is_empty() and Fichiers.est_dans(dossier_donnees, propre):
		return tr("Ce dossier contient le dossier de données d'AegisFE.")
	dossiers_roms.append(propre)
	Journal.info("Dossier de ROMs ajouté : %s" % propre)
	enregistrer()
	return ""


func retirer_dossier_roms(chemin: String) -> void:
	var index: int = dossiers_roms.find(chemin)
	if index >= 0:
		dossiers_roms.remove_at(index)
		Journal.info("Dossier de ROMs retiré : %s" % chemin)
		enregistrer()


## Dossier des BIOS. Renvoie une erreur ou "".
func definir_dossier_bios(chemin: String) -> String:
	var propre: String = Fichiers.normaliser_chemin(chemin)
	if not propre.is_empty() and not DirAccess.dir_exists_absolute(propre):
		return tr("Dossier introuvable : %s") % chemin
	dossier_bios = propre
	Journal.info("Dossier des BIOS : %s" % propre)
	enregistrer()
	return ""


## Dossier Artbox des jaquettes locales. Renvoie une erreur ou "".
func definir_dossier_artbox(chemin: String) -> String:
	var propre: String = Fichiers.normaliser_chemin(chemin)
	if not propre.is_empty() and not DirAccess.dir_exists_absolute(propre):
		return tr("Dossier introuvable : %s") % chemin
	dossier_artbox = propre
	Journal.info("Dossier des jaquettes : %s" % propre)
	enregistrer()
	return ""


## Ajoute un dossier d'émulateurs. Renvoie une erreur ou "".
func ajouter_dossier_emulateurs(chemin: String) -> String:
	var propre: String = Fichiers.normaliser_chemin(chemin)
	if propre.is_empty() or not DirAccess.dir_exists_absolute(propre):
		return tr("Dossier introuvable : %s") % chemin
	for existant: String in dossiers_emulateurs:
		if Fichiers.est_dans(propre, existant):
			return tr("Ce dossier est déjà couvert par %s.") % existant
	# Un dossier déjà listé mais contenu dans le nouveau devient inutile.
	for existant: String in dossiers_emulateurs.duplicate():
		if Fichiers.est_dans(existant, propre):
			dossiers_emulateurs.remove_at(dossiers_emulateurs.find(existant))
	dossiers_emulateurs.append(propre)
	Journal.info("Dossier d'émulateurs ajouté : %s" % propre)
	enregistrer()
	return ""


## Émulateur choisi pour une console dans les Paramètres, ou "".
func emulateur_console(console: String) -> String:
	return String(emulateurs_consoles.get(console, ""))


func definir_emulateur_console(console: String, profil: String) -> void:
	if profil.is_empty():
		emulateurs_consoles.erase(console)
	else:
		emulateurs_consoles[console] = profil
	Journal.info("Émulateur de %s : %s" % [console, profil if not profil.is_empty() else "par défaut"])
	enregistrer()


## Exécutable mémorisé pour un profil d'émulateur, ou "".
func executable(console: String, profil: String) -> String:
	return String(executables.get("%s/%s" % [console, profil], ""))


func definir_executable(console: String, profil: String, chemin: String) -> void:
	var cle: String = "%s/%s" % [console, profil]
	if chemin.is_empty():
		executables.erase(cle)
	else:
		executables[cle] = Fichiers.normaliser_chemin(chemin)
	Journal.info("Exécutable de %s : %s" % [cle, chemin if not chemin.is_empty() else "automatique"])
	enregistrer()


func perso_console(id: String) -> Dictionary:
	return consoles_perso.get(id, {})


## Couleur propre à une console ("" = celle du catalogue).
func definir_couleur_console(id: String, couleur: String) -> void:
	var perso: Dictionary = consoles_perso.get(id, {})
	if couleur.is_empty():
		perso.erase("couleur")
	else:
		perso["couleur"] = couleur
	_ranger_perso(id, perso)


## Copie l'image choisie dans <données>/medias/consoles/ (jamais de lien vers
## l'original, qui peut être déplacé). Renvoie une erreur ou "".
func definir_image_console(id: String, source: String) -> String:
	if dossier_donnees.is_empty() or mode_demo:
		return tr("Choisissez d'abord un dossier de données.")
	var extension: String = source.get_extension().to_lower()
	if not extension in ["png", "jpg", "jpeg", "webp"]:
		return tr("Format d'image non pris en charge : utilisez PNG, JPG ou WebP.")
	var relatif: String = "medias/consoles/%s.%s" % [id, extension]
	var cible: String = chemin_donnees(relatif)
	DirAccess.make_dir_recursive_absolute(cible.get_base_dir())
	if DirAccess.copy_absolute(source, cible) != OK:
		return tr("Impossible de copier l'image dans %s.") % cible.get_base_dir()
	var perso: Dictionary = consoles_perso.get(id, {})
	perso["image"] = relatif
	# Nouvelle image : le cadrage de la précédente ne lui correspond plus.
	for cle: String in CLES_CADRAGE:
		perso.erase(cle)
	_ranger_perso(id, perso)
	return ""


func retirer_image_console(id: String) -> void:
	var perso: Dictionary = consoles_perso.get(id, {})
	perso.erase("image")
	for cle: String in CLES_CADRAGE:
		perso.erase(cle)
	_ranger_perso(id, perso)



## Réglages d'affichage de l'image d'une console.
const CLES_CADRAGE: Array[String] = ["ajustement", "zoom", "cadrage_x", "cadrage_y"]


## Cadrage de l'image : ajustement « remplir » (recadrée) ou « entiere »,
## zoom (1 à 3) et point visé (0 à 1 sur chaque axe, 0,5 = centre).
func cadrage_console(id: String) -> Dictionary:
	var perso: Dictionary = consoles_perso.get(id, {})
	return {
		"ajustement": String(perso.get("ajustement", "remplir")),
		"zoom": clampf(float(perso.get("zoom", 1.0)), 1.0, 3.0),
		"cadrage_x": clampf(float(perso.get("cadrage_x", 0.5)), 0.0, 1.0),
		"cadrage_y": clampf(float(perso.get("cadrage_y", 0.5)), 0.0, 1.0),
	}


## Modifie un réglage de cadrage ; une valeur nulle revient au réglage par défaut.
func definir_cadrage_console(id: String, cle: String, valeur: Variant) -> void:
	if not cle in CLES_CADRAGE:
		return
	var perso: Dictionary = consoles_perso.get(id, {})
	if valeur == null:
		perso.erase(cle)
	else:
		perso[cle] = valeur
	_ranger_perso(id, perso)


func _ranger_perso(id: String, perso: Dictionary) -> void:
	if perso.is_empty():
		consoles_perso.erase(id)
	else:
		consoles_perso[id] = perso
	enregistrer()
	consoles_changees.emit()


## Renvoie un message d'erreur, ou "" si le dossier est accepté.
func definir_dossier_donnees(chemin: String) -> String:
	if portable:
		return ""
	var propre: String = Fichiers.normaliser_chemin(chemin)
	if propre.is_empty() or propre.is_relative_path():
		return tr("Indiquez un chemin complet, par exemple D:/AegisFE.")
	for roms: String in dossiers_roms:
		# AegisFE n'écrit jamais dans les dossiers de ROMs.
		if Fichiers.est_dans(propre, roms):
			return tr("Le dossier de données ne doit pas être dans un dossier de ROMs.")
	if DirAccess.make_dir_recursive_absolute(propre) != OK:
		return tr("Impossible de créer le dossier %s.") % propre
	var pointeur := FileAccess.open(dossier_base().path_join(FICHIER_POINTEUR), FileAccess.WRITE)
	if pointeur == null:
		return tr("Impossible de mémoriser l'emplacement dans %s.") % dossier_base()
	pointeur.store_line(propre)
	pointeur.close()
	dossier_donnees = propre
	Journal.definir_fichier(chemin_donnees("journal.log"))
	Journal.info("Dossier de données : %s" % propre)
	enregistrer()
	return ""


## Compte membre ScreenScraper.
func definir_compte_screenscraper(identifiant: String, mot_de_passe: String) -> void:
	ss_identifiant = identifiant.strip_edges()
	ss_mot_de_passe = mot_de_passe
	enregistrer()


func ss_element(cle: String) -> bool:
	return bool(ss_elements.get(cle, SS_ELEMENTS_DEFAUT.get(cle, false)))


func definir_ss_element(cle: String, actif: bool) -> void:
	ss_elements[cle] = actif
	enregistrer()


## Ajoute ou retire une console du choix ; « » revient à toute la collection.
func basculer_ss_console(console: String) -> void:
	if console.is_empty():
		ss_consoles.clear()
	elif ss_consoles.has(console):
		ss_consoles.remove_at(ss_consoles.find(console))
	else:
		ss_consoles.append(console)
	enregistrer()


## Programme ffmpeg. Renvoie une erreur ou "".
func definir_ffmpeg(chemin: String) -> String:
	var propre: String = Fichiers.normaliser_chemin(chemin)
	if not propre.is_empty() and not FileAccess.file_exists(propre):
		return tr("Fichier introuvable : %s") % chemin
	ffmpeg = propre
	enregistrer()
	return ""


## ffmpeg choisi, sinon celui rangé à côté de l'appli (ffmpeg/bin/ffmpeg), sinon "".
func chemin_ffmpeg() -> String:
	if not ffmpeg.is_empty() and FileAccess.file_exists(ffmpeg):
		return ffmpeg
	var nom: String = "ffmpeg.exe" if OS.get_name() == "Windows" else "ffmpeg"
	for candidat: String in [dossier_base().path_join("ffmpeg/bin/" + nom), dossier_base().path_join("ffmpeg/" + nom)]:
		if FileAccess.file_exists(candidat):
			return candidat
	return ""


## Identifiants développeur ScreenScraper, lus dans secrets.cfg (à côté de
## l'appli, dans le dossier de données, sinon celui intégré à l'export) :
## {"devid", "devpassword"}, vides s'ils manquent.
func secrets_screenscraper() -> Dictionary:
	# Un fichier posé par l'utilisateur passe avant celui intégré à l'appli exportée.
	for dossier: String in [dossier_base(), dossier_donnees, "res://"]:
		if dossier.is_empty():
			continue
		var fichier := ConfigFile.new()
		if fichier.load(dossier.path_join("secrets.cfg")) != OK:
			continue
		var devid: String = String(fichier.get_value("screenscraper", "devid", "")).strip_edges()
		var devpassword: String = String(fichier.get_value("screenscraper", "devpassword", "")).strip_edges()
		if not devid.is_empty() and not devpassword.is_empty():
			return {"devid": devid, "devpassword": devpassword}
	return {"devid": "", "devpassword": ""}


func enregistrer() -> void:
	if mode_demo or dossier_donnees.is_empty():
		return
	var donnees: Dictionary = {
		"version": 1,
		"theme": theme_nom,
		"format": format,
		"affichage": affichage,
		"veille_minutes": veille_minutes,
		"manette_joueur1": manette_joueur1,
		"style_boutons": style_boutons,
		"apercu_video": apercu_video,
		"son_apercu": son_apercu,
		"musique_ambiance": musique_ambiance,
		"copie_sauvegardes": copie_sauvegardes,
		"sons_interface": sons_interface,
		"scan_demarrage": scan_demarrage,
		"version_vue": version_vue,
		"filtres_ecran": filtres_ecran,
		"dossiers_roms": Array(dossiers_roms),
		"dossiers_emulateurs": Array(dossiers_emulateurs),
		"dossier_bios": dossier_bios,
		"dossier_artbox": dossier_artbox,
		"executables": executables,
		"emulateurs_consoles": emulateurs_consoles,
		"consoles_perso": consoles_perso,
		"screenscraper": {"identifiant": ss_identifiant, "mot_de_passe": ss_mot_de_passe, "elements": ss_elements, "consoles": ss_consoles},
		"retroachievements": {"utilisateur": ra_utilisateur, "cle": ra_cle},
		"dossier_synchro": dossier_synchro,
		"appareil_id": appareil_id,
		"ffmpeg": ffmpeg,
	}
	if not Fichiers.ecrire_json(chemin_donnees("config.json"), donnees):
		Journal.erreur("Impossible d'enregistrer les réglages dans %s" % chemin_donnees())


func format_effectif() -> String:
	if format != "auto":
		return format
	if OS.has_feature("mobile") and DisplayServer.is_touchscreen_available():
		return "tactile"
	if DisplayServer.window_get_size().x < LARGEUR_PORTABLE:
		return "portable"
	return "bureau"


# --- Chargement ---

func _localiser_donnees() -> void:
	var base: String = dossier_base()
	if FileAccess.file_exists(base.path_join(FICHIER_PORTABLE)):
		portable = true
		dossier_donnees = base.path_join("data")
		DirAccess.make_dir_recursive_absolute(dossier_donnees)
		return
	var pointeur: String = base.path_join(FICHIER_POINTEUR)
	if FileAccess.file_exists(pointeur):
		dossier_donnees = Fichiers.normaliser_chemin(FileAccess.get_file_as_string(pointeur))


func _charger() -> void:
	if dossier_donnees.is_empty():
		return
	if not DirAccess.dir_exists_absolute(dossier_donnees):
		# Disque débranché ou dossier déplacé : on repasse par l'assistant.
		Journal.erreur("Dossier de données introuvable : %s" % dossier_donnees)
		dossier_donnees = ""
		return
	Journal.definir_fichier(chemin_donnees("journal.log"))
	var donnees: Variant = Fichiers.lire_json(chemin_donnees("config.json"))
	if donnees == null:
		return
	if not donnees is Dictionary:
		Journal.erreur("Réglages illisibles : %s" % chemin_donnees("config.json"))
		return
	var d: Dictionary = donnees
	if THEMES.has(d.get("theme")):
		theme_nom = d["theme"]
	if FORMATS.has(d.get("format")):
		format = d["format"]
	manette_joueur1 = int(d.get("manette_joueur1", -1))
	apercu_video = bool(d.get("apercu_video", true))
	son_apercu = bool(d.get("son_apercu", true))
	musique_ambiance = bool(d.get("musique_ambiance", true))
	copie_sauvegardes = bool(d.get("copie_sauvegardes", true))
	sons_interface = bool(d.get("sons_interface", true))
	scan_demarrage = bool(d.get("scan_demarrage", true))
	# Absent d'un config.json existant : installation d'avant la 0.2.2, donc une mise à jour.
	version_vue = String(d.get("version_vue", "0.0.0"))
	filtres_ecran = d.get("filtres_ecran", {}) if d.get("filtres_ecran") is Dictionary else {}
	if String(d.get("style_boutons", "")) in ["auto", "xbox", "playstation", "nintendo"]:
		style_boutons = String(d["style_boutons"])
	if int(d.get("veille_minutes", -1)) in DELAIS_VEILLE:
		veille_minutes = int(d["veille_minutes"])
	if AFFICHAGES.has(d.get("affichage")):
		affichage = d["affichage"]
	dossiers_roms = PackedStringArray(d.get("dossiers_roms", []))
	dossiers_emulateurs = PackedStringArray(d.get("dossiers_emulateurs", []))
	# Anciens réglages : un seul dossier d'émulateurs.
	var ancien: String = String(d.get("dossier_emulateurs", ""))
	if not ancien.is_empty() and not ancien in dossiers_emulateurs:
		dossiers_emulateurs.append(ancien)
	dossier_bios = String(d.get("dossier_bios", ""))
	dossier_artbox = String(d.get("dossier_artbox", ""))
	if d.get("executables") is Dictionary:
		executables = d["executables"]
	if d.get("emulateurs_consoles") is Dictionary:
		emulateurs_consoles = d["emulateurs_consoles"]
	if d.get("consoles_perso") is Dictionary:
		consoles_perso = d["consoles_perso"]
	dossier_synchro = String(d.get("dossier_synchro", ""))
	appareil_id = String(d.get("appareil_id", ""))
	if d.get("retroachievements") is Dictionary:
		ra_utilisateur = String(d["retroachievements"].get("utilisateur", ""))
		ra_cle = String(d["retroachievements"].get("cle", ""))
	if d.get("screenscraper") is Dictionary:
		ss_identifiant = String(d["screenscraper"].get("identifiant", ""))
		ss_mot_de_passe = String(d["screenscraper"].get("mot_de_passe", ""))
		if d["screenscraper"].get("elements") is Dictionary:
			ss_elements.merge(d["screenscraper"]["elements"], true)
		elif d["screenscraper"].has("videos"):
			# Anciens réglages : seule l'option vidéo existait.
			ss_elements["video"] = bool(d["screenscraper"]["videos"])
		if d["screenscraper"].get("consoles") is Array:
			ss_consoles = PackedStringArray(d["screenscraper"]["consoles"])
	ffmpeg = String(d.get("ffmpeg", ""))
	Journal.info("Réglages chargés depuis %s" % dossier_donnees)


func _sur_redimensionnement() -> void:
	if format == "auto":
		_annoncer_format()


func _annoncer_format() -> void:
	var effectif: String = format_effectif()
	if effectif == _format_effectif_precedent:
		return
	_format_effectif_precedent = effectif
	format_change.emit(effectif)


# Garantit A = valider, B = retour, croix et stick gauche pour se déplacer,
# quelle que soit la configuration par défaut de la version de Godot.
func _installer_actions() -> void:
	_ajouter_bouton("ui_accept", JOY_BUTTON_A)
	_ajouter_bouton("ui_cancel", JOY_BUTTON_B)
	_ajouter_bouton("ui_up", JOY_BUTTON_DPAD_UP)
	_ajouter_bouton("ui_down", JOY_BUTTON_DPAD_DOWN)
	_ajouter_bouton("ui_left", JOY_BUTTON_DPAD_LEFT)
	_ajouter_bouton("ui_right", JOY_BUTTON_DPAD_RIGHT)
	_ajouter_axe("ui_up", JOY_AXIS_LEFT_Y, -1.0)
	_ajouter_axe("ui_down", JOY_AXIS_LEFT_Y, 1.0)
	_ajouter_axe("ui_left", JOY_AXIS_LEFT_X, -1.0)
	_ajouter_axe("ui_right", JOY_AXIS_LEFT_X, 1.0)

	# F11 : bascule plein écran / fenêtre, pratique pour tester les formats.
	_ajouter_action("plein_ecran")
	var f11 := InputEventKey.new()
	f11.physical_keycode = KEY_F11
	InputMap.action_add_event("plein_ecran", f11)

	# Ctrl+K ou Y : recherche.
	_ajouter_action("recherche")
	var ctrl_k := InputEventKey.new()
	ctrl_k.physical_keycode = KEY_K
	ctrl_k.ctrl_pressed = true
	InputMap.action_add_event("recherche", ctrl_k)
	_ajouter_bouton("recherche", JOY_BUTTON_Y)

	# Gâchettes hautes (LB / RB) ou Page préc. / Page suiv. : lettre précédente / suivante dans les listes.
	for action: String in ["lettre_precedente", "lettre_suivante"]:
		_ajouter_action(action)
		var touche := InputEventKey.new()
		touche.physical_keycode = KEY_PAGEUP if action == "lettre_precedente" else KEY_PAGEDOWN
		InputMap.action_add_event(action, touche)
	_ajouter_bouton("lettre_precedente", JOY_BUTTON_LEFT_SHOULDER)
	_ajouter_bouton("lettre_suivante", JOY_BUTTON_RIGHT_SHOULDER)


func _ajouter_action(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)


func _ajouter_bouton(action: String, bouton: JoyButton) -> void:
	var evenement := InputEventJoypadButton.new()
	evenement.button_index = bouton
	if not InputMap.action_has_event(action, evenement):
		InputMap.action_add_event(action, evenement)


func _ajouter_axe(action: String, axe: JoyAxis, sens: float) -> void:
	var evenement := InputEventJoypadMotion.new()
	evenement.axis = axe
	evenement.axis_value = sens
	if not InputMap.action_has_event(action, evenement):
		InputMap.action_add_event(action, evenement)


func definir_veille(minutes: int) -> void:
	if minutes == veille_minutes or not minutes in DELAIS_VEILLE:
		return
	veille_minutes = minutes
	enregistrer()


## Compte RetroAchievements : la clé d'API web se trouve dans les réglages du site.
func definir_compte_retroachievements(utilisateur: String, cle: String) -> void:
	ra_utilisateur = utilisateur.strip_edges()
	ra_cle = cle.strip_edges()
	enregistrer()


func definir_dossier_synchro(chemin: String) -> void:
	dossier_synchro = chemin.strip_edges().replace("\\", "/")
	enregistrer()


## Identifiant stable de cet appareil, créé au premier besoin.
func identifiant_appareil() -> String:
	if appareil_id.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		appareil_id = "%s-%08x" % [OS.get_name().to_lower(), rng.randi()]
		enregistrer()
	return appareil_id


func definir_manette(index: int) -> void:
	manette_joueur1 = index
	enregistrer()


func definir_style_boutons(style: String) -> void:
	if style_boutons == style:
		return
	style_boutons = style
	enregistrer()
	format_change.emit(format_effectif())


func definir_apercu_video(actif: bool) -> void:
	apercu_video = actif
	enregistrer()


func definir_musique_ambiance(active: bool) -> void:
	musique_ambiance = active
	enregistrer()
	ambiance_changee.emit()


func definir_copie_sauvegardes(active: bool) -> void:
	copie_sauvegardes = active
	enregistrer()


func definir_sons_interface(actifs: bool) -> void:
	sons_interface = actifs
	enregistrer()


func definir_son_apercu(actif: bool) -> void:
	son_apercu = actif
	enregistrer()


func definir_scan_demarrage(actif: bool) -> void:
	scan_demarrage = actif
	enregistrer()


func definir_filtre_ecran(console: String, filtre: String) -> void:
	if filtre.is_empty():
		filtres_ecran.erase(console)
	else:
		filtres_ecran[console] = filtre
	enregistrer()


## Dossier qui contient déjà des données AegisFE (réinstallation, autre copie) ?
func est_dossier_aegisfe(chemin: String) -> bool:
	return not chemin.is_empty() and FileAccess.file_exists(Fichiers.normaliser_chemin(chemin).path_join("config.json"))


## Reprend un dossier de données existant sans rien y réécrire : seul le fichier
## d'emplacement à côté de l'appli change ; l'appli doit ensuite redémarrer pour
## tout relire (réglages, profils, bibliothèque). Renvoie une erreur, ou "".
func reprendre_dossier_donnees(chemin: String) -> String:
	var propre: String = Fichiers.normaliser_chemin(chemin)
	if not est_dossier_aegisfe(propre):
		return tr("Ce dossier ne contient pas de données AegisFE (config.json).")
	var pointeur := FileAccess.open(dossier_base().path_join(FICHIER_POINTEUR), FileAccess.WRITE)
	if pointeur == null:
		return tr("Impossible de mémoriser l'emplacement dans %s.") % dossier_base()
	pointeur.store_line(propre)
	pointeur.close()
	Journal.info("Dossier de données existant repris : %s" % propre)
	return ""


## Note la version ouverte (« Quoi de neuf » ne s'affiche qu'une fois).
func definir_version_vue(version: String) -> void:
	version_vue = version
	enregistrer()
