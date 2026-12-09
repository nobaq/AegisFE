class_name Importation
extends RefCounted
## Reprise des informations et médias d'un autre frontend, pour ne pas tout
## re-télécharger : ES-DE et EmulationStation / Batocera / RetroPie (gamelist.xml),
## LaunchBox (Data/Platforms/*.xml). Le dossier source n'est que lu ; les médias
## sont copiés dans <données>/medias/. Seuls les champs vides sont remplis, et un
## média déjà présent n'est jamais remplacé.

# Types de médias : clé de fiche -> dossier dans <données>/medias/<console>/.
const DOSSIERS: Dictionary = {"jaquette": "jaquettes", "capture": "captures", "titre_ecran": "titres",
	"logo": "logos", "fanart": "fanarts", "video": "videos", "manuel": "manuels"}

# ES-DE : downloaded_media/<système>/<dossier>/<rom>.<ext>
const ESDE_MEDIAS: Dictionary = {"covers": "jaquette", "screenshots": "capture", "titlescreens": "titre_ecran",
	"marquees": "logo", "fanart": "fanart", "videos": "video", "manuals": "manuel"}

# gamelist.xml : balise -> clé de fiche (la première trouvée l'emporte).
const BALISES_MEDIAS: Array = [["thumbnail", "jaquette"], ["boxart", "jaquette"], ["image", "capture"],
	["marquee", "logo"], ["wheel", "logo"], ["fanart", "fanart"], ["titleshot", "titre_ecran"],
	["video", "video"], ["manual", "manuel"]]

# LaunchBox : Images/<plateforme>/<dossier>/…, Videos/<plateforme>/, Manuals/<plateforme>/.
const LAUNCHBOX_IMAGES: Dictionary = {"Box - Front": "jaquette", "Screenshot - Gameplay": "capture",
	"Screenshot - Game Title": "titre_ecran", "Clear Logo": "logo", "Fanart - Background": "fanart"}


## Quel frontend dans ce dossier ? "esde", "launchbox", "gamelist" ou "".
static func detecter(dossier: String) -> String:
	if DirAccess.dir_exists_absolute(dossier.path_join("gamelists")):
		return "esde"
	if DirAccess.dir_exists_absolute(dossier.path_join("Data/Platforms")):
		return "launchbox"
	if not _gamelists(dossier).is_empty():
		return "gamelist"
	return ""


## Lit le dossier (fil secondaire) et prépare les changements, sans rien écrire.
## index : nom de ROM en minuscules sans extension -> [ids] ; consoles : id de jeu -> console.
## Renvoie [{id, infos, medias: {cle: chemin source}}].
static func lire(dossier: String, index: Dictionary) -> Array:
	var entrees: Array = []
	match detecter(dossier):
		"esde":
			for systeme: String in DirAccess.get_directories_at(dossier.path_join("gamelists")):
				var fichier: String = dossier.path_join("gamelists").path_join(systeme).path_join("gamelist.xml")
				for e: Dictionary in lire_gamelist(fichier, ""):
					e["systeme"] = systeme
					var base: String = String(e["rom"]).get_file().get_basename()
					for dossier_media: String in ESDE_MEDIAS:
						var trouve: String = _avec_extension(dossier.path_join("downloaded_media").path_join(systeme).path_join(dossier_media), base)
						if not trouve.is_empty() and not e["medias"].has(ESDE_MEDIAS[dossier_media]):
							e["medias"][ESDE_MEDIAS[dossier_media]] = trouve
					entrees.append(e)
		"gamelist":
			for fichier: String in _gamelists(dossier):
				for e: Dictionary in lire_gamelist(fichier, fichier.get_base_dir()):
					e["systeme"] = fichier.get_base_dir().get_file()
					entrees.append(e)
		"launchbox":
			entrees = _lire_launchbox(dossier)
	var resultat: Array = []
	for e: Dictionary in entrees:
		var id: String = _associer(e, index)
		if not id.is_empty():
			resultat.append({"id": id, "infos": e["infos"], "medias": e["medias"]})
	return resultat


## Entrées d'un gamelist.xml : [{rom, infos, medias}] ; les chemins « ./ » sont
## relatifs à « base » (dossier de la console chez Batocera / RetroPie).
static func lire_gamelist(fichier: String, base: String) -> Array:
	var entrees: Array = []
	var xml := XMLParser.new()
	if not FileAccess.file_exists(fichier) or xml.open(fichier) != OK:
		return entrees
	var actuel: Dictionary = {}
	var balise: String = ""
	while xml.read() == OK:
		match xml.get_node_type():
			XMLParser.NODE_ELEMENT:
				balise = xml.get_node_name()
				if balise == "game" and not xml.is_empty():
					actuel = {}
			XMLParser.NODE_TEXT:
				if not actuel.is_empty() or balise != "":
					var texte: String = xml.get_node_data().strip_edges()
					if not texte.is_empty() and not balise.is_empty():
						actuel[balise] = String(actuel.get(balise, "")) + texte
			XMLParser.NODE_ELEMENT_END:
				if xml.get_node_name() == "game" and actuel.has("path"):
					entrees.append(_depuis_gamelist(actuel, base))
					actuel = {}
				balise = ""
	return entrees


