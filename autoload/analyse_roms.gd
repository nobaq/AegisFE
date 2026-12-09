class_name AnalyseRoms
extends RefCounted
## Analyse des dossiers de ROMs, en lecture seule : on ne modifie,
## ne déplace ni ne renomme jamais rien. Utilisée par Bibliotheque
## depuis un fil secondaire (pas d'accès à l'arbre de scènes).

# Assez pour « console/Jeu/disques », sans descendre dans des arborescences sans fin.
const PROFONDEUR_MAX: int = 3

# Sous-dossiers qui ne contiennent jamais de jeux : médias d'autres frontends,
# fichiers d'émulateurs installés à côté des ROMs (MAME, RetroArch…).
const DOSSIERS_IGNORES: Array = [
	"media", "images", "videos", "manuals", "snap", "snaps", "screenshots", "covers",
	"boxart", "wheel", "marquees", "fanart", "titles", "downloaded_media", "thumbnails",
	"plugins", "hlsl", "bgfx", "artwork", "docs", "language", "hash", "ctrlr", "ini",
	"samples", "cheats", "cheat", "cfg", "nvram", "saves", "savestates", "states",
	"shaders", "cores", "bios", "system", "save", "memcards",
]

# Une image de disque (.cue, .ccd…) possède les pistes de même nom à côté d'elle,
# même quand elle les référence sous un autre nom.
const DESCRIPTEURS: Array = ["cue", "ccd", "gdi", "toc"]
const PISTES: Array = ["bin", "img", "sub", "sbi", "raw", "iso"]

const ACCENTS: Dictionary = {
	"à": "a", "â": "a", "ä": "a", "á": "a", "ã": "a", "å": "a",
	"é": "e", "è": "e", "ê": "e", "ë": "e",
	"î": "i", "ï": "i", "í": "i", "ì": "i",
	"ô": "o", "ö": "o", "ó": "o", "ò": "o", "õ": "o", "ø": "o",
	"û": "u", "ü": "u", "ú": "u", "ù": "u",
	"ç": "c", "ñ": "n", "ÿ": "y", "ō": "o", "ū": "u",
	"œ": "oe", "æ": "ae", "ß": "ss",
}

var _re_etiquettes := RegEx.create_from_string("\\s*[\\(\\[][^\\)\\]]*[\\)\\]]")
var _re_espaces := RegEx.create_from_string("\\s+")
# « (Disc 1) », « [CD2] », « Disque 1 sur 2 », ou un dossier « CD1 ».
var _re_disque := RegEx.create_from_string("(?i)(?<![a-z0-9])(?:[\\(\\[]\\s*)?(?:disc|disque|disk|cd)\\s*_?\\d+(?:\\s*(?:of|sur|/)\\s*\\d+)?(?:\\s*[\\)\\]])?(?![a-z0-9])")
# Étiquettes de version et de format collées au nom (« v1.0 », « NTSC », « NSP »).
var _re_version := RegEx.create_from_string("(?i)(?<![a-z0-9])(?:v\\d+(?:\\.\\d+)+|ntsc|pal|nsp|xci|nsz|xcz)(?![a-z0-9])")
var _re_autour_barre := RegEx.create_from_string("\\s*/+\\s*")
var _re_avant_point := RegEx.create_from_string("\\s+(?=\\.[^./]+$)")
var _re_article := RegEx.create_from_string("^(.+?), (The|A|An|Le|La|Les|L'|Un|Une|Der|Die|Das|El|Il)((?:\\s+-\\s+|\\s*:\\s*).*)?$")
var _re_cue := RegEx.create_from_string("(?im)^\\s*FILE\\s+(?:\"([^\"]+)\"|(\\S+))")
var _re_gdi := RegEx.create_from_string("(?m)^\\s*\\d+\\s+\\d+\\s+\\d+\\s+\\d+\\s+(?:\"([^\"]+)\"|(\\S+))")


