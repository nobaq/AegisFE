extends Node
## Médias des jeux : import des jaquettes locales (Artbox) et, à l'étape V4,
## récupération sur ScreenScraper. Fournit aussi les images à l'interface,
## décodées hors du fil principal pour ne jamais figer la navigation.
# L'Artbox n'est jamais modifié : on en tire des copies réduites, rangées dans
# <données>/medias/<console>/jaquettes/.

signal import_progression(fait: int, total: int)
signal import_termine(trouvees: int, total: int)

## Hauteur des copies : nette sur la fiche d'un jeu en 4K, légère pour les grilles.
const HAUTEUR_JAQUETTE: int = 860
const QUALITE_JAQUETTE: float = 0.78
## Dos, tranche, disque… : seules les faces avant servent de jaquette.
const SUFFIXES_ANNEXES: Array[String] = ["-back", "-backmade", "-disc", "-spine", "-spinemade"]
const EXTENSIONS_IMAGES: Array[String] = ["png", "jpg", "jpeg", "webp"]
## Nombre d'images gardées en mémoire ; au-delà, les plus anciennes sont oubliées.
## Images gardées en mémoire ; moins sur Android, où la mémoire graphique est comptée.
var _cache_max: int = 160 if OS.has_feature("android") else 400

var _tache_import: int = -1
var _import_en_cours: bool = false
var _textures: Dictionary = {}
var _attentes: Dictionary = {}
var _taches_images: Dictionary = {}


func _ready() -> void:
	# Nouveaux jeux trouvés : on leur cherche une jaquette dans la foulée.
	Bibliotheque.scan_termine.connect(func(_j: int, _c: int) -> void: importer_artbox())
	_ss_installer()
	# Vidéos restées en MP4 (Godot ne lit que l'OGV) : converties en fond,
	# au démarrage et après chaque passage de ScreenScraper.
	get_tree().create_timer(DELAI_CONVERSION_AUTO_S).timeout.connect(convertir_videos_auto)
	ss_termine.connect(func(_m: String) -> void: convertir_videos_auto())


# --- Import de l'Artbox ---

func import_en_cours() -> bool:
	return _import_en_cours


## Dossier « Artbox » voisin d'un dossier de ROMs, proposé à l'utilisateur.
func artbox_detecte() -> String:
	for roms: String in Config.dossiers_roms:
		var candidat: String = roms.get_base_dir().path_join("Artbox")
		if DirAccess.dir_exists_absolute(candidat):
			return candidat
	return ""


## Cherche une jaquette dans l'Artbox pour chaque jeu qui n'en a pas encore.
## Faux si rien n'est à faire ou si un import tourne déjà.
func importer_artbox() -> bool:
	if _import_en_cours or Config.mode_demo or Config.dossier_artbox.is_empty() or Config.dossier_donnees.is_empty():
		return false
	var travaux: Array[Dictionary] = []
	for console: String in Bibliotheque.consoles():
		for fiche: Dictionary in Bibliotheque.jeux(console):
			var actuelle: String = String(fiche["medias"].get("jaquette", "")) if fiche["medias"] is Dictionary else ""
			if not actuelle.is_empty() and FileAccess.file_exists(Config.chemin_donnees(actuelle)):
				continue
			var fichier: String = fiche["fichier"]
			var chemin: String = fiche["chemin"]
			var relatif: String = "medias/%s/jaquettes/%s.webp" % [console, fichier.get_basename().replace("/", "_")]
			travaux.append({
				"id": fiche["id"],
				# Même nom de dossier que celui des ROMs : Roms/ps2 ↔ Artbox/ps2.
				"dossier": chemin.trim_suffix("/" + fichier).get_file() if chemin.ends_with(fichier) else console,
				"base": fichier.get_file().get_basename() if not fichier.get_extension().is_empty() else fichier.get_file(),
				"titre": fiche["titre"],
				"relatif": relatif,
				"cible": Config.chemin_donnees(relatif),
			})
	if travaux.is_empty():
		return false
	_import_en_cours = true
	Journal.info("Import des jaquettes Artbox : %d jeux sans jaquette" % travaux.size())
	_tache_import = WorkerThreadPool.add_task(_importer_en_fond.bind(Config.dossier_artbox, travaux), false, "Import des jaquettes")
	return true


func _importer_en_fond(artbox: String, travaux: Array[Dictionary]) -> void:
	# 1. Associer chaque jeu à sa jaquette (rapide : lecture des noms seulement).
	var index: Dictionary = {}
	var a_reduire: Array[Dictionary] = []
	for t: Dictionary in travaux:
		if not index.has(t["dossier"]):
			index[t["dossier"]] = _indexer(artbox.path_join(t["dossier"]))
		var source: String = _trouver(index[t["dossier"]], t)
		if not source.is_empty():
			t["source"] = source
			a_reduire.append(t)
	# 2. Réduire les images sur tous les cœurs du processeur.
	_reussites = []
	_reussites.resize(a_reduire.size())
	_reussites.fill(0.0)
	_faites = 0
	var groupe: int = WorkerThreadPool.add_group_task(_reduire_un.bind(a_reduire), a_reduire.size(), -1, false, "Réduction des jaquettes")
	WorkerThreadPool.wait_for_group_task_completion(groupe)
	var resultats: Dictionary = {}
	for i: int in a_reduire.size():
		if _reussites[i] > 0.0:
			resultats[a_reduire[i]["id"]] = {"jaquette": a_reduire[i]["relatif"], "ratio": snappedf(_reussites[i], 0.001)}
	_import_fini.call_deferred(resultats, travaux.size())


var _reussites: Array = []
var _faites: int = 0
var _verrou := Mutex.new()


func _reduire_un(i: int, a_reduire: Array[Dictionary]) -> void:
	var ratio: float = _reduire(a_reduire[i]["source"], a_reduire[i]["cible"])
	_verrou.lock()
	_reussites[i] = ratio
	_faites += 1
	var faites: int = _faites
	_verrou.unlock()
	if faites % 10 == 0 or faites == a_reduire.size():
		import_progression.emit.call_deferred(faites, a_reduire.size())


# Faces avant d'un dossier de console, par nom exact et par nom simplifié
# (sans régions ni ponctuation) pour tolérer de petites différences.
func _indexer(dossier: String) -> Dictionary:
	var exact: Dictionary = {}
	var souple: Dictionary = {}
	for sous: String in ["covers", ""]:
		var chemin: String = dossier.path_join(sous) if not sous.is_empty() else dossier
		if not DirAccess.dir_exists_absolute(chemin):
			continue
		for nom: String in DirAccess.get_files_at(chemin):
			if not nom.get_extension().to_lower() in EXTENSIONS_IMAGES:
				continue
			var base: String = nom.get_basename()
			if base.contains("-manual-") or SUFFIXES_ANNEXES.any(func(s: String) -> bool: return base.to_lower().ends_with(s)):
				continue
			var complet: String = chemin.path_join(nom)
			if not exact.has(base.to_lower()):
				exact[base.to_lower()] = complet
			var cle: String = _cle_souple(base)
			if not cle.is_empty() and not souple.has(cle):
				souple[cle] = complet
		if not exact.is_empty():
			break
	return {"exact": exact, "souple": souple}


func _trouver(index: Dictionary, travail: Dictionary) -> String:
	var base: String = travail["base"]
	if index["exact"].has(base.to_lower()):
		return index["exact"][base.to_lower()]
	for cle: String in [_cle_souple(base), _cle_souple(travail["titre"])]:
		if not cle.is_empty() and index["souple"].has(cle):
			return index["souple"][cle]
	return ""


# « Legend of Zelda, The - Wind Waker (Europe) (En,Fr) » → « legend of zelda the wind waker ».
static func _cle_souple(nom: String) -> String:
	var sans_parentheses: String = ""
	var profondeur: int = 0
	for c: String in nom:
		if c == "(" or c == "[":
			profondeur += 1
		elif (c == ")" or c == "]") and profondeur > 0:
			profondeur -= 1
		elif profondeur == 0:
			sans_parentheses += c
	return AnalyseRoms.normaliser(sans_parentheses)