static func _depuis_gamelist(g: Dictionary, base: String) -> Dictionary:
	var infos: Dictionary = {}
	if g.has("name"):
		infos["titre"] = String(g["name"])
	if g.has("desc"):
		infos["resume"] = String(g["desc"])
	var date: String = String(g.get("releasedate", ""))
	if date.length() >= 4 and date.left(4).is_valid_int():
		infos["annee"] = int(date.left(4))
	if g.has("developer"):
		infos["studio"] = String(g["developer"])
	if g.has("genre"):
		infos["genre"] = String(g["genre"])
	if g.has("players"):
		infos["joueurs"] = String(g["players"])
	var medias: Dictionary = {}
	for paire: Array in BALISES_MEDIAS:
		var chemin: String = String(g.get(paire[0], ""))
		if chemin.is_empty() or medias.has(paire[1]):
			continue
		if chemin.begins_with("./") and not base.is_empty():
			chemin = base.path_join(chemin.substr(2))
		if FileAccess.file_exists(chemin):
			medias[paire[1]] = chemin
	# Sans boîte, l'« image » d'EmulationStation est souvent la jaquette.
	if not medias.has("jaquette") and medias.has("capture") and not g.has("thumbnail"):
		medias["jaquette"] = medias["capture"]
		medias.erase("capture")
	return {"rom": String(g["path"]), "infos": infos, "medias": medias}


static func _lire_launchbox(racine: String) -> Array:
	var entrees: Array = []
	var dossier: String = racine.path_join("Data/Platforms")
	for nom: String in DirAccess.get_files_at(dossier):
		if nom.get_extension().to_lower() != "xml":
			continue
		var plateforme: String = nom.get_basename()
		var xml := XMLParser.new()
		if xml.open(dossier.path_join(nom)) != OK:
			continue
		var actuel: Dictionary = {}
		var balise: String = ""
		var dans_jeu: bool = false
		while xml.read() == OK:
			match xml.get_node_type():
				XMLParser.NODE_ELEMENT:
					balise = xml.get_node_name()
					if balise == "Game":
						dans_jeu = true
						actuel = {}
				XMLParser.NODE_TEXT:
					if dans_jeu and not balise.is_empty():
						var texte: String = xml.get_node_data().strip_edges()
						if not texte.is_empty():
							actuel[balise] = String(actuel.get(balise, "")) + texte
				XMLParser.NODE_ELEMENT_END:
					if xml.get_node_name() == "Game":
						dans_jeu = false
						if actuel.has("ApplicationPath"):
							entrees.append(_depuis_launchbox(actuel, racine, plateforme))
					balise = ""
	return entrees


static func _depuis_launchbox(g: Dictionary, racine: String, plateforme: String) -> Dictionary:
	var infos: Dictionary = {}
	var titre: String = String(g.get("Title", ""))
	if not titre.is_empty():
		infos["titre"] = titre
	if g.has("Notes"):
		infos["resume"] = String(g["Notes"])
	var date: String = String(g.get("ReleaseDate", ""))
	if date.length() >= 4 and date.left(4).is_valid_int():
		infos["annee"] = int(date.left(4))
	if g.has("Developer"):
		infos["studio"] = String(g["Developer"])
	if g.has("Genre"):
		infos["genre"] = String(g["Genre"]).get_slice(";", 0).strip_edges()
	if g.has("MaxPlayers") and String(g["MaxPlayers"]).is_valid_int() and int(g["MaxPlayers"]) > 0:
		var n: int = int(g["MaxPlayers"])
		infos["joueurs"] = "1" if n == 1 else "1-%d" % n
	# Fichiers nommés d'après le titre, caractères interdits remplacés par « _ ».
	var nom_fichier: String = titre
	for c: String in [":", "'", "/", "?", "*", "\"", "<", ">", "|"]:
		nom_fichier = nom_fichier.replace(c, "_")
	var medias: Dictionary = {}
	if not nom_fichier.is_empty():
		for dossier_image: String in LAUNCHBOX_IMAGES:
			var trouve: String = _chercher_launchbox(racine.path_join("Images").path_join(plateforme).path_join(dossier_image), nom_fichier, 2)
			if not trouve.is_empty():
				medias[LAUNCHBOX_IMAGES[dossier_image]] = trouve
		for paire: Array in [["Videos", "video"], ["Manuals", "manuel"]]:
			var trouve: String = _chercher_launchbox(racine.path_join(paire[0]).path_join(plateforme), nom_fichier, 1)
			if not trouve.is_empty():
				medias[paire[1]] = trouve
	return {"rom": String(g["ApplicationPath"]).replace("\\", "/"), "infos": infos, "medias": medias, "systeme": plateforme}