## Analyse toutes les racines. « anciennes » (id -> fiche) permet de conserver
## favoris, temps de jeu et titres déjà connus. « progression » reçoit
## (fait, total, console) ; elle peut être un Callable vide.
func analyser(racines: PackedStringArray, anciennes: Dictionary, progression: Callable) -> Dictionary:
	var taches: Array = []
	var ignores: PackedStringArray = []
	for racine: String in racines:
		if not DirAccess.dir_exists_absolute(racine):
			ignores.append("%s (introuvable)" % racine)
			continue
		for nom: String in DirAccess.get_directories_at(racine):
			var id: String = Plateformes.id_pour_dossier(nom)
			if id.is_empty():
				if not nom.begins_with("."):
					ignores.append(racine.path_join(nom))
			else:
				taches.append([id, racine.path_join(nom)])

	# Consoles analysées en parallèle (4 à la fois) : sur Android et les cartes SD,
	# l'attente des dossiers domine, pas le calcul.
	var resultats: Array = []
	resultats.resize(taches.size())
	var faits: Array = [0]
	var verrou := Mutex.new()
	var une := func(i: int) -> void:
		var id: String = taches[i][0]
		var dossier: String = taches[i][1]
		var fiches: Array = []
		for entree: Dictionary in analyser_console(id, dossier):
			fiches.append(_fiche(id, dossier, entree, anciennes))
		resultats[i] = fiches
		verrou.lock()
		faits[0] += 1
		var n: int = faits[0]
		verrou.unlock()
		if progression.is_valid():
			progression.call(n, taches.size(), id)
	if not taches.is_empty():
		var groupe: int = WorkerThreadPool.add_group_task(une, taches.size(), mini(4, taches.size()), true, "Scan des consoles")
		WorkerThreadPool.wait_for_group_task_completion(groupe)
	var consoles: Dictionary = {}
	for i: int in taches.size():
		var id: String = taches[i][0]
		var liste: Array = consoles.get(id, [])
		liste.append_array(resultats[i])
		consoles[id] = liste
	if progression.is_valid():
		progression.call(taches.size(), taches.size(), "")
	return {"consoles": consoles, "ignores": ignores}


## Jeux d'un dossier de console : [{fichier, disques, titre}], chemins relatifs au dossier.
func analyser_console(id: String, dossier: String) -> Array[Dictionary]:
	var extensions: Dictionary = {"m3u": true}
	for ext: String in Plateformes.extensions(id):
		extensions[ext.to_lower()] = true
	var fichiers: Array[String] = []
	_lister(dossier, "", 0, extensions, fichiers)
	fichiers = sans_complements_switch(fichiers)

	# Fichiers référencés par un .m3u, .cue ou .gdi : ce sont des morceaux
	# d'un jeu, pas des jeux à part (les .bin d'un .cue, les disques d'un .m3u).
	var consommes: Dictionary = {}
	var listes_m3u: Dictionary = {}
	for f: String in fichiers:
		var ext: String = f.get_extension().to_lower()
		var references: Array[String] = []
		match ext:
			"m3u":
				references = _lire_m3u(dossier, f)
				listes_m3u[f] = references
			"cue":
				references = _lire_references(dossier, f, _re_cue)
			"gdi":
				references = _lire_references(dossier, f, _re_gdi)
		for r: String in references:
			consommes[r.to_lower()] = true

	# Pistes qui portent le nom de leur descripteur (« Jeu.cue » + « Jeu.bin »).
	var par_nom: Dictionary = {}
	for f: String in fichiers:
		var base: String = f.get_basename().to_lower()
		if not par_nom.has(base):
			par_nom[base] = []
		par_nom[base].append(f)
	for f: String in fichiers:
		if DESCRIPTEURS.has(f.get_extension().to_lower()):
			for voisin: String in par_nom[f.get_basename().to_lower()]:
				if PISTES.has(voisin.get_extension().to_lower()):
					consommes[voisin.to_lower()] = true

	var entrees: Array[Dictionary] = []
	for f: String in listes_m3u:
		if not consommes.has(f.to_lower()):
			entrees.append({"fichier": f, "disques": listes_m3u[f], "titre": titre_depuis_fichier(f)})

	# Disques sans .m3u : « Jeu (Disc 1) », « Jeu (Disc 2) » deviennent un seul jeu.
	var groupes: Dictionary = {}
	var ordre: Array[String] = []
	for f: String in fichiers:
		if listes_m3u.has(f) or consommes.has(f.to_lower()):
			continue
		var cle: String = _cle_groupe(f)
		if not groupes.has(cle):
			groupes[cle] = []
			ordre.append(cle)
		groupes[cle].append(f)
	# Un même jeu présent en plusieurs formats (« Jeu.chd » et « Jeu.cue ») :
	# on garde le format préféré, dans l'ordre des extensions du catalogue.
	var priorite: Dictionary = {}
	var rang: int = 0
	for ext: String in Plateformes.extensions(id):
		priorite[ext.to_lower()] = rang
		rang += 1
	for cle: String in ordre:
		var groupe: Array = groupes[cle]
		var meilleure: String = ""
		for f: String in groupe:
			var ext: String = f.get_extension().to_lower()
			if meilleure.is_empty() or priorite.get(ext, 99) < priorite.get(meilleure, 99):
				meilleure = ext
		var disques: Array = groupe.filter(func(f: String) -> bool: return f.get_extension().to_lower() == meilleure)
		disques.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
		entrees.append({
			"fichier": disques[0],
			"disques": disques if disques.size() > 1 else [],
			"titre": titre_depuis_fichier(disques[0]),
		})
	return entrees


