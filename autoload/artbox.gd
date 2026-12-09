extends Node
## Artbox : dossier de jaquettes locales rangées par console (<console>/covers/,
## <console>/manuals/). Import des faces avant comme jaquettes, et liste des
## autres images d'un jeu (dos, tranche, disque, pages du manuel).
# L'Artbox n'est jamais modifié : on en tire des copies réduites, rangées dans
# <données>/medias/<console>/jaquettes/.

signal import_progression(fait: int, total: int)
signal import_termine(trouvees: int, total: int)

## Dos, tranche, disque… : seules les faces avant servent de jaquette.
const SUFFIXES_ANNEXES: Array[String] = ["-back", "-backmade", "-disc", "-spine", "-spinemade"]
const EXTENSIONS_IMAGES: Array[String] = ["png", "jpg", "jpeg", "webp"]
const LEGENDES_ANNEXES: Dictionary = {
	"face": "Jaquette", "-back": "Dos de la boîte", "-backmade": "Dos de la boîte",
	"-spine": "Tranche", "-spinemade": "Tranche", "-disc": "Disque", "manual": "Manuel",
}

var _tache_import: int = -1
var _import_en_cours: bool = false
var _reussites: Array = []
var _faites: int = 0
var _verrou := Mutex.new()
var _annexes: Dictionary = {}


func _ready() -> void:
	# Nouveaux jeux trouvés : on leur cherche une jaquette dans la foulée.
	Bibliotheque.scan_termine.connect(func(_j: int, _c: int) -> void: importer())


func import_en_cours() -> bool:
	return _import_en_cours


## Dossier « Artbox » voisin d'un dossier de ROMs, proposé à l'utilisateur.
func detecte() -> String:
	for roms: String in Config.dossiers_roms:
		var candidat: String = roms.get_base_dir().path_join("Artbox")
		if DirAccess.dir_exists_absolute(candidat):
			return candidat
	return ""


## Cherche une jaquette dans l'Artbox pour chaque jeu qui n'en a pas encore.
## Faux si rien n'est à faire ou si un import tourne déjà.
func importer() -> bool:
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


func _reduire_un(i: int, a_reduire: Array[Dictionary]) -> void:
	var ratio: float = Scraper.reduire(a_reduire[i]["source"], a_reduire[i]["cible"])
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


func _import_fini(resultats: Dictionary, total: int) -> void:
	WorkerThreadPool.wait_for_task_completion(_tache_import)
	_import_en_cours = false
	# Une jaquette réimportée remplace l'ancienne image gardée en mémoire.
	for id: String in resultats:
		Scraper.oublier_texture(Config.chemin_donnees(resultats[id]["jaquette"]))
	Bibliotheque.definir_medias(resultats)
	Journal.info("Import des jaquettes terminé : %d trouvées sur %d" % [resultats.size(), total])
	import_termine.emit(resultats.size(), total)


# --- Annexes : dos, tranche, disque, pages du manuel ---

## Images de l'Artbox liées à un jeu : [{chemin, legende}], dans l'ordre face,
## dos, tranche, disque puis pages du manuel. Lecture seule.
func annexes(fiche: Dictionary) -> Array[Dictionary]:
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
