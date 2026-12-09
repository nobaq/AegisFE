class_name ControleCollection
extends RefCounted
## Contrôle de la collection, en lecture seule : doublons (un même jeu en
## plusieurs régions ou versions) et fichiers abîmés (vides, archives
## illisibles, images de disque tronquées). Rien n'est jamais modifié sur le
## disque : AegisFE peut seulement masquer des jeux de sa bibliothèque.

## Ordre de préférence des régions, comme pour ScreenScraper : fr, eu, wor, us, jp.
const REGIONS: Array = [
	["france", "fr"], ["europe", "eu", "e"], ["world", "wor"], ["usa", "us", "u"], ["japan", "jp", "j"],
]
## Étiquettes qui désignent une version moins souhaitable.
const MOINS_BONNES: Array[String] = ["beta", "proto", "demo", "sample", "kiosk", "hack", "pirate", "bad"]
## Consoles à cartouche : une ROM de moins de 512 octets est forcément abîmée.
const CARTOUCHES: Array[String] = ["nes", "snes", "n64", "gb", "gbc", "gba", "nds", "mastersystem", "megadrive", "gamegear", "pcengine", "atari2600"]

static var _re_etiquettes: RegEx = RegEx.create_from_string("\\(([^)]*)\\)|\\[([^\\]]*)\\]")


## Étiquettes de région, de langue ou de version : elles ne changent pas le jeu.
## Les autres (« (Acclaim) », « (Sega) ») distinguent deux jeux différents.
const ETIQUETTES_NEUTRES: Array[String] = [
	"usa", "europe", "japan", "world", "france", "germany", "spain", "italy", "uk", "australia", "korea",
	"asia", "brazil", "canada", "netherlands", "sweden", "china", "taiwan", "russia",
	"en", "fr", "de", "es", "it", "ja", "nl", "pt", "sv", "no", "da", "fi", "zh", "ko", "ru", "pl",
	"u", "e", "j", "eu", "us", "jp", "pal", "ntsc", "unl",
]
static var _re_version: RegEx = RegEx.create_from_string("^(rev ?[0-9a-z.]+|v ?[0-9][0-9a-z.]*|beta ?[0-9]*|proto ?[0-9]*|demo|sample|kiosk|alt ?[0-9]*|[0-9]{4}-[0-9]{2}-[0-9]{2})$")


## Clé d'un jeu sans ses étiquettes neutres : « Sonic (Europe).md » et « Sonic (USA).md » -> « sonic ».
static func cle_jeu(fichier: String) -> String:
	var nom: String = AnalyseRoms.sans_code_disque(fichier.get_file().get_basename())
	var garde: PackedStringArray = []
	for m: RegExMatch in _re_etiquettes.search_all(nom):
		# Crochets ([!], [b1]…) : toujours des marques de copie.
		if m.get_string(1).is_empty():
			continue
		var neutre: bool = true
		for morceau: String in m.get_string(1).to_lower().split(","):
			var t: String = morceau.strip_edges()
			if not t in ETIQUETTES_NEUTRES and _re_version.search(t) == null:
				neutre = false
		if not neutre:
			garde.append(m.get_string(1))
	return AnalyseRoms.normaliser(_re_etiquettes.sub(nom, "", true) + " " + " ".join(garde))


## Rang de préférence d'un fichier (plus petit = meilleur).
static func rang(fichier: String) -> int:
	var etiquettes: PackedStringArray = []
	for m: RegExMatch in _re_etiquettes.search_all(fichier.get_file()):
		for morceau: String in (m.get_string(1) + m.get_string(2)).to_lower().split(","):
			etiquettes.append(morceau.strip_edges())
	var r: int = REGIONS.size()
	for i: int in REGIONS.size():
		for nom: String in REGIONS[i]:
			if etiquettes.has(nom):
				r = mini(r, i)
	for e: String in etiquettes:
		for mauvais: String in MOINS_BONNES:
			if e.begins_with(mauvais):
				r += 10
	return r


## Groupes de doublons : [{console, titre, garder: id, autres: [ids]}].
static func doublons(par_console: Dictionary) -> Array[Dictionary]:
	var groupes: Array[Dictionary] = []
	for console: String in par_console:
		var par_cle: Dictionary = {}
		for fiche: Dictionary in par_console[console]:
			var cle: String = cle_jeu(String(fiche["fichier"]))
			if cle.is_empty():
				continue
			if not par_cle.has(cle):
				par_cle[cle] = []
			par_cle[cle].append(fiche)
		for cle: String in par_cle:
			var liste: Array = par_cle[cle]
			if liste.size() < 2:
				continue
			# Le meilleur : région préférée, puis un jeu déjà joué, puis le nom le plus court.
			liste.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var ra: int = rang(a["fichier"])
				var rb: int = rang(b["fichier"])
				if ra != rb:
					return ra < rb
				if int(a.get("temps_jeu_s", 0)) != int(b.get("temps_jeu_s", 0)):
					return int(a.get("temps_jeu_s", 0)) > int(b.get("temps_jeu_s", 0))
				return String(a["fichier"]).length() < String(b["fichier"]).length())
			var autres: Array = []
			for f: Dictionary in liste.slice(1):
				autres.append(f["id"])
			groupes.append({"console": console, "titre": String(liste[0]["titre"]), "garder": liste[0]["id"], "autres": autres})
	return groupes


## Problème d'un fichier de jeu, ou "" s'il semble sain. Lecture seule.
static func probleme(chemin: String, console: String) -> String:
	if chemin.is_empty():
		return TranslationServer.translate("chemin inconnu")
	if DirAccess.dir_exists_absolute(chemin):
		return ""
	if not FileAccess.file_exists(chemin):
		return TranslationServer.translate("fichier introuvable")
	var f := FileAccess.open(chemin, FileAccess.READ)
	if f == null:
		return TranslationServer.translate("fichier illisible")
	var taille: int = f.get_length()
	if taille == 0:
		return TranslationServer.translate("fichier vide")
	var debut: PackedByteArray = f.get_buffer(8)
	f.close()
	match chemin.get_extension().to_lower():
		"zip":
			var zip := ZIPReader.new()
			if zip.open(chemin) != OK:
				return TranslationServer.translate("archive ZIP abîmée")
			var vide: bool = zip.get_files().is_empty()
			zip.close()
			if vide:
				return TranslationServer.translate("archive ZIP vide")
		"7z":
			if debut.slice(0, 6) != PackedByteArray([0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C]):
				return TranslationServer.translate("archive 7z abîmée")
		"chd":
			if debut.get_string_from_ascii() != "MComprHD":
				return TranslationServer.translate("image CHD abîmée")
		"iso":
			if taille % 2048 != 0:
				return TranslationServer.translate("image ISO tronquée")
		_:
			if console in CARTOUCHES and taille < 512:
				return TranslationServer.translate("ROM trop petite")
	return ""


## Fichiers abîmés de la collection : [{id, titre, probleme}]. À lancer hors du fil principal.
static func fichiers_abimes(par_console: Dictionary) -> Array[Dictionary]:
	var resultat: Array[Dictionary] = []
	for console: String in par_console:
		for fiche: Dictionary in par_console[console]:
			var p: String = probleme(String(fiche.get("chemin", "")), console)
			if not p.is_empty():
				resultat.append({"id": fiche["id"], "titre": fiche["titre"], "probleme": p})
	return resultat