## Copie réduite d'une image ; renvoie sa forme (largeur / hauteur), ou 0 en cas d'échec.
func _reduire(source: String, cible: String) -> float:
	var image: Image = _lire_image(source)
	if image == null:
		return 0.0
	if image.get_height() > HAUTEUR_JAQUETTE:
		var largeur: int = maxi(1, roundi(image.get_width() * float(HAUTEUR_JAQUETTE) / image.get_height()))
		image.resize(largeur, HAUTEUR_JAQUETTE, Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute(cible.get_base_dir())
	if image.save_webp(cible, true, QUALITE_JAQUETTE) != OK:
		return 0.0
	return float(image.get_width()) / image.get_height()


# Le format est reconnu d'après le contenu : certaines jaquettes « .png » sont
# en réalité des JPEG. Renvoie null si l'image est illisible (JPEG CMJN…).
static func _lire_image(source: String) -> Image:
	var octets: PackedByteArray = FileAccess.get_file_as_bytes(source)
	if octets.size() < 12:
		return null
	var image := Image.new()
	var erreur: Error = ERR_FILE_UNRECOGNIZED
	if octets[0] == 0x89 and octets[1] == 0x50:
		erreur = image.load_png_from_buffer(octets)
	elif octets[0] == 0xFF and octets[1] == 0xD8:
		erreur = image.load_jpg_from_buffer(octets)
	elif octets.slice(0, 4).get_string_from_ascii() == "RIFF" and octets.slice(8, 12).get_string_from_ascii() == "WEBP":
		erreur = image.load_webp_from_buffer(octets)
	elif octets[0] == 0x42 and octets[1] == 0x4D:
		erreur = image.load_bmp_from_buffer(octets)
	return image if erreur == OK and not image.is_empty() else null


func _import_fini(resultats: Dictionary, total: int) -> void:
	WorkerThreadPool.wait_for_task_completion(_tache_import)
	_import_en_cours = false
	# Une jaquette réimportée remplace l'ancienne image gardée en mémoire.
	for id: String in resultats:
		_oublier_texture(Config.chemin_donnees(resultats[id]["jaquette"]))
	Bibliotheque.definir_medias(resultats)
	Journal.info("Import des jaquettes terminé : %d trouvées sur %d" % [resultats.size(), total])
	import_termine.emit(resultats.size(), total)


# --- Images pour l'interface ---

## Fournit l'image d'un média (chemin relatif aux données) à « rappel », qui
## reçoit une Texture2D ou null. Décodée en arrière-plan, puis gardée en mémoire.
func texture(relatif: String, rappel: Callable) -> void:
	if relatif.is_empty() or Config.dossier_donnees.is_empty():
		rappel.call(null)
		return
	texture_fichier(Config.chemin_donnees(relatif), 0, rappel)


## Comme texture(), pour un fichier quelconque (Artbox) ; « hauteur_max » réduit
## les grandes images (0 = taille d'origine) pour ménager la mémoire.
func texture_fichier(chemin: String, hauteur_max: int, rappel: Callable) -> void:
	var cle: String = "%s@%d" % [chemin, hauteur_max]
	if _textures.has(cle):
		rappel.call(_toucher(cle))
		return
	if _attentes.has(cle):
		_attentes[cle].append(rappel)
		return
	_attentes[cle] = [rappel]
	_taches_images[cle] = WorkerThreadPool.add_task(_charger_en_fond.bind(cle, chemin, hauteur_max), false, "Image")


func _charger_en_fond(cle: String, chemin: String, hauteur_max: int) -> void:
	var image: Image = _lire_image(chemin) if FileAccess.file_exists(chemin) else null
	if image != null and hauteur_max > 0 and image.get_height() > hauteur_max:
		image.resize(maxi(1, roundi(image.get_width() * float(hauteur_max) / image.get_height())), hauteur_max, Image.INTERPOLATE_LANCZOS)
	_image_chargee.call_deferred(cle, image)


func _image_chargee(cle: String, image: Image) -> void:
	WorkerThreadPool.wait_for_task_completion(_taches_images[cle])
	_taches_images.erase(cle)
	var tex: Texture2D = ImageTexture.create_from_image(image) if image != null and not image.is_empty() else null
	if tex != null:
		_textures[cle] = tex
		while _textures.size() > _cache_max:
			_textures.erase(_textures.keys()[0])
	for rappel: Callable in _attentes.get(cle, []):
		if rappel.is_valid():
			rappel.call(tex)
	_attentes.erase(cle)
	if cle.contains("@v"):
		_vignettes_en_cours -= 1
		_lancer_vignettes()


# --- Vignettes des grilles ---
# Une jaquette de 860 px pour une carte de 250 px gaspille mémoire et décodage :
# les grilles reçoivent une copie réduite, à la taille réellement affichée
# (par paliers), regroupée avec les autres dans <données>/cache/vignettes/
# (voir CacheVignettes). Elle est refaite d'elle-même si la jaquette d'origine
# est plus récente.

const PALIERS_VIGNETTE: Array[int] = [180, 270, 400, 600]
const QUALITE_VIGNETTE: float = 0.8

var _cache_vignettes: CacheVignettes
## Vignettes en attente [clé, source, relatif, palier] : quelques-unes à la fois
## seulement, sinon leur première fabrication occupe tous les cœurs et le
## défilement saccade.
var _file_vignettes: Array[Array] = []
var _vignettes_en_cours: int = 0
var _vignettes_max: int = 2 if OS.has_feature("android") else clampi(OS.get_processor_count() - 2, 1, 4)


func _lancer_vignettes() -> void:
	while _vignettes_en_cours < _vignettes_max and not _file_vignettes.is_empty():
		var v: Array = _file_vignettes.pop_front()
		_vignettes_en_cours += 1
		_taches_images[v[0]] = WorkerThreadPool.add_task(_charger_vignette.bind(v[0], v[1], v[2], v[3], _cache()), false, "Vignette")


func _exit_tree() -> void:
	if _cache_vignettes != null:
		_cache_vignettes.fermer()


# Créé sur le fil principal ; recréé si le dossier de données a changé.
func _cache() -> CacheVignettes:
	var racine: String = Config.chemin_donnees("cache/vignettes")
	if _cache_vignettes == null or _cache_vignettes.racine() != racine:
		if _cache_vignettes != null:
			_cache_vignettes.fermer()
		_cache_vignettes = CacheVignettes.new(racine)
	return _cache_vignettes


## Comme texture(), en version réduite pour une image affichée sur « hauteur »
## pixels de l'interface (avant mise à l'échelle de la fenêtre).
func vignette(relatif: String, hauteur: float, rappel: Callable) -> void:
	if relatif.is_empty() or Config.dossier_donnees.is_empty():
		rappel.call(null)
		return
	var palier: int = palier_vignette(hauteur * facteur_ecran())
	# Android : écrans très denses ; 400 px suffisent pour une carte et ménagent la mémoire.
	if OS.has_feature("android") and (palier == 0 or palier > 400):
		palier = 400
	if palier == 0:
		texture(relatif, rappel)
		return
	var source: String = Config.chemin_donnees(relatif)
	var cle: String = "%s@v%d" % [source, palier]
	if _textures.has(cle):
		rappel.call(_toucher(cle))
		return
	if _attentes.has(cle):
		_attentes[cle].append(rappel)
		return
	_attentes[cle] = [rappel]
	_file_vignettes.append([cle, source, relatif, palier])
	_lancer_vignettes()


## Plus petit palier qui couvre « pixels » ; 0 au-delà (image d'origine).
static func palier_vignette(pixels: float) -> int:
	for palier: int in PALIERS_VIGNETTE:
		if pixels <= palier:
			return palier
	return 0


## Pixels réels par pixel d'interface (la fenêtre agrandit l'interface).
func facteur_ecran() -> float:
	var fenetre: Window = get_tree().root
	if fenetre.content_scale_size.y <= 0:
		return 1.0
	return maxf(1.0, float(fenetre.size.y) / fenetre.content_scale_size.y)


func _charger_vignette(cle: String, source: String, relatif: String, palier: int, cache: CacheVignettes) -> void:
	var image: Image = null
	var existe: bool = FileAccess.file_exists(source)
	var date: int = FileAccess.get_modified_time(source) if existe else 0
	var paquet: String = CacheVignettes.nom_paquet(relatif, palier)
	var octets: PackedByteArray = cache.lire(paquet, relatif, date)
	if not octets.is_empty():
		image = Image.new()
		if image.load_webp_from_buffer(octets) != OK:
			image = null
	if image == null and existe:
		image = _lire_image(source)
		if image != null and image.get_height() > palier:
			image.resize(maxi(1, roundi(image.get_width() * float(palier) / image.get_height())), palier, Image.INTERPOLATE_LANCZOS)
			cache.ecrire(paquet, relatif, date, image.save_webp_to_buffer(true, QUALITE_VIGNETTE))
	_image_chargee.call_deferred(cle, image)


func _oublier_texture(chemin: String) -> void:
	for cle: String in _textures.keys():
		if cle.begins_with(chemin + "@"):
			_textures.erase(cle)


# --- Médias d'un jeu choisis par l'utilisateur ---
# Les fichiers choisis sont copiés (réduits pour les images) dans le dossier de
# données : l'original peut ensuite être déplacé sans rien casser.

## Émis quand les médias d'un jeu ont changé (ou qu'une opération a échoué : « erreur » non vide).
signal medias_modifies(id: String, erreur: String)

const HAUTEUR_IMAGE: int = 1440
const EXTENSIONS_VIDEOS: Array[String] = ["ogv", "mp4", "mkv", "webm", "avi", "mov"]

var _taches_medias: Dictionary = {}
var _compteur_medias: int = 0


func _base_media(fiche: Dictionary) -> String:
	return String(fiche["fichier"]).get_basename().replace("/", "_")


## Remplace (ou ajoute) la jaquette d'un jeu par une image choisie.
func definir_jaquette(id: String, source: String) -> void:
	var fiche: Dictionary = Bibliotheque.jeu(id)
	if not _media_possible(id, fiche):
		return
	var console: String = Bibliotheque.console_de(id)
	var relatif: String = "medias/%s/jaquettes/%s.webp" % [console, _base_media(fiche)]
	_en_fond(func() -> Dictionary:
		var ratio: float = _reduire(source, Config.chemin_donnees(relatif))
		if ratio <= 0.0:
			return {"erreur": tr("Image illisible : %s") % source.get_file()}
		return {"medias": {"jaquette": relatif, "ratio": snappedf(ratio, 0.001)}, "oublier": [Config.chemin_donnees(relatif)]}
	, id)


## Ajoute des images (captures, artworks…) à la galerie d'un jeu.
func ajouter_images(id: String, sources: PackedStringArray) -> void:
	var fiche: Dictionary = Bibliotheque.jeu(id)
	if not _media_possible(id, fiche):
		return
	var console: String = Bibliotheque.console_de(id)
	var existantes: Array = (fiche["medias"].get("images", []) as Array).duplicate()
	var base: String = _base_media(fiche)
	var depart: int = Time.get_ticks_msec()
	_en_fond(func() -> Dictionary:
		var images: Array = existantes
		var illisibles: PackedStringArray = []
		for i: int in sources.size():
			var relatif: String = "medias/%s/images/%s-%d-%d.webp" % [console, base, depart, i]
			var image: Image = _lire_image(sources[i])
			if image == null:
				illisibles.append(sources[i].get_file())
				continue
			if image.get_height() > HAUTEUR_IMAGE:
				image.resize(maxi(1, roundi(image.get_width() * float(HAUTEUR_IMAGE) / image.get_height())), HAUTEUR_IMAGE, Image.INTERPOLATE_LANCZOS)
			DirAccess.make_dir_recursive_absolute(Config.chemin_donnees(relatif).get_base_dir())
			if image.save_webp(Config.chemin_donnees(relatif), true, QUALITE_JAQUETTE) == OK:
				images.append(relatif)
		var resultat: Dictionary = {"medias": {"images": images}}
		if not illisibles.is_empty():
			resultat["erreur"] = tr("Images illisibles : %s") % ", ".join(illisibles)
		return resultat
	, id)


## Retire une image ajoutée par l'utilisateur (sa copie est supprimée, jamais l'original).
func retirer_image(id: String, relatif: String) -> void:
	var fiche: Dictionary = Bibliotheque.jeu(id)
	if fiche.is_empty():
		return
	var images: Array = (fiche["medias"].get("images", []) as Array).duplicate()
	images.erase(relatif)
	if relatif.begins_with("medias/"):
		DirAccess.remove_absolute(Config.chemin_donnees(relatif))
	_oublier_texture(Config.chemin_donnees(relatif))
	Bibliotheque.definir_medias({id: {"images": images}})
	medias_modifies.emit(id, "")


## Associe une vidéo à un jeu (copiée telle quelle).
func definir_video(id: String, source: String) -> void:
	var fiche: Dictionary = Bibliotheque.jeu(id)
	if not _media_possible(id, fiche):
		return
	var extension: String = source.get_extension().to_lower()
	if not extension in EXTENSIONS_VIDEOS:
		medias_modifies.emit(id, tr("Format de vidéo non pris en charge : %s") % extension)
		return
	var relatif: String = "medias/%s/videos/%s.%s" % [Bibliotheque.console_de(id), _base_media(fiche), extension]
	var ffmpeg: String = Config.chemin_ffmpeg()
	_en_fond(func() -> Dictionary:
		var cible: String = Config.chemin_donnees(relatif)
		# Convertie directement depuis l'original quand c'est possible : lue dans l'appli.
		if extension != "ogv" and not ffmpeg.is_empty():
			var ogv: String = relatif.get_basename() + ".ogv"
			if convertir_en_ogv(ffmpeg, source, Config.chemin_donnees(ogv)):
				return {"medias": {"video": ogv}}
		DirAccess.make_dir_recursive_absolute(cible.get_base_dir())
		if DirAccess.copy_absolute(source, cible) != OK:
			return {"erreur": tr("Impossible de copier la vidéo dans %s.") % cible.get_base_dir()}
		return {"medias": {"video": relatif}}
	, id)


func retirer_video(id: String) -> void:
	var fiche: Dictionary = Bibliotheque.jeu(id)
	var relatif: String = String(fiche.get("medias", {}).get("video", ""))
	if relatif.is_empty():
		return
	if relatif.begins_with("medias/"):
		DirAccess.remove_absolute(Config.chemin_donnees(relatif))
	fiche["medias"].erase("video")
	Bibliotheque.definir_medias({id: {}})
	medias_modifies.emit(id, "")


func _media_possible(id: String, fiche: Dictionary) -> bool:
	if fiche.is_empty():
		return false
	if Config.mode_demo or Config.dossier_donnees.is_empty():
		medias_modifies.emit(id, tr("Choisissez d'abord un dossier de données."))
		return false
	if not fiche["medias"] is Dictionary:
		fiche["medias"] = {}
	return true


# Copie et réduction hors du fil principal ; « travail » renvoie
# {"medias": {...}, "erreur": "...", "oublier": [chemins]}.
func _en_fond(travail: Callable, id: String) -> void:
	_compteur_medias += 1
	var numero: int = _compteur_medias
	_taches_medias[numero] = WorkerThreadPool.add_task(func() -> void:
		var resultat: Dictionary = travail.call()
		_media_fini.call_deferred(id, resultat, numero)
	, false, "Média")


func _media_fini(id: String, resultat: Dictionary, numero: int) -> void:
	WorkerThreadPool.wait_for_task_completion(_taches_medias[numero])
	_taches_medias.erase(numero)
	for chemin: String in resultat.get("oublier", []):
		_oublier_texture(chemin)
	if resultat.has("medias"):
		Bibliotheque.definir_medias({id: resultat["medias"]})
	medias_modifies.emit(id, String(resultat.get("erreur", "")))


# --- Annexes de l'Artbox : dos, tranche, disque, pages du manuel ---

const LEGENDES_ANNEXES: Dictionary = {
	"face": "Jaquette", "-back": "Dos de la boîte", "-backmade": "Dos de la boîte",
	"-spine": "Tranche", "-spinemade": "Tranche", "-disc": "Disque", "manual": "Manuel",
}
var _annexes: Dictionary = {}


## Images de l'Artbox liées à un jeu : [{chemin, legende}], dans l'ordre face,
## dos, tranche, disque puis pages du manuel. Lecture seule.
func annexes_artbox(fiche: Dictionary) -> Array[Dictionary]:
	var resultat: Array[Dictionary] = []
	if Config.dossier_artbox.is_empty() or String(fiche.get("chemin", "")).is_empty():
		return resultat
	var fichier: String = fiche["fichier"]
	var chemin: String = fiche["chemin"]
	var dossier: String = chemin.trim_suffix("/" + fichier).get_file() if chemin.ends_with(fichier) else Bibliotheque.console_de(fiche["id"])
	if not _annexes.has(dossier):
		_annexes[dossier] = _indexer_annexes(Config.dossier_artbox.path_join(dossier))
	var index: Dictionary = _annexes[dossier]
	var base: String = fichier.get_file().get_basename() if not fichier.get_extension().is_empty() else fichier.get_file()
	var racine: String = base.to_lower()
	if not index["groupes"].has(racine):
		racine = index["souple"].get(_cle_souple(base), index["souple"].get(_cle_souple(fiche["titre"]), ""))
	for entree: Array in index["groupes"].get(racine, []):
		resultat.append({"chemin": entree[1], "legende": tr(LEGENDES_ANNEXES.get(entree[0], "Image"))})
	return resultat


func _indexer_annexes(dossier: String) -> Dictionary:
	var groupes: Dictionary = {}
	var souple: Dictionary = {}
	var ordre: Array[String] = ["face", "-back", "-backmade", "-spine", "-spinemade", "-disc", "manual"]
	for sous: String in ["covers", "manuals"]:
		var chemin: String = dossier.path_join(sous)
		if not DirAccess.dir_exists_absolute(chemin):
			continue
		for nom: String in DirAccess.get_files_at(chemin):
			if not nom.get_extension().to_lower() in EXTENSIONS_IMAGES:
				continue
			var base: String = nom.get_basename()
			var genre: String = "face"
			var racine: String = base
			var position: int = base.find("-manual-")
			if position >= 0:
				genre = "manual"
				racine = base.left(position)
			else:
				for suffixe: String in SUFFIXES_ANNEXES:
					if base.to_lower().ends_with(suffixe):
						genre = suffixe
						racine = base.left(base.length() - suffixe.length())
						break
			var cle: String = racine.strip_edges().to_lower()
			if not groupes.has(cle):
				groupes[cle] = []
				souple[_cle_souple(racine)] = cle
			groupes[cle].append([genre, chemin.path_join(nom)])
	for cle: String in groupes:
		groupes[cle].sort_custom(func(a: Array, b: Array) -> bool:
			var ia: int = ordre.find(a[0])
			var ib: int = ordre.find(b[0])
			return ia < ib if ia != ib else String(a[1]) < String(b[1]))
	return {"groupes": groupes, "souple": souple}


# --- ScreenScraper ---
# Une file unique, servie par un ou plusieurs « postes » : autant que le compte
# a de fils autorisés (maxthreads, POSTES_MAX au plus), chaque poste ne faisant
# qu'une demande à la fois. La file est enregistrée à chaque jeu et reprise au
# démarrage ; elle s'arrête net au quota du jour. Un média déjà en cache n'est
# jamais retéléchargé.
# Pour aller plus vite sans rien demander de plus au serveur : les empreintes
# des prochains jeux sont calculées d'avance, et la réduction des jaquettes et
# la conversion des vidéos se font en arrière-plan pendant que la file avance.

signal ss_progression(fait: int, total: int, titre: String)
signal ss_termine(message: String)
## Un jeu vient d'être traité (« erreur » vide s'il a été reconnu).
signal ss_jeu_traite(id: String, erreur: String)
signal ss_recherche_terminee(id: String, resultats: Array, erreur: String)
## Jaquettes proposées par ScreenScraper pour un jeu : [{type, region, url, format, cle}].
signal ss_jaquettes_recues(id: String, jaquettes: Array, erreur: String)

const FICHIER_FILE_SS: String = "screenscraper_file.json"
## Au-delà, pas d'empreinte (trop longue à calculer) : nom et taille suffisent.
const TAILLE_MAX_EMPREINTE: int = 128 * 1024 * 1024
const PAUSE_TROP_DE_DEMANDES: float = 5.0
## Pendant une série, les pages sont redessinées tous les N jeux seulement.
const ANNONCE_TOUS_LES: int = 50
## Postes en parallèle, même si le compte en autorise davantage : on reste courtois.
const POSTES_MAX: int = 4
## Empreintes calculées d'avance pour les prochains jeux de la file, et combien
## à la fois (un disque lit mal plusieurs gros fichiers en même temps).
const EMPREINTES_AVANCE: int = 3
const EMPREINTES_SIMULTANEES: int = 2
const ERREURS_MAX: int = 30

var _ss_file: Array[String] = []
var _ss_choix: Dictionary = {}
## Jeux dont la jaquette doit être reprise de ScreenScraper, même s'ils en ont une.
var _ss_forcer_jaquette: Dictionary = {}
var _ss_isoles: Dictionary = {}
var _ss_actif: bool = false
## File mise en pause par l'utilisateur : elle n'est pas reprise au démarrage.
var _ss_pause: bool = false
var _ss_total: int = 0
var _ss_fait: int = 0
var _ss_reconnus: int = 0
var _ss_quotas: Dictionary = {}
## Postes : {http, http_media, courant: {} si libre, bloque: attente après un « trop de demandes »}.
var _ss_postes: Array[Dictionary] = []
## Numéro de chaque jeu commencé : une réponse tardive d'un jeu abandonné est ignorée.
var _ss_jeton: int = 0
## Empreintes prêtes {id: {nom, taille, md5}} et en cours de calcul {id: tâche}.
var _ss_empreintes: Dictionary = {}
var _ss_empreintes_en_cours: Dictionary = {}
## Jeux identifiés dont la jaquette ou la vidéo est encore en préparation : {numéro: {tache, jeu}}.
var _ss_finitions: Dictionary = {}
var _ss_numero_finition: int = 0
## Derniers jeux non reconnus ou en erreur : [{id, titre, erreur}], le plus récent d'abord.
var _ss_erreurs: Array[Dictionary] = []
var _ss_http_recherche: HTTPRequest
var _ss_http_jaquettes: HTTPRequest
var _ss_http_jaquette: HTTPRequest


func _ss_installer() -> void:
	for i: int in POSTES_MAX:
		_ss_postes.append({
			"http": _nouvelle_requete(60.0, _sur_reponse_ss.bind(i)),
			"http_media": _nouvelle_requete(600.0, _sur_media_ss.bind(i)),
			"courant": {},
			"bloque": false,
		})
	_ss_http_recherche = _nouvelle_requete(60.0, _sur_recherche_ss)
	_ss_http_jaquettes = _nouvelle_requete(60.0, _sur_jaquettes_ss)
	_ss_http_jaquette = _nouvelle_requete(120.0, _sur_jaquette_ss)
	_ss_http_apercu = _nouvelle_requete(30.0, _sur_apercu_ss)
	# Laisse l'interface démarrer avant de reprendre une file inachevée.
	get_tree().create_timer(3.0).timeout.connect(_ss_reprendre)


func _nouvelle_requete(delai: float, rappel: Callable) -> HTTPRequest:
	var requete := HTTPRequest.new()
	requete.timeout = delai
	requete.use_threads = true
	requete.request_completed.connect(rappel)
	add_child(requete)
	return requete


## "" si ScreenScraper est utilisable, sinon ce qu'il manque.
func ss_pret() -> String:
	if Config.mode_demo or Config.dossier_donnees.is_empty():
		return tr("Choisissez d'abord un dossier de données.")
	if String(Config.secrets_screenscraper()["devid"]).is_empty():
		return tr("Identifiants développeur manquants : placez secrets.cfg (modèle : secrets.cfg.exemple) à côté de l'appli ou dans le dossier de données.")
	if Config.ss_identifiant.is_empty() or Config.ss_mot_de_passe.is_empty():
		return tr("Saisissez votre compte ScreenScraper dans les Paramètres.")
	return ""


func ss_en_cours() -> bool:
	return _ss_actif


func ss_restants() -> int:
	return _ss_file.size()


## Vrai si une file attend, mise en pause (ou arrêtée par le quota).
func ss_en_pause() -> bool:
	return not _ss_actif and not _ss_file.is_empty()


## Titres des jeux en cours de recherche, séparés par « · » ("" entre deux jeux).
func ss_titre_courant() -> String:
	if not _ss_actif:
		return ""
	var titres: PackedStringArray = []
	for poste: Dictionary in _ss_postes:
		if not (poste["courant"] as Dictionary).is_empty():
			titres.append(String(poste["courant"]["titre"]))
	return " · ".join(titres)


## Nombre de jeux traités en même temps (selon le compte ScreenScraper).
func ss_postes() -> int:
	return clampi(int(_ss_quotas.get("threads", 1)), 1, POSTES_MAX)


## Progression de la série en cours : {fait, total, reconnus}.
func ss_avancement() -> Dictionary:
	return {"fait": _ss_fait, "total": _ss_total, "reconnus": _ss_reconnus}


func ss_erreurs() -> Array[Dictionary]:
	return _ss_erreurs


## Quotas connus du compte : {"faites", "max", "threads"} ({} avant la première réponse).
func ss_quotas() -> Dictionary:
	return _ss_quotas


## Met la file en pause : les jeux en cours y retournent, rien n'est perdu.
func ss_mettre_en_pause() -> void:
	if not _ss_actif:
		return
	_ss_pause = true
	_ss_interrompre(tr("En pause : %d jeux en attente.") % (_ss_file.size() + _ss_jeux_en_cours().size()))


## Reprend une file en pause ou arrêtée par le quota. Renvoie une erreur ou "".
func ss_reprendre() -> String:
	var erreur: String = ss_pret()
	if not erreur.is_empty():
		return erreur
	if _ss_file.is_empty():
		return tr("Aucun jeu en attente.")
	_ss_pause = false
	_ss_demarrer()
	return ""


## Laisse de côté les jeux en cours de recherche : ils ne sont pas marqués et
## seront cherchés à la prochaine série. La file continue avec les suivants.
func ss_passer() -> void:
	if not _ss_actif:
		return
	for i: int in _ss_postes.size():
		var poste: Dictionary = _ss_postes[i]
		var c: Dictionary = poste["courant"]
		if c.is_empty():
			continue
		(poste["http"] as HTTPRequest).cancel_request()
		(poste["http_media"] as HTTPRequest).cancel_request()
		poste["courant"] = {}
		var id: String = c["id"]
		_ss_choix.erase(id)
		Journal.info("ScreenScraper : jeu passé, %s" % id)
		if _ss_isoles.has(id):
			_ss_isoles.erase(id)
			ss_jeu_traite.emit(id, tr("Recherche passée."))
		_ss_fait += 1
	ss_progression.emit(_ss_fait, _ss_total, "")
	_ss_sauver_file()
	_ss_distribuer()


## Met en file tous les jeux pas encore reconnus (d'une console, ou de toutes).
## Renvoie une erreur ou "". Les jeux exclus par l'utilisateur ne sont jamais
## repris. « refaire » reprend aussi les jeux déjà cherchés (utile après avoir
## changé ce qu'on veut récupérer) ; les médias en cache ne sont pas retéléchargés.
func ss_lancer_collection(consoles: PackedStringArray = [], refaire: bool = false) -> String:
	var erreur: String = ss_pret()
	if not erreur.is_empty():
		return erreur
	var ajoutes: int = 0
	var en_cours: Array[String] = _ss_jeux_en_cours()
	for c: String in Bibliotheque.consoles():
		if not consoles.is_empty() and not consoles.has(c):
			continue
		if Plateformes.obtenir(c).get("id_screenscraper") == null:
			continue
		for fiche: Dictionary in Bibliotheque.jeux(c):
			if bool(fiche.get("ss_exclu", false)):
				continue
			if not refaire and (fiche.get("screenscraper_id") != null or bool(fiche.get("ss_introuvable", false))):
				continue
			if not fiche["id"] in _ss_file and not fiche["id"] in en_cours:
				_ss_file.append(fiche["id"])
				ajoutes += 1
	if ajoutes == 0 and _ss_file.is_empty():
		return tr("Tous les jeux ont déjà été cherchés sur ScreenScraper.")
	_ss_demarrer()
	return ""


## Reprend sur ScreenScraper la jaquette de ces jeux, à la place de l'actuelle
## (jaquettes au format inhabituel). Passe par la file habituelle.
func ss_refaire_jaquettes(ids: Array[String]) -> String:
	var erreur: String = ss_pret()
	if not erreur.is_empty():
		return erreur
	var en_cours: Array[String] = _ss_jeux_en_cours()
	var ajoutes: int = 0
	for id: String in ids:
		var fiche: Dictionary = Bibliotheque.jeu(id)
		if fiche.is_empty() or Plateformes.obtenir(Bibliotheque.console_de(id)).get("id_screenscraper") == null:
			continue
		_ss_forcer_jaquette[id] = true
		if not id in _ss_file and not id in en_cours:
			_ss_file.append(id)
			ajoutes += 1
	if ajoutes == 0:
		return tr("Aucune jaquette à reprendre sur ScreenScraper.")
	_ss_demarrer()
	return ""


## Cherche un seul jeu tout de suite ; « gameid » (choix manuel) force la fiche
## ScreenScraper. Fonctionne aussi pour un jeu exclu : c'est une demande explicite.
func ss_identifier(id: String, gameid: int = 0) -> String:
	var erreur: String = ss_pret()
	if not erreur.is_empty():
		return erreur
	if id in _ss_jeux_en_cours():
		return tr("Ce jeu est déjà en cours de recherche.")
	_ss_file.erase(id)
	_ss_file.push_front(id)
	_ss_isoles[id] = true
	if gameid > 0:
		_ss_choix[id] = gameid
	_ss_demarrer()
	return ""


## Arrête la file et l'oublie (un arrêt dû au quota, lui, la garde pour plus tard).
func ss_arreter() -> void:
	if not _ss_actif:
		return
	for poste: Dictionary in _ss_postes:
		(poste["http"] as HTTPRequest).cancel_request()
		(poste["http_media"] as HTTPRequest).cancel_request()
		poste["courant"] = {}
	_ss_file.clear()
	_ss_finir(tr("Arrêté : %d jeux reconnus sur %d.") % [_ss_reconnus, _ss_fait])


## Oublie la file, qu'elle tourne ou soit en pause.
func ss_vider_file() -> void:
	if _ss_actif:
		ss_arreter()
		return
	_ss_file.clear()
	_ss_pause = false
	_ss_sauver_file()
	ss_termine.emit(tr("File vidée."))


## Recherche par titre pour le choix manuel ; réponse par ss_recherche_terminee.
func ss_rechercher(id: String, texte: String) -> String:
	var erreur: String = ss_pret()
	if not erreur.is_empty():
		return erreur
	var systeme: Variant = Plateformes.obtenir(Bibliotheque.console_de(id)).get("id_screenscraper")
	var parametres: Dictionary = {"recherche": AnalyseRoms.sans_code_disque(texte.strip_edges())}
	if systeme != null:
		parametres["systemeid"] = int(systeme)
	_ss_http_recherche.cancel_request()
	_ss_http_recherche.set_meta("id", id)
	if _ss_http_recherche.request(_ss_adresse("jeuRecherche.php", parametres)) != OK:
		return tr("Connexion à ScreenScraper impossible.")
	return ""


func _ss_adresse(service: String, parametres: Dictionary) -> String:
	return ScreenScraper.adresse(service, Config.secrets_screenscraper(), Config.ss_identifiant, Config.ss_mot_de_passe, parametres)


func _ss_reprendre() -> void:
	var donnees: Variant = Fichiers.lire_json(Config.chemin_donnees(FICHIER_FILE_SS)) if not Config.dossier_donnees.is_empty() else null
	if not donnees is Dictionary or not ss_pret().is_empty():
		return
	for id: Variant in donnees.get("file", []):
		if not Bibliotheque.jeu(String(id)).is_empty() and not String(id) in _ss_file:
			_ss_file.append(String(id))
	# Une file mise en pause attend que l'utilisateur la relance.
	_ss_pause = bool(donnees.get("pause", false))
	if not _ss_file.is_empty() and _ss_pause:
		Journal.info("ScreenScraper : file en pause (%d jeux)" % _ss_file.size())
	elif not _ss_file.is_empty():
		Journal.info("ScreenScraper : reprise de la file (%d jeux)" % _ss_file.size())
		_ss_demarrer()


func _ss_demarrer() -> void:
	_ss_pause = false
	_ss_sauver_file()
	if _ss_actif:
		_ss_total = _ss_fait + _ss_file.size() + _ss_jeux_en_cours().size() + _ss_finitions.size()
		_ss_distribuer()
		return
	_ss_actif = true
	_ss_fait = 0
	_ss_reconnus = 0
	_ss_total = _ss_file.size()
	Journal.info("ScreenScraper : %d jeux à chercher" % _ss_total)
	_ss_distribuer()


# Les jeux en cours sont enregistrés avec la file : un arrêt brutal de l'appli
# ne les perd pas.
func _ss_sauver_file() -> void:
	if Config.mode_demo or Config.dossier_donnees.is_empty():
		return
	var chemin: String = Config.chemin_donnees(FICHIER_FILE_SS)
	var tout: Array[String] = _ss_jeux_en_cours()
	tout.append_array(_ss_file)
	if tout.is_empty():
		if FileAccess.file_exists(chemin):
			DirAccess.remove_absolute(chemin)
		return
	Fichiers.ecrire_json(chemin, {"file": tout, "pause": _ss_pause})


func _ss_jeux_en_cours() -> Array[String]:
	var ids: Array[String] = []
	for poste: Dictionary in _ss_postes:
		if not (poste["courant"] as Dictionary).is_empty():
			ids.append(String(poste["courant"]["id"]))
	return ids


# Donne un jeu à chaque poste libre, prépare les empreintes suivantes, et
# termine la série quand tout est fait (finitions comprises).
func _ss_distribuer() -> void:
	if not _ss_actif:
		return
	for i: int in ss_postes():
		var poste: Dictionary = _ss_postes[i]
		while (poste["courant"] as Dictionary).is_empty() and not poste["bloque"] and not _ss_file.is_empty():
			_ss_commencer(i)
	_ss_preparer_empreintes()
	if _ss_file.is_empty() and _ss_jeux_en_cours().is_empty() and _ss_finitions.is_empty():
		_ss_finir(tr("Terminé : %d jeux reconnus sur %d.") % [_ss_reconnus, _ss_fait])


func _ss_commencer(i: int) -> void:
	var id: String = _ss_file.pop_front()
	var fiche: Dictionary = Bibliotheque.jeu(id)
	# Jeu disparu, ou exclu depuis sa mise en file (sauf demande explicite).
	if fiche.is_empty() or (bool(fiche.get("ss_exclu", false)) and not _ss_isoles.has(id)):
		_ss_total = maxi(_ss_fait, _ss_total - 1)
		_ss_sauver_file()
		return
	_ss_jeton += 1
	var c: Dictionary = {
		"id": id, "jeton": _ss_jeton, "titre": String(fiche["titre"]), "console": Bibliotheque.console_de(id),
		"base": _base_media(fiche), "infos": {}, "medias": {}, "a_telecharger": [], "attend_empreinte": true,
	}
	_ss_postes[i]["courant"] = c
	_ss_sauver_file()
	ss_progression.emit(_ss_fait, _ss_total, c["titre"])
	if _ss_empreintes.has(id):
		_ss_demander(i)
	else:
		_ss_calculer_empreinte(id)


# --- Empreintes, calculées hors du fil principal (une ROM peut peser des gigaoctets) ---

func _ss_preparer_empreintes() -> void:
	for j: int in mini(EMPREINTES_AVANCE, _ss_file.size()):
		if _ss_empreintes_en_cours.size() >= EMPREINTES_SIMULTANEES:
			return
		var id: String = _ss_file[j]
		if not _ss_empreintes.has(id) and not _ss_empreintes_en_cours.has(id):
			_ss_calculer_empreinte(id)


func _ss_calculer_empreinte(id: String) -> void:
	if _ss_empreintes.has(id) or _ss_empreintes_en_cours.has(id):
		return
	var fiche: Dictionary = Bibliotheque.jeu(id)
	if fiche.is_empty():
		return
	_ss_empreintes_en_cours[id] = WorkerThreadPool.add_task(_ss_empreinte_fond.bind(id, _chemin_rom(fiche)), false, "Empreinte ScreenScraper")


# Fichier à identifier : le premier disque pour une liste .m3u.
func _chemin_rom(fiche: Dictionary) -> String:
	var chemin: String = fiche.get("chemin", "")
	var fichier: String = fiche["fichier"]
	var disques: Array = fiche.get("disques", [])
	if fichier.get_extension().to_lower() == "m3u" and not disques.is_empty() and chemin.ends_with(fichier):
		return chemin.left(chemin.length() - fichier.length()).path_join(String(disques[0]))
	return chemin


func _ss_empreinte_fond(id: String, chemin: String) -> void:
	var taille: int = 0
	var md5: String = ""
	var f := FileAccess.open(chemin, FileAccess.READ) if FileAccess.file_exists(chemin) else null
	if f != null:
		taille = f.get_length()
		if taille <= TAILLE_MAX_EMPREINTE:
			var ctx := HashingContext.new()
			ctx.start(HashingContext.HASH_MD5)
			while f.get_position() < taille:
				ctx.update(f.get_buffer(1024 * 1024))
			md5 = ctx.finish().hex_encode()
		f.close()
	# Le code de disque Sony du nom (« SLES_525.41. ») gêne la reconnaissance.
	_ss_empreinte_prete.call_deferred(id, {"nom": AnalyseRoms.sans_code_disque(chemin.get_file()), "taille": taille, "md5": md5})


func _ss_empreinte_prete(id: String, empreinte: Dictionary) -> void:
	if _ss_empreintes_en_cours.has(id):
		WorkerThreadPool.wait_for_task_completion(_ss_empreintes_en_cours[id])
		_ss_empreintes_en_cours.erase(id)
	_ss_empreintes[id] = empreinte
	for i: int in _ss_postes.size():
		var c: Dictionary = _ss_postes[i]["courant"]
		if not c.is_empty() and c["id"] == id and c["attend_empreinte"]:
			_ss_demander(i)
	_ss_preparer_empreintes()


# --- Identification et médias, poste par poste ---

func _ss_demander(i: int) -> void:
	var c: Dictionary = _ss_postes[i]["courant"]
	if not _ss_actif or c.is_empty():
		return
	c["attend_empreinte"] = false
	var id: String = c["id"]
	var empreinte: Dictionary = _ss_empreintes.get(id, {})
	# Empreinte servie : inutile de la garder (le jeu peut changer d'ici la prochaine fois).
	_ss_empreintes.erase(id)
	var systeme: Variant = Plateformes.obtenir(c["console"]).get("id_screenscraper")
	if systeme == null:
		_ss_jeu_fini(i, tr("Console inconnue de ScreenScraper."))
		return
	var parametres: Dictionary = {"systemeid": int(systeme)}
	var memorise: Variant = Bibliotheque.jeu(id).get("screenscraper_id")
	if _ss_choix.has(id):
		parametres["gameid"] = _ss_choix[id]
	elif memorise != null and int(memorise) > 0:
		# Jeu déjà reconnu (ou choisi à la main) : on redemande la même fiche,
		# sans risquer qu'une autre soit trouvée par le nom du fichier.
		parametres["gameid"] = int(memorise)
	else:
		parametres["romtype"] = "rom"
		parametres["romnom"] = String(empreinte.get("nom", ""))
		if int(empreinte.get("taille", 0)) > 0:
			parametres["romtaille"] = int(empreinte["taille"])
		if not String(empreinte.get("md5", "")).is_empty():
			parametres["md5"] = empreinte["md5"]
	if (_ss_postes[i]["http"] as HTTPRequest).request(_ss_adresse("jeuInfos.php", parametres)) != OK:
		_ss_interrompre(tr("Connexion à ScreenScraper impossible."))


func _sur_reponse_ss(resultat: int, code: int, _entetes: PackedStringArray, corps: PackedByteArray, i: int) -> void:
	var poste: Dictionary = _ss_postes[i]
	var c: Dictionary = poste["courant"]
	if not _ss_actif or c.is_empty():
		return
	var id: String = c["id"]
	if resultat != HTTPRequest.RESULT_SUCCESS:
		_ss_interrompre(tr("Connexion à ScreenScraper impossible : vérifiez la connexion Internet."))
		return
	match code:
		200:
			var reponse: Dictionary = ScreenScraper.lire(corps)
			var q: Dictionary = ScreenScraper.quotas(reponse)
			if q["max"] > 0:
				var postes_avant: int = ss_postes()
				_ss_quotas = q
				# Le compte autorise plus de fils qu'on ne le croyait : d'autres postes démarrent.
				if ss_postes() > postes_avant:
					_ss_distribuer.call_deferred()
			var jeu: Variant = reponse.get("response", {}).get("jeu", null)
			if not jeu is Dictionary or (jeu as Dictionary).is_empty():
				_ss_introuvable(i)
				return
			_ss_preparer(i, ScreenScraper.analyser_jeu(jeu, Config.ss_elements))
		404:
			_ss_introuvable(i)
		429:
			# Trop de demandes à la fois : ce poste patiente, le jeu retourne en tête.
			_ss_file.push_front(id)
			poste["courant"] = {}
			poste["bloque"] = true
			get_tree().create_timer(PAUSE_TROP_DE_DEMANDES).timeout.connect(func() -> void:
				poste["bloque"] = false
				_ss_distribuer())
		401, 403, 423, 426, 430, 431:
			_ss_interrompre(ScreenScraper.message_erreur(code))
		_:
			Journal.erreur("ScreenScraper : code %d pour %s" % [code, id])
			_ss_jeu_fini(i, ScreenScraper.message_erreur(code))


func _ss_introuvable(i: int) -> void:
	_ss_postes[i]["courant"]["infos"] = {"ss_introuvable": true}
	_ss_jeu_fini(i, ScreenScraper.message_erreur(404))


# Infos reçues : on prépare les médias manquants (ceux déjà en cache sont gardés).
func _ss_preparer(i: int, analyse: Dictionary) -> void:
	var c: Dictionary = _ss_postes[i]["courant"]
	var infos: Dictionary = analyse["infos"]
	infos["ss_introuvable"] = false
	c["infos"] = infos
	var fiche: Dictionary = Bibliotheque.jeu(c["id"])
	var actuels: Dictionary = fiche["medias"] if fiche["medias"] is Dictionary else {}
	for m: Dictionary in analyse["medias"]:
		var cle: String = m["cle"]
		var existant: String = String(actuels.get(cle, ""))
		var forcee: bool = cle == "jaquette" and _ss_forcer_jaquette.has(c["id"])
		if not forcee and not existant.is_empty() and FileAccess.file_exists(Config.chemin_donnees(existant)):
			continue
		var dossier: String = "medias/%s/%s/" % [c["console"], m["dossier"]]
		if cle == "jaquette":
			# Réduite en WebP comme celles de l'Artbox ; l'original n'est qu'un passage.
			m["relatif"] = dossier + c["base"] + ".webp"
			m["telecharge"] = dossier + c["base"] + ".source." + m["format"]
		elif cle == "video" and m["format"] != "ogv" and not Config.chemin_ffmpeg().is_empty():
			# Convertie en .ogv pour être lue dans l'appli ; le .mp4 n'est qu'un passage.
			m["relatif"] = dossier + c["base"] + ".ogv"
			m["telecharge"] = dossier + c["base"] + "." + m["format"]
		else:
			m["relatif"] = dossier + c["base"] + "." + m["format"]
			m["telecharge"] = m["relatif"]
		if cle != "jaquette" and FileAccess.file_exists(Config.chemin_donnees(m["relatif"])):
			c["medias"][cle] = m["relatif"]
			continue
		c["a_telecharger"].append(m)
	_ss_forcer_jaquette.erase(c["id"])
	_ss_telecharger_suivant(i)


func _ss_telecharger_suivant(i: int) -> void:
	var c: Dictionary = _ss_postes[i]["courant"]
	if not _ss_actif or c.is_empty():
		return
	var restants: Array = c["a_telecharger"]
	if restants.is_empty():
		_ss_finaliser(i)
		return
	var m: Dictionary = restants[0]
	var cible: String = Config.chemin_donnees(m["telecharge"])
	DirAccess.make_dir_recursive_absolute(cible.get_base_dir())
	var http: HTTPRequest = _ss_postes[i]["http_media"]
	http.download_file = cible + ".part"
	if http.request(m["url"]) != OK:
		restants.pop_front()
		_ss_telecharger_suivant.call_deferred(i)


func _sur_media_ss(resultat: int, code: int, _entetes: PackedStringArray, _corps: PackedByteArray, i: int) -> void:
	var c: Dictionary = _ss_postes[i]["courant"]
	if not _ss_actif or c.is_empty() or (c["a_telecharger"] as Array).is_empty():
		return
	var m: Dictionary = (c["a_telecharger"] as Array).pop_front()
	var cible: String = Config.chemin_donnees(m["telecharge"])
	var partiel: String = cible + ".part"
	# Un média absent est parfois renvoyé comme un court texte (« NOMEDIA ») : écarté.
	var taille: int = 0
	if FileAccess.file_exists(partiel):
		var f := FileAccess.open(partiel, FileAccess.READ)
		if f != null:
			taille = f.get_length()
			f.close()
	if resultat == HTTPRequest.RESULT_SUCCESS and code == 200 and taille > 512:
		if FileAccess.file_exists(cible):
			DirAccess.remove_absolute(cible)
		DirAccess.rename_absolute(partiel, cible)
		if m["cle"] == "jaquette":
			c["jaquette_source"] = m
		elif m["telecharge"] != m["relatif"]:
			c["video_source"] = m
		else:
			c["medias"][m["cle"]] = m["relatif"]
	else:
		if FileAccess.file_exists(partiel):
			DirAccess.remove_absolute(partiel)
		Journal.erreur("ScreenScraper : média %s non téléchargé (code %d)" % [m["cle"], code])
	_ss_telecharger_suivant(i)


# Tout est téléchargé : le poste est libéré pour le jeu suivant, et la
# réduction de la jaquette et la conversion de la vidéo continuent en fond.
func _ss_finaliser(i: int) -> void:
	var c: Dictionary = _ss_postes[i]["courant"]
	var jaquette: Dictionary = c.get("jaquette_source", {})
	var video: Dictionary = c.get("video_source", {})
	if jaquette.is_empty() and video.is_empty():
		_ss_jeu_fini(i, "")
		return
	_ss_postes[i]["courant"] = {}
	_ss_numero_finition += 1
	var numero: int = _ss_numero_finition
	var ffmpeg: String = Config.chemin_ffmpeg()
	_ss_finitions[numero] = {"jeu": c, "tache": WorkerThreadPool.add_task(func() -> void:
		var resultat: Dictionary = {}
		if not jaquette.is_empty():
			var source: String = Config.chemin_donnees(jaquette["telecharge"])
			var ratio: float = _reduire(source, Config.chemin_donnees(jaquette["relatif"]))
			DirAccess.remove_absolute(source)
			if ratio > 0.0:
				resultat["jaquette"] = jaquette["relatif"]
				resultat["ratio"] = snappedf(ratio, 0.001)
		if not video.is_empty():
			# Si la conversion échoue, on garde le .mp4 : il s'ouvrira dans le lecteur du système.
			var mp4: String = Config.chemin_donnees(video["telecharge"])
			if convertir_en_ogv(ffmpeg, mp4, Config.chemin_donnees(video["relatif"])):
				DirAccess.remove_absolute(mp4)
				resultat["video"] = video["relatif"]
			else:
				resultat["video"] = video["telecharge"]
		_ss_finition_terminee.call_deferred(numero, resultat)
	, false, "Médias ScreenScraper")}
	_ss_sauver_file()
	_ss_distribuer()


func _ss_finition_terminee(numero: int, resultat: Dictionary) -> void:
	var finition: Dictionary = _ss_finitions.get(numero, {})
	if finition.is_empty():
		return
	WorkerThreadPool.wait_for_task_completion(finition["tache"])
	_ss_finitions.erase(numero)
	var c: Dictionary = finition["jeu"]
	if resultat.has("jaquette"):
		_oublier_texture(Config.chemin_donnees(resultat["jaquette"]))
	(c["medias"] as Dictionary).merge(resultat, true)
	_ss_enregistrer(c, "")
	_ss_distribuer()


# Fin d'un jeu sur un poste : résultat enregistré, poste libre, jeu suivant.
func _ss_jeu_fini(i: int, erreur: String) -> void:
	var c: Dictionary = _ss_postes[i]["courant"]
	_ss_postes[i]["courant"] = {}
	_ss_enregistrer(c, erreur)
	_ss_distribuer()


func _ss_enregistrer(c: Dictionary, erreur: String) -> void:
	var id: String = c["id"]
	var isole: bool = _ss_isoles.has(id)
	_ss_isoles.erase(id)
	_ss_choix.erase(id)
	Bibliotheque.definir_infos(id, c["infos"], c["medias"], isole)
	_ss_fait += 1
	if erreur.is_empty() and _ss_completes_attendus.has(id):
		_noter_complete(id, String(_ss_completes_attendus[id]))
	_ss_completes_attendus.erase(id)
	if erreur.is_empty():
		_ss_reconnus += 1
	else:
		_noter_erreur(id, erreur)
	_ss_sauver_file()
	ss_jeu_traite.emit(id, erreur)
	ss_progression.emit(_ss_fait, _ss_total, "")
	if not isole and _ss_fait % ANNONCE_TOUS_LES == 0:
		Bibliotheque.annoncer_changement()
	# Marge d'une demande par poste : les autres postes ont peut-être déjà la leur en route.
	if _ss_actif and _ss_quotas.get("max", 0) > 0 and _ss_quotas["faites"] + ss_postes() >= _ss_quotas["max"]:
		_ss_interrompre(ScreenScraper.message_erreur(430))


func _noter_erreur(id: String, erreur: String) -> void:
	for ancienne: Dictionary in _ss_erreurs:
		if ancienne["id"] == id:
			_ss_erreurs.erase(ancienne)
			break
	_ss_erreurs.push_front({"id": id, "titre": String(Bibliotheque.jeu(id).get("titre", id)), "erreur": erreur})
	if _ss_erreurs.size() > ERREURS_MAX:
		_ss_erreurs.resize(ERREURS_MAX)


# Arrêt sans perdre la file : les jeux en cours y retournent, en tête. Les
# finitions déjà lancées se terminent et s'enregistrent normalement.
func _ss_interrompre(message: String) -> void:
	for poste: Dictionary in _ss_postes:
		(poste["http"] as HTTPRequest).cancel_request()
		(poste["http_media"] as HTTPRequest).cancel_request()
		var c: Dictionary = poste["courant"]
		poste["courant"] = {}
		if c.is_empty():
			continue
		_ss_file.push_front(c["id"])
		if _ss_isoles.has(c["id"]):
			ss_jeu_traite.emit(c["id"], message)
	_ss_finir(message)


func _ss_finir(message: String) -> void:
	if not _ss_actif:
		return
	_ss_actif = false
	_ss_sauver_file()
	Bibliotheque.annoncer_changement()
	Journal.info("ScreenScraper : %s" % message)
	ss_termine.emit(message)


func _sur_recherche_ss(resultat: int, code: int, _entetes: PackedStringArray, corps: PackedByteArray) -> void:
	var id: String = String(_ss_http_recherche.get_meta("id", ""))
	if resultat != HTTPRequest.RESULT_SUCCESS:
		ss_recherche_terminee.emit(id, [], tr("Connexion à ScreenScraper impossible : vérifiez la connexion Internet."))
	elif code != 200:
		ss_recherche_terminee.emit(id, [], ScreenScraper.message_erreur(code))
	else:
		ss_recherche_terminee.emit(id, ScreenScraper.analyser_recherche(ScreenScraper.lire(corps)), "")


# --- Choix de la jaquette parmi celles de ScreenScraper ---
# Une demande jeuInfos (fiche déjà identifiée) liste toutes les boîtes, par
# région ; les aperçus passent par apercu_ss. Les adresses contiennent les
# identifiants : elles restent en mémoire, jamais écrites sur disque.

## Demande la liste des jaquettes d'un jeu déjà reconnu ; réponse par ss_jaquettes_recues.
func ss_lister_jaquettes(id: String) -> String:
	var erreur: String = ss_pret()
	if not erreur.is_empty():
		return erreur
	var fiche: Dictionary = Bibliotheque.jeu(id)
	var gameid: int = int(fiche.get("screenscraper_id", 0)) if fiche.get("screenscraper_id") != null else 0
	if gameid <= 0:
		return tr("Ce jeu n'est pas encore reconnu : cherchez-le d'abord sur ScreenScraper.")
	var parametres: Dictionary = {"gameid": gameid}
	var systeme: Variant = Plateformes.obtenir(Bibliotheque.console_de(id)).get("id_screenscraper")
	if systeme != null:
		parametres["systemeid"] = int(systeme)
	_ss_http_jaquettes.cancel_request()
	_ss_http_jaquettes.set_meta("id", id)
	if _ss_http_jaquettes.request(_ss_adresse("jeuInfos.php", parametres)) != OK:
		return tr("Connexion à ScreenScraper impossible.")
	return ""


func _sur_jaquettes_ss(resultat: int, code: int, _entetes: PackedStringArray, corps: PackedByteArray) -> void:
	var id: String = String(_ss_http_jaquettes.get_meta("id", ""))
	if resultat != HTTPRequest.RESULT_SUCCESS:
		ss_jaquettes_recues.emit(id, [], tr("Connexion à ScreenScraper impossible : vérifiez la connexion Internet."))
		return
	if code != 200:
		ss_jaquettes_recues.emit(id, [], ScreenScraper.message_erreur(code))
		return
	var reponse: Dictionary = ScreenScraper.lire(corps)
	var q: Dictionary = ScreenScraper.quotas(reponse)
	if q["max"] > 0:
		_ss_quotas = q
	var jeu: Variant = reponse.get("response", {}).get("jeu", null)
	var liste: Array[Dictionary] = ScreenScraper.jaquettes(jeu) if jeu is Dictionary else ([] as Array[Dictionary])
	ss_jaquettes_recues.emit(id, liste, "" if not liste.is_empty() else tr("ScreenScraper ne propose aucune jaquette pour ce jeu."))


## Télécharge la jaquette choisie et en fait celle du jeu ; fin par medias_modifies.
func ss_choisir_jaquette(id: String, jaquette: Dictionary) -> String:
	var fiche: Dictionary = Bibliotheque.jeu(id)
	if not _media_possible(id, fiche):
		return tr("Choisissez d'abord un dossier de données.")
	var url: String = String(jaquette.get("url", ""))
	if url.is_empty():
		return tr("Adresse de la jaquette inconnue.")
	var cible: String = Config.chemin_donnees("cache/jaquette_choisie.img")
	DirAccess.make_dir_recursive_absolute(cible.get_base_dir())
	_ss_http_jaquette.cancel_request()
	_ss_http_jaquette.set_meta("id", id)
	_ss_http_jaquette.download_file = cible
	if _ss_http_jaquette.request(url) != OK:
		return tr("Connexion à ScreenScraper impossible.")
	return ""


func _sur_jaquette_ss(resultat: int, code: int, _entetes: PackedStringArray, _corps: PackedByteArray) -> void:
	var id: String = String(_ss_http_jaquette.get_meta("id", ""))
	var source: String = _ss_http_jaquette.download_file
	if resultat != HTTPRequest.RESULT_SUCCESS or code != 200 or _lire_image(source) == null:
		DirAccess.remove_absolute(source)
		var erreur: String = ScreenScraper.message_erreur(code) if resultat == HTTPRequest.RESULT_SUCCESS and code != 200 \
			else tr("Jaquette non téléchargée : vérifiez la connexion Internet.")
		medias_modifies.emit(id, erreur)
		return
	var fiche: Dictionary = Bibliotheque.jeu(id)
	if fiche.is_empty():
		return
	var relatif: String = "medias/%s/jaquettes/%s.webp" % [Bibliotheque.console_de(id), _base_media(fiche)]
	_en_fond(func() -> Dictionary:
		var ratio: float = _reduire(source, Config.chemin_donnees(relatif))
		DirAccess.remove_absolute(source)
		if ratio <= 0.0:
			return {"erreur": tr("Jaquette illisible.")}
		return {"medias": {"jaquette": relatif, "ratio": snappedf(ratio, 0.001)}, "oublier": [Config.chemin_donnees(relatif)]}
	, id)


# --- Conversion des vidéos en .ogv (Theora + Vorbis) ---
# Godot ne lit que ce format sans module ; ffmpeg fait la conversion.

## Hauteur maximale des vidéos converties : assez pour la fiche, légère pour le Pi.
const HAUTEUR_VIDEO: int = 540

signal conversion_progression(fait: int, total: int)
signal conversion_terminee(converties: int, total: int)

var _tache_conversion: int = -1
var _conversion_en_cours: bool = false


## Convertit une vidéo (bloquant : à appeler hors du fil principal). Vrai si réussi.
static func convertir_en_ogv(ffmpeg: String, source: String, cible: String) -> bool:
	if ffmpeg.is_empty() or not FileAccess.file_exists(source):
		return false
	DirAccess.make_dir_recursive_absolute(cible.get_base_dir())
	var temporaire: String = cible + ".tmp.ogv"
	var sortie: Array = []
	var code: int = OS.execute(ffmpeg, [
		"-y", "-loglevel", "error", "-i", source,
		"-vf", "scale=-2:'min(%d,ih)'" % HAUTEUR_VIDEO,
		"-c:v", "libtheora", "-q:v", "7",
		"-c:a", "libvorbis", "-q:a", "4",
		temporaire,
	], sortie, true)
	if code != 0 or not FileAccess.file_exists(temporaire):
		if FileAccess.file_exists(temporaire):
			DirAccess.remove_absolute(temporaire)
		return false
	if FileAccess.file_exists(cible):
		DirAccess.remove_absolute(cible)
	return DirAccess.rename_absolute(temporaire, cible) == OK


func conversion_en_cours() -> bool:
	return _conversion_en_cours


## Nombre de jeux dont la vidéo n'est pas encore en .ogv.
func videos_a_convertir() -> int:
	return _travaux_conversion().size()


## Convertit toutes les vidéos de la collection qui ne sont pas en .ogv.
## Renvoie une erreur ou "".
func convertir_videos() -> String:
	if _conversion_en_cours:
		return tr("Conversion déjà en cours.")
	var ffmpeg: String = Config.chemin_ffmpeg()
	if ffmpeg.is_empty():
		return tr("Indiquez d'abord le programme ffmpeg.")
	var travaux: Array[Dictionary] = _travaux_conversion()
	if travaux.is_empty():
		return tr("Toutes les vidéos sont déjà au format .ogv.")
	_conversion_en_cours = true
	Journal.info("Conversion de %d vidéos en .ogv" % travaux.size())
	_tache_conversion = WorkerThreadPool.add_task(func() -> void:
		var resultats: Dictionary = {}
		for i: int in travaux.size():
			# Pas de conversion pendant une partie : le processeur est pour le jeu.
			while Lanceur.en_cours():
				OS.delay_msec(2000)
			var t: Dictionary = travaux[i]
			if convertir_en_ogv(ffmpeg, Config.chemin_donnees(t["source"]), Config.chemin_donnees(t["cible"])):
				# Seules nos propres copies sont effacées (jamais un fichier de l'utilisateur).
				if String(t["source"]).begins_with("medias/"):
					DirAccess.remove_absolute(Config.chemin_donnees(t["source"]))
				resultats[t["id"]] = {"video": t["cible"]}
				for autre: String in t.get("autres", []):
					resultats[autre] = {"video": t["cible"]}
			conversion_progression.emit.call_deferred(i + 1, travaux.size())
		_conversion_finie.call_deferred(resultats, travaux.size())
	, false, "Conversion des vidéos")
	return ""


func _travaux_conversion() -> Array[Dictionary]:
	var travaux: Array[Dictionary] = []
	var reparations: Dictionary = {}
	for console: String in Bibliotheque.consoles():
		for fiche: Dictionary in Bibliotheque.jeux(console):
			var video: String = String(fiche["medias"].get("video", "")) if fiche["medias"] is Dictionary else ""
			if video.is_empty() or video.get_extension().to_lower() == "ogv":
				continue
			var cible: String = video.get_basename() + ".ogv"
			# Déjà converti (autre fiche du même jeu, par exemple un doublon) : on pointe sur l'.ogv.
			if FileAccess.file_exists(Config.chemin_donnees(cible)):
				reparations[fiche["id"]] = {"video": cible}
				continue
			if FileAccess.file_exists(Config.chemin_donnees(video)):
				travaux.append({"id": fiche["id"], "source": video, "cible": cible})
	if not reparations.is_empty():
		Bibliotheque.definir_medias(reparations)
	# Plusieurs fiches pour une même vidéo : une seule conversion, puis toutes à jour.
	var par_source: Dictionary = {}
	var uniques: Array[Dictionary] = []
	for t: Dictionary in travaux:
		if par_source.has(t["source"]):
			(par_source[t["source"]] as Dictionary)["autres"].append(t["id"])
		else:
			t["autres"] = []
			par_source[t["source"]] = t
			uniques.append(t)
	return uniques


func _conversion_finie(resultats: Dictionary, total: int) -> void:
	WorkerThreadPool.wait_for_task_completion(_tache_conversion)
	_conversion_en_cours = false
	Bibliotheque.definir_medias(resultats)
	Journal.info("Conversion terminée : %d vidéos sur %d" % [resultats.size(), total])
	conversion_terminee.emit(resultats.size(), total)


# --- Aperçus des jaquettes pour le choix manuel ---
# Petites images (160 px de large) téléchargées une à une et gardées dans
# <données>/cache/apercus_ss/ : rouvrir la liste ne les redemande pas.

const LARGEUR_APERCU: int = 160

var _ss_http_apercu: HTTPRequest
var _apercus_file: Array[Dictionary] = []
var _apercu_courant: Dictionary = {}


## Fournit à « rappel » l'aperçu d'une image ScreenScraper (Texture2D ou null).
## « cle » nomme l'aperçu en cache : l'identifiant du jeu, ou la clé d'une jaquette.
func apercu_ss(cle: String, url: String, rappel: Callable) -> void:
	if url.is_empty() or cle.is_empty() or cle == "0" or Config.mode_demo or Config.dossier_donnees.is_empty():
		rappel.call(null)
		return
	var cible: String = Config.chemin_donnees("cache/apercus_ss/%s.img" % cle.validate_filename())
	if FileAccess.file_exists(cible):
		texture_fichier(cible, 0, rappel)
		return
	for attente: Dictionary in _apercus_file + ([_apercu_courant] if not _apercu_courant.is_empty() else []):
		if attente["cible"] == cible:
			(attente["rappels"] as Array).append(rappel)
			return
	var adresse: String = url + ("&" if url.contains("?") else "?") + "maxwidth=%d" % LARGEUR_APERCU
	_apercus_file.append({"url": adresse, "cible": cible, "rappels": [rappel]})
	if _apercu_courant.is_empty():
		_apercu_suivant()


## Oublie les aperçus en attente (liste de choix fermée).
func annuler_apercus() -> void:
	_apercus_file.clear()


func _apercu_suivant() -> void:
	_apercu_courant = {}
	if _apercus_file.is_empty():
		return
	_apercu_courant = _apercus_file.pop_front()
	DirAccess.make_dir_recursive_absolute(String(_apercu_courant["cible"]).get_base_dir())
	_ss_http_apercu.download_file = String(_apercu_courant["cible"]) + ".part"
	if _ss_http_apercu.request(_apercu_courant["url"]) != OK:
		_apercu_fini(false)


func _sur_apercu_ss(resultat: int, code: int, _entetes: PackedStringArray, _corps: PackedByteArray) -> void:
	_apercu_fini(resultat == HTTPRequest.RESULT_SUCCESS and code == 200)


func _apercu_fini(reussi: bool) -> void:
	if _apercu_courant.is_empty():
		return
	var cible: String = _apercu_courant["cible"]
	var partiel: String = cible + ".part"
	var rappels: Array = _apercu_courant["rappels"]
	# Un média absent revient parfois comme un court texte : écarté.
	if reussi and FileAccess.file_exists(partiel) and _lire_image(partiel) != null:
		DirAccess.rename_absolute(partiel, cible)
		for rappel: Callable in rappels:
			texture_fichier(cible, 0, rappel)
	else:
		if FileAccess.file_exists(partiel):
			DirAccess.remove_absolute(partiel)
		for rappel: Callable in rappels:
			if rappel.is_valid():
				rappel.call(null)
	_apercu_suivant()


const DELAI_CONVERSION_AUTO_S: float = 15.0


## Conversion silencieuse : seulement si ffmpeg est connu et qu'il reste des vidéos.
func convertir_videos_auto() -> void:
	if _conversion_en_cours or Config.mode_demo or Config.chemin_ffmpeg().is_empty() or videos_a_convertir() == 0:
		return
	convertir_videos()


## Image en cache, replacée en fin de file : les plus anciennes non revues partent d'abord.
func _toucher(cle: String) -> Texture2D:
	var tex: Texture2D = _textures[cle]
	_textures.erase(cle)
	_textures[cle] = tex
	return tex


# --- Compléter les médias manquants ---
# Pour les jeux déjà reconnus : la fiche ScreenScraper mémorisée est redemandée
# et seuls les médias absents sont téléchargés (_ss_preparer garde les autres).
# Un jeu déjà complété avec les mêmes éléments n'est pas redemandé : ScreenScraper
# n'a peut-être tout simplement pas ce média.

const FICHIER_COMPLETES: String = "cache/ss_completes.json"

## Jeu -> éléments demandés lors de sa dernière complétion.
var _ss_completes_attendus: Dictionary = {}


func _signature_elements() -> String:
	var cles: PackedStringArray = []
	for m: Dictionary in ScreenScraper.MEDIAS:
		if Config.ss_element(m["cle"]):
			cles.append(m["cle"])
	return ",".join(cles)


## Médias activés qui manquent à cette fiche.
func medias_manquants(fiche: Dictionary) -> PackedStringArray:
	var manquants: PackedStringArray = []
	var medias: Dictionary = fiche["medias"] if fiche["medias"] is Dictionary else {}
	for m: Dictionary in ScreenScraper.MEDIAS:
		var cle: String = m["cle"]
		if not Config.ss_element(cle):
			continue
		var relatif: String = String(medias.get(cle, ""))
		if relatif.is_empty() or not FileAccess.file_exists(Config.chemin_donnees(relatif)):
			manquants.append(cle)
	return manquants


func ss_completer_medias(consoles: PackedStringArray = []) -> String:
	var erreur: String = ss_pret()
	if not erreur.is_empty():
		return erreur
	var faits: Variant = Fichiers.lire_json(Config.chemin_donnees(FICHIER_COMPLETES))
	var deja: Dictionary = faits if faits is Dictionary else {}
	var signature: String = _signature_elements()
	var en_cours: Array[String] = _ss_jeux_en_cours()
	var ajoutes: int = 0
	for c: String in Bibliotheque.consoles():
		if not consoles.is_empty() and not consoles.has(c):
			continue
		for fiche: Dictionary in Bibliotheque.jeux(c):
			var id: String = fiche["id"]
			if fiche.get("screenscraper_id") == null or bool(fiche.get("ss_exclu", false)):
				continue
			if medias_manquants(fiche).is_empty() or String(deja.get(id, "")) == signature:
				continue
			if not id in _ss_file and not id in en_cours:
				_ss_file.append(id)
				_ss_completes_attendus[id] = signature
				ajoutes += 1
	if ajoutes == 0:
		return tr("Aucun média ne manque aux jeux déjà reconnus.")
	Journal.info("ScreenScraper : %d jeux à compléter" % ajoutes)
	_ss_demarrer()
	return ""


func _noter_complete(id: String, signature: String) -> void:
	var chemin: String = Config.chemin_donnees(FICHIER_COMPLETES)
	var faits: Variant = Fichiers.lire_json(chemin)
	var deja: Dictionary = faits if faits is Dictionary else {}
	deja[id] = signature
	DirAccess.make_dir_recursive_absolute(chemin.get_base_dir())
	Fichiers.ecrire_json(chemin, deja)
