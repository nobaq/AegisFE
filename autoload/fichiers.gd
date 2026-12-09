class_name Fichiers
extends RefCounted
## Lecture et écriture des fichiers de données d'AegisFE (jamais des ROMs).
# Utilisable depuis le fil du scan : aucune dépendance à l'arbre de scènes.


## Écrit via un fichier temporaire : un arrêt brutal ne laisse pas un JSON à moitié écrit.
static func ecrire_json(chemin: String, donnees: Variant) -> bool:
	DirAccess.make_dir_recursive_absolute(chemin.get_base_dir())
	var temporaire: String = chemin + ".tmp"
	var fichier := FileAccess.open(temporaire, FileAccess.WRITE)
	if fichier == null:
		return false
	fichier.store_string(JSON.stringify(donnees, "\t"))
	fichier.close()
	if FileAccess.file_exists(chemin):
		DirAccess.remove_absolute(chemin)
	return DirAccess.rename_absolute(temporaire, chemin) == OK


## Renvoie null si le fichier manque ou n'est pas un JSON valide.
static func lire_json(chemin: String) -> Variant:
	if not FileAccess.file_exists(chemin):
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(chemin)) != OK:
		return null
	return json.data


## Chemin au format Godot (barres obliques), sans barre finale.
static func normaliser_chemin(chemin: String) -> String:
	var propre: String = chemin.strip_edges().replace("\\", "/")
	while propre.length() > 3 and propre.ends_with("/"):
		propre = propre.left(-1)
	return propre


## Android : le sélecteur du système renvoie une adresse content:// ; avec
## l'accès à tous les fichiers, on la traduit en vrai chemin, que les
## émulateurs savent aussi ouvrir. Toute autre valeur est rendue telle quelle.
static func depuis_android(adresse: String) -> String:
	const STOCKAGE: String = "content://com.android.externalstorage.documents/"
	if not adresse.begins_with(STOCKAGE):
		return adresse
	# Un fichier choisi dans un dossier porte « /document/ » ; sinon « /tree/ ».
	var morceau: String = adresse.get_slice("/document/", 1) if adresse.contains("/document/") \
		else adresse.get_slice("/tree/", 1)
	var decode: String = morceau.uri_decode()
	if not decode.contains(":"):
		return adresse
	var volume: String = decode.get_slice(":", 0)
	var relatif: String = decode.substr(volume.length() + 1)
	var racine: String = "/storage/emulated/0" if volume == "primary" else "/storage/" + volume
	return normaliser_chemin(racine.path_join(relatif))


## Vrai si « chemin » est « parent » ou se trouve dedans (sans tenir compte de la casse).
static func est_dans(chemin: String, parent: String) -> bool:
	var a: String = normaliser_chemin(chemin).to_lower()
	var b: String = normaliser_chemin(parent).to_lower()
	return a == b or a.begins_with(b.trim_suffix("/") + "/")


# --- Réglages .ini des émulateurs (succès coupés le temps d'une partie) ---

## Valeur de « cle » dans la « section » d'un .ini ; null si absente.
static func lire_ini(chemin: String, section: String, cle: String) -> Variant:
	if not FileAccess.file_exists(chemin):
		return null
	var dedans: bool = false
	for ligne: String in FileAccess.get_file_as_string(chemin).split("\n"):
		var propre: String = ligne.strip_edges()
		if propre.begins_with("["):
			dedans = propre == "[%s]" % section
		elif dedans and propre.contains("=") and propre.get_slice("=", 0).strip_edges() == cle:
			return propre.substr(propre.find("=") + 1).strip_edges()
	return null


## Remplace la valeur de « cle » dans sa section, sans toucher au reste du
## fichier (ordre, commentaires, fins de ligne). Faux si la clé est absente.
static func ecrire_ini(chemin: String, section: String, cle: String, valeur: String) -> bool:
	if not FileAccess.file_exists(chemin):
		return false
	var lignes: PackedStringArray = FileAccess.get_file_as_string(chemin).split("\n")
	var dedans: bool = false
	for i: int in lignes.size():
		var propre: String = lignes[i].strip_edges()
		if propre.begins_with("["):
			dedans = propre == "[%s]" % section
		elif dedans and propre.contains("=") and propre.get_slice("=", 0).strip_edges() == cle:
			var debut: String = lignes[i].left(lignes[i].find("=") + 1)
			var fin_ligne: String = "\r" if lignes[i].ends_with("\r") else ""
			lignes[i] = debut + " " + valeur + fin_ligne
			var fichier := FileAccess.open(chemin, FileAccess.WRITE)
			if fichier == null:
				return false
			fichier.store_string("\n".join(lignes))
			fichier.close()
			return true
	return false
