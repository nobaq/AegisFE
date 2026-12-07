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
const CACHE_MAX: int = 400

var _tache_import: int = -1
var _import_en_cours: bool = false
var _textures: Dictionary = {}
var _attentes: Dictionary = {}
var _taches_images: Dictionary = {}


func _ready() -> void:
	# Nouveaux jeux trouvés : on leur cherche une jaquette dans la foulée.
	Bibliotheque.scan_termine.connect(func(_j: int, _c: int) -> void: importer_artbox())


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
		rappel.call(_textures[cle])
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
		while _textures.size() > CACHE_MAX:
			_textures.erase(_textures.keys()[0])
	for rappel: Callable in _attentes.get(cle, []):
		if rappel.is_valid():
			rappel.call(tex)
	_attentes.erase(cle)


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
	_en_fond(func() -> Dictionary:
		var cible: String = Config.chemin_donnees(relatif)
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