# --- Switch : mises à jour et contenus téléchargeables ---
# Une mise à jour ou un DLC ne se lance pas seul (l'émulateur se ferme) : ce
# ne sont pas des jeux. Ils restent sur le disque, AegisFE ne les liste pas.

const EXTENSIONS_SWITCH: Array[String] = ["nsp", "nsz", "xci", "xcz"]
## Identifiant de titre Switch entre crochets : 16 chiffres hexadécimaux.
static var _re_id_titre: RegEx = RegEx.create_from_string("\\[(01[0-9A-Fa-f]{14})\\]")
static var _re_mot_complement: RegEx = RegEx.create_from_string("(?i)(\\[(upd|update|dlc)\\]|\\((upd|update|dlc)\\)|\\bupdate\\b|\\bdlc\\b)")
static var _re_version_switch: RegEx = RegEx.create_from_string("(?i)[\\[( ]v(\\d+(?:\\.\\d+)*)[\\]) ]?")


## Les fichiers Switch qui sont des mises à jour ou des DLC sont retirés ;
## les autres fichiers sont rendus tels quels, dans le même ordre.
static func sans_complements_switch(fichiers: Array[String]) -> Array[String]:
	# Jeux de base présents, par titre simplifié : une mise à jour sans
	# identifiant n'est reconnue que si son jeu de base est là.
	var bases: Dictionary = {}
	for f: String in fichiers:
		if f.get_extension().to_lower() in EXTENSIONS_SWITCH and _version_switch(f) <= 0:
			bases[_titre_switch(f)] = true
	var resultat: Array[String] = []
	for f: String in fichiers:
		if not f.get_extension().to_lower() in EXTENSIONS_SWITCH or not est_complement_switch(f, bases):
			resultat.append(f)
	return resultat


## Vrai pour une mise à jour ou un DLC Switch (identifiant de titre, mot-clé,
## ou fichier .nsp versionné dont le jeu de base est dans « bases »).
static func est_complement_switch(fichier: String, bases: Dictionary = {}) -> bool:
	var nom: String = fichier.get_file()
	var m: RegExMatch = _re_id_titre.search(nom)
	if m != null:
		# Jeu de base : se termine par 000 ; mise à jour : 800 ; DLC : le reste.
		return not m.get_string(1).to_upper().ends_with("000")
	if _re_mot_complement.search(nom) != null:
		return true
	return fichier.get_extension().to_lower() in ["nsp", "nsz"] and _version_switch(fichier) > 0 \
		and bases.has(_titre_switch(fichier))


