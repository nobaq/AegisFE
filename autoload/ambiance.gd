class_name Ambiance
extends RefCounted
## Ambiance d'une console : couleur du halo de fond, image de fond discrète et
## musique d'accueil, appliquées quand on parcourt ses jeux.
## Par défaut : la couleur de la console et son image personnalisée (s'il y en a).
## L'utilisateur peut créer ses propres thèmes sans toucher à l'appli :
##   <données>/themes_consoles/<console>/theme.json
##   { "couleur": "#3DBDAE", "fond": "fond.jpg", "musique": "theme.ogg", "volume": 0.4 }
## (fichiers rangés à côté du theme.json ; chaque clé est facultative).

const DOSSIER: String = "themes_consoles"
const EXTENSIONS_MUSIQUE: Array[String] = ["ogg", "mp3", "wav"]
## Musiques fournies (composées pour AegisFE, libres de droits) : une pour les
## menus, une par famille de consoles ; un thème de l'utilisateur les remplace.
const MUSIQUE_MENU: String = "res://musique/menu.ogg"
const MUSIQUES_FAMILLES: Dictionary = {"Nintendo": "res://musique/nintendo.ogg", "PlayStation": "res://musique/playstation.ogg", "SEGA": "res://musique/sega.ogg", "Arcade": "res://musique/arcade.ogg"}


static func dossier_themes() -> String:
	return Config.chemin_donnees(DOSSIER)


## {couleur: Color, fond: chemin absolu ou "", musique: chemin absolu ou "", volume: 0..1}
static func pour_console(console: String) -> Dictionary:
	var famille: String = String(Plateformes.obtenir(console).get("famille", ""))
	var resultat: Dictionary = {"couleur": Plateformes.couleur(console), "fond": "", "musique": String(MUSIQUES_FAMILLES.get(famille, MUSIQUE_MENU)), "volume": 0.35}
	if Config.dossier_donnees.is_empty() or Config.mode_demo:
		return resultat
	var image: String = String(Config.perso_console(console).get("image", ""))
	if not image.is_empty() and FileAccess.file_exists(Config.chemin_donnees(image)):
		resultat["fond"] = Config.chemin_donnees(image)
	var dossier: String = dossier_themes().path_join(console)
	var lu: Variant = Fichiers.lire_json(dossier.path_join("theme.json"))
	if not lu is Dictionary:
		return resultat
	var d: Dictionary = lu
	if String(d.get("couleur", "")).begins_with("#") and Color.html_is_valid(String(d["couleur"])):
		resultat["couleur"] = Color.html(String(d["couleur"]))
	var fond: String = String(d.get("fond", ""))
	if not fond.is_empty() and fond.is_valid_filename() and FileAccess.file_exists(dossier.path_join(fond)):
		resultat["fond"] = dossier.path_join(fond)
	var musique: String = String(d.get("musique", ""))
	if not musique.is_empty() and musique.is_valid_filename() and musique.get_extension().to_lower() in EXTENSIONS_MUSIQUE \
			and FileAccess.file_exists(dossier.path_join(musique)):
		resultat["musique"] = dossier.path_join(musique)
	if d.has("volume"):
		resultat["volume"] = clampf(float(d["volume"]), 0.0, 1.0)
	return resultat


## Charge une musique (fournie, ou OGG, MP3 ou WAV du disque), en boucle ; null si illisible.
static func charger_musique(chemin: String) -> AudioStream:
	if chemin.begins_with("res://"):
		var fourni: AudioStreamOggVorbis = load(chemin) as AudioStreamOggVorbis
		if fourni != null:
			fourni.loop = true
		return fourni
	match chemin.get_extension().to_lower():
		"ogg":
			var ogg: AudioStreamOggVorbis = AudioStreamOggVorbis.load_from_file(chemin)
			if ogg != null:
				ogg.loop = true
			return ogg
		"mp3":
			var mp3 := AudioStreamMP3.new()
			mp3.data = FileAccess.get_file_as_bytes(chemin)
			mp3.loop = true
			return mp3 if not mp3.data.is_empty() else null
		"wav":
			var wav: AudioStreamWAV = AudioStreamWAV.load_from_file(chemin)
			if wav != null:
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				wav.loop_end = int(wav.get_length() * wav.mix_rate)
			return wav
	return null


## Crée le dossier des thèmes avec un exemple commenté ; renvoie son chemin.
static func preparer_dossier() -> String:
	var dossier: String = dossier_themes()
	DirAccess.make_dir_recursive_absolute(dossier)
	var lisez_moi: String = dossier.path_join("LISEZ-MOI.txt")
	if not FileAccess.file_exists(lisez_moi):
		var f := FileAccess.open(lisez_moi, FileAccess.WRITE)
		if f != null:
			f.store_string("Thèmes de console d'AegisFE\r\n\r\n" +
				"Créez un dossier par console, nommé comme dans AegisFE (snes, megadrive, ps2, switch…),\r\n" +
				"ou un dossier « menu » pour la musique des menus,\r\n" +
				"et mettez-y un fichier theme.json, par exemple :\r\n\r\n" +
				"{ \"couleur\": \"#3DBDAE\", \"fond\": \"fond.jpg\", \"musique\": \"theme.ogg\", \"volume\": 0.4 }\r\n\r\n" +
				"couleur : teinte du halo de fond ; fond : image discrète en fond d'écran ;\r\n" +
				"musique : OGG, MP3 ou WAV jouée en boucle, tout doucement, pendant qu'on parcourt les jeux.\r\n" +
				"Les fichiers vont à côté du theme.json. Chaque ligne est facultative.\r\n")
			f.close()
	return dossier


## Musique des menus : la musique fournie, ou celle de themes_consoles/menu/theme.json.
static func musique_menu() -> Dictionary:
	var resultat: Dictionary = {"musique": MUSIQUE_MENU, "volume": 0.35}
	if Config.dossier_donnees.is_empty() or Config.mode_demo:
		return resultat
	var dossier: String = dossier_themes().path_join("menu")
	var lu: Variant = Fichiers.lire_json(dossier.path_join("theme.json"))
	if lu is Dictionary:
		var musique: String = String(lu.get("musique", ""))
		if not musique.is_empty() and musique.is_valid_filename() and musique.get_extension().to_lower() in EXTENSIONS_MUSIQUE \
				and FileAccess.file_exists(dossier.path_join(musique)):
			resultat["musique"] = dossier.path_join(musique)
		if lu.has("volume"):
			resultat["volume"] = clampf(float(lu["volume"]), 0.0, 1.0)
	return resultat