# Premier fichier « <titre>-01.ext » (ou « <titre>.ext ») du dossier ou de ses sous-dossiers (régions).
static func _chercher_launchbox(dossier: String, nom: String, profondeur: int) -> String:
	if not DirAccess.dir_exists_absolute(dossier):
		return ""
	var bas: String = nom.to_lower()
	for f: String in DirAccess.get_files_at(dossier):
		var b: String = f.get_basename().to_lower()
		if b == bas or b == bas + "-01":
			return dossier.path_join(f)
	if profondeur > 0:
		for d: String in DirAccess.get_directories_at(dossier):
			var trouve: String = _chercher_launchbox(dossier.path_join(d), nom, profondeur - 1)
			if not trouve.is_empty():
				return trouve
	return ""


static func _avec_extension(dossier: String, base: String) -> String:
	if not DirAccess.dir_exists_absolute(dossier):
		return ""
	var bas: String = base.to_lower()
	for f: String in DirAccess.get_files_at(dossier):
		if f.get_basename().to_lower() == bas:
			return dossier.path_join(f)
	return ""


static func _gamelists(dossier: String) -> PackedStringArray:
	var resultat: PackedStringArray = []
	if FileAccess.file_exists(dossier.path_join("gamelist.xml")):
		resultat.append(dossier.path_join("gamelist.xml"))
	for sous: String in DirAccess.get_directories_at(dossier):
		var f: String = dossier.path_join(sous).path_join("gamelist.xml")
		if FileAccess.file_exists(f):
			resultat.append(f)
	return resultat


## Jeu de la bibliothèque correspondant : même nom de ROM ; s'il y en a
## plusieurs (même jeu sur deux consoles), celui dont la console correspond au système.
static func _associer(e: Dictionary, index: Dictionary) -> String:
	var base: String = String(e["rom"]).get_file().get_basename().to_lower()
	var candidats: Array = index.get(base, [])
	if candidats.is_empty():
		return ""
	if candidats.size() == 1:
		return String(candidats[0])
	var console: String = Plateformes.id_pour_dossier(String(e.get("systeme", "")))
	for id: Variant in candidats:
		if String(id).get_slice("/", 0) == console:
			return String(id)
	return ""


## Copie les médias (fil secondaire) ; renvoie {id: {cle: chemin relatif}} des copies faites.
## fiches : id -> {console, base, medias existants}.
static func copier(changements: Array, fiches: Dictionary, donnees: String) -> Dictionary:
	var copies: Dictionary = {}
	for c: Dictionary in changements:
		var f: Dictionary = fiches.get(c["id"], {})
		if f.is_empty():
			continue
		var faits: Dictionary = {}
		for cle: String in c["medias"]:
			if (f["medias"] as Dictionary).has(cle) or not DOSSIERS.has(cle):
				continue
			var source: String = c["medias"][cle]
			# Jaquettes réduites et converties comme celles de ScreenScraper (WebP).
			var extension: String = "webp" if cle == "jaquette" else source.get_extension().to_lower()
			var relatif: String = "medias/%s/%s/%s.%s" % [f["console"], DOSSIERS[cle], f["base"], extension]
			var cible: String = donnees.path_join(relatif)
			DirAccess.make_dir_recursive_absolute(cible.get_base_dir())
			if FileAccess.file_exists(cible):
				faits[cle] = relatif
			elif cle == "jaquette":
				if Scraper._reduire(source, cible) > 0.0:
					faits[cle] = relatif
			elif DirAccess.copy_absolute(source, cible) == OK:
				faits[cle] = relatif
		if not faits.is_empty():
			copies[c["id"]] = faits
	return copies


## Infos à appliquer à une fiche : seulement ce qui y manque.
static func infos_manquantes(fiche: Dictionary, infos: Dictionary) -> Dictionary:
	var resultat: Dictionary = {}
	for cle: String in infos:
		var actuelle: Variant = fiche.get(cle)
		var vide: bool = actuelle == null or (actuelle is String and String(actuelle).is_empty()) or (cle == "annee" and int(actuelle) == 0)
		# Le titre n'est repris que si le jeu n'a pas été reconnu par ScreenScraper.
		if cle == "titre":
			vide = fiche.get("screenscraper_id") == null
		if vide:
			resultat[cle] = infos[cle]
	return resultat