# Version écrite dans le nom (« v1.3.0 » -> 10300, « v131072 » -> 131072), 0 sinon.
static func _version_switch(fichier: String) -> int:
	var m: RegExMatch = _re_version_switch.search(fichier.get_file().get_basename() + " ")
	if m == null:
		return 0
	var morceaux: PackedStringArray = m.get_string(1).split(".")
	if morceaux.size() == 1:
		return morceaux[0].to_int()
	var total: int = 0
	for i: int in 3:
		total = total * 100 + (morceaux[i].to_int() if i < morceaux.size() else 0)
	# v1.0.0 est la version de sortie : un jeu de base, pas une mise à jour.
	return 0 if total == 10000 else total


# Titre réduit à ses mots : ce qui précède la version et les étiquettes.
static func _titre_switch(fichier: String) -> String:
	var nom: String = _re_id_titre.sub(fichier.get_file().get_basename(), " ", true) + " "
	var m: RegExMatch = _re_version_switch.search(nom)
	if m != null:
		nom = nom.left(m.get_start())
	var crochet: int = nom.find("[")
	var parenthese: int = nom.find("(")
	for coupure: int in [crochet, parenthese]:
		if coupure > 0:
			nom = nom.left(coupure)
	return normaliser(nom)


## Titre lisible tiré du nom de fichier : sans extension, sans étiquettes
## (Europe), [!]…, avec l'article remis devant (« Legend of Zelda, The »).
func titre_depuis_fichier(chemin: String) -> String:
	var nom: String = sans_code_disque(chemin.get_file().get_basename()).replace("_", " ")
	nom = _re_disque.sub(nom, "", true)
	nom = _re_etiquettes.sub(nom, "", true)
	nom = _re_version.sub(nom, "", true)
	nom = _re_espaces.sub(nom, " ", true).strip_edges()
	var m: RegExMatch = _re_article.search(nom)
	if m != null:
		var article: String = m.get_string(2)
		var liaison: String = "" if article.ends_with("'") else " "
		nom = article + liaison + m.get_string(1) + m.get_string(3)
	nom = nom.replace(" - ", " : ")
	if nom.is_empty():
		return chemin.get_file()
	# « tarzan » -> « Tarzan » ; on ne touche pas aux titres déjà en casse mixte.
	if nom == nom.to_lower():
		nom = nom.left(1).to_upper() + nom.substr(1)
	return nom


# Code de disque Sony en tête du nom (« SLES_525.41. », « SLUS-20946 - ») :
# il n'aide ni l'affichage ni ScreenScraper, qui cherche par le titre.
static var _re_code_disque: RegEx = RegEx.create_from_string(
	"(?i)^(?:SLES|SLUS|SCES|SCUS|SLPS|SLPM|SCPS|SCPM|SLKA|SCKA|SCAJ|SLAJ|SCED|SLED|SCUD|SLUD|PBPX|PAPX)[ _-]?\\d{3}\\.?\\d{2}[ ._-]+(?=\\S)")


## Nom sans le code de disque Sony du début, s'il y en a un.
static func sans_code_disque(nom: String) -> String:
	var resultat: String = _re_code_disque.sub(nom, "").strip_edges().trim_prefix("- ").strip_edges()
	return resultat if not resultat.is_empty() else nom


