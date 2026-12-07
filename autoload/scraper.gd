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
	_faites = 0
	var groupe: int = WorkerThreadPool.add_group_task(_reduire_un.bind(a_reduire), a_reduire.size(), -1, false, "Réduction des jaquettes")
	WorkerThreadPool.wait_for_group_task_completion(groupe)
	var resultats: Dictionary = {}
	for i: int in a_reduire.size():
		if _reussites[i]:
			resultats[a_reduire[i]["id"]] = {"jaquette": a_reduire[i]["relatif"]}
	_import_fini.call_deferred(resultats, travaux.size())


var _reussites: Array = []
var _faites: int = 0
var _verrou := Mutex.new()


func _reduire_un(i: int, a_reduire: Array[Dictionary]) -> void:
	var ok: bool = _reduire(a_reduire[i]["source"], a_reduire[i]["cible"])
	_verrou.lock()
	_reussites[i] = ok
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


func _reduire(source: String, cible: String) -> bool:
	var image: Image = _lire_image(source)
	if image == null:
		return false
	if image.get_height() > HAUTEUR_JAQUETTE:
		var largeur: int = maxi(1, roundi(image.get_width() * float(HAUTEUR_JAQUETTE) / image.get_height()))
		image.resize(largeur, HAUTEUR_JAQUETTE, Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute(cible.get_base_dir())
	return image.save_webp(cible, true, QUALITE_JAQUETTE) == OK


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
		_textures.erase(Config.chemin_donnees(resultats[id]["jaquette"]))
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
	var chemin: String = Config.chemin_donnees(relatif)
	if _textures.has(chemin):
		rappel.call(_textures[chemin])
		return
	if _attentes.has(chemin):
		_attentes[chemin].append(rappel)
		return
	_attentes[chemin] = [rappel]
	_taches_images[chemin] = WorkerThreadPool.add_task(_charger_en_fond.bind(chemin), false, "Image")


func _charger_en_fond(chemin: String) -> void:
	var image: Image = Image.load_from_file(chemin) if FileAccess.file_exists(chemin) else null
	_image_chargee.call_deferred(chemin, image)


func _image_chargee(chemin: String, image: Image) -> void:
	WorkerThreadPool.wait_for_task_completion(_taches_images[chemin])
	_taches_images.erase(chemin)
	var tex: Texture2D = ImageTexture.create_from_image(image) if image != null and not image.is_empty() else null
	if tex != null:
		_textures[chemin] = tex
		while _textures.size() > CACHE_MAX:
			_textures.erase(_textures.keys()[0])
	for rappel: Callable in _attentes.get(chemin, []):
		if rappel.is_valid():
			rappel.call(tex)
	_attentes.erase(chemin)