## Fiche complète avec tous les champs prévus, valeurs par défaut comprises.
static func fiche_vide(console: String, fichier: String) -> Dictionary:
	return {
		"id": "%s/%s" % [console, fichier],
		"fichier": fichier,
		"chemin": "",
		"titre": fichier.get_file().get_basename(),
		"annee": null,
		"studio": "",
		"genre": "",
		"joueurs": "",
		"resume": "",
		"medias": {},
		"disques": [],
		"favori": false,
		"statut": "jamais",
		"temps_jeu_s": 0,
		"derniere_session": null,
		"coeur": null,
		"screenscraper_id": null,
		"crc32": null,
	}


## Texte simplifié pour la recherche : minuscules, sans accents ni ponctuation.
static func normaliser(texte: String) -> String:
	var resultat: PackedStringArray = []
	for c: String in texte.to_lower():
		var lettre: String = ACCENTS.get(c, c)
		if (lettre >= "a" and lettre <= "z") or (lettre >= "0" and lettre <= "9") or lettre.length() > 1:
			resultat.append(lettre)
		else:
			resultat.append(" ")
	return " ".join("".join(resultat).split(" ", false))


func _fiche(console: String, dossier: String, entree: Dictionary, anciennes: Dictionary) -> Dictionary:
	var fichier: String = entree["fichier"]
	var id: String = "%s/%s" % [console, fichier]
	var fiche: Dictionary
	if anciennes.has(id):
		# Jeu déjà connu : on garde tout (favori, temps, titre scrapé…).
		fiche = fiche_vide(console, fichier)
		fiche.merge(anciennes[id], true)
	else:
		fiche = fiche_vide(console, fichier)
		fiche["titre"] = entree["titre"]
	fiche["chemin"] = dossier.path_join(fichier)
	fiche["disques"] = entree["disques"]
	return fiche


# Clé commune à tous les disques d'un même jeu : le chemin sans « (Disc 1) »,
# « CD2 »…, espaces et barres remis d'aplomb.
func _cle_groupe(fichier: String) -> String:
	var cle: String = _re_disque.sub(fichier, "", true)
	cle = _re_espaces.sub(cle, " ", true)
	cle = _re_autour_barre.sub(cle, "/", true)
	cle = _re_avant_point.sub(cle, "", true)
	# Sans l'extension : les formats d'un même jeu se retrouvent ensemble.
	return cle.get_basename().strip_edges().to_lower()


func _lister(dossier: String, relatif: String, profondeur: int, extensions: Dictionary, sortie: Array[String]) -> void:
	var chemin: String = dossier.path_join(relatif) if not relatif.is_empty() else dossier
	for nom: String in DirAccess.get_files_at(chemin):
		if not nom.begins_with(".") and extensions.has(nom.get_extension().to_lower()):
			sortie.append(relatif.path_join(nom) if not relatif.is_empty() else nom)
	if profondeur >= PROFONDEUR_MAX:
		return
	for sous: String in DirAccess.get_directories_at(chemin):
		if not sous.begins_with(".") and not DOSSIERS_IGNORES.has(sous.to_lower()):
			_lister(dossier, relatif.path_join(sous) if not relatif.is_empty() else sous, profondeur + 1, extensions, sortie)


func _lire_m3u(dossier: String, m3u: String) -> Array[String]:
	var disques: Array[String] = []
	var base: String = m3u.get_base_dir()
	for ligne: String in FileAccess.get_file_as_string(dossier.path_join(m3u)).split("\n"):
		var propre: String = ligne.strip_edges().replace("\\", "/")
		if propre.is_empty() or propre.begins_with("#"):
			continue
		disques.append(base.path_join(propre) if not base.is_empty() else propre)
	return disques


func _lire_references(dossier: String, fichier: String, motif: RegEx) -> Array[String]:
	var references: Array[String] = []
	var base: String = fichier.get_base_dir()
	for m: RegExMatch in motif.search_all(FileAccess.get_file_as_string(dossier.path_join(fichier))):
		var nom: String = m.get_string(1) if not m.get_string(1).is_empty() else m.get_string(2)
		nom = nom.replace("\\", "/")
		references.append(base.path_join(nom) if not base.is_empty() else nom)
	return references
