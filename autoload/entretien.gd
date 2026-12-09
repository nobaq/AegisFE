class_name Entretien
extends RefCounted
## Entretien du dossier de données : médias orphelins (jeux disparus ou médias
## remplacés), caches régénérables, rapport de dépannage. Ne touche qu'aux
## fichiers d'AegisFE, jamais aux ROMs.

const CACHES: PackedStringArray = ["cache/vignettes", "cache/apercus_ss"]
const RAPPORTS: String = "rapports"


## Analyse (hors du fil principal) : {taille_medias, orphelins: [chemins absolus],
## taille_orphelins, taille_caches}.
static func analyser(donnees: String, references: Dictionary, consoles: PackedStringArray) -> Dictionary:
	var resultat: Dictionary = {"taille_medias": 0, "orphelins": [], "taille_orphelins": 0, "taille_caches": 0}
	var racine: String = donnees.path_join("medias")
	for console: String in DirAccess.get_directories_at(racine):
		# Avatars et images de consoles ne dépendent d'aucun jeu.
		var du_catalogue: bool = consoles.has(console)
		for relatif: String in _lister(racine.path_join(console), ""):
			var absolu: String = racine.path_join(console).path_join(relatif)
			var taille: int = FileAccess.get_size(absolu)
			resultat["taille_medias"] += taille
			var cle: String = ("medias/%s/%s" % [console, relatif]).to_lower()
			if du_catalogue and _orphelin(cle, console, references):
				resultat["orphelins"].append(absolu)
				resultat["taille_orphelins"] += taille
	for cache: String in CACHES:
		var dossier: String = donnees.path_join(cache)
		for relatif: String in _lister(dossier, ""):
			resultat["taille_caches"] += FileAccess.get_size(dossier.path_join(relatif))
	return resultat


## Supprime les fichiers listés (médias orphelins) ; renvoie le nombre supprimé.
static func supprimer(fichiers: Array, donnees: String) -> int:
	var n: int = 0
	var racine: String = donnees.path_join("medias").to_lower()
	for f: Variant in fichiers:
		# Garde-fou : uniquement dans <données>/medias.
		if String(f).to_lower().begins_with(racine + "/") and DirAccess.remove_absolute(String(f)) == OK:
			n += 1
	return n


## Vide les caches régénérables (vignettes, aperçus) ; ils se recréent à l'affichage.
static func vider_caches(donnees: String) -> void:
	for cache: String in CACHES:
		var dossier: String = donnees.path_join(cache)
		for relatif: String in _lister(dossier, ""):
			DirAccess.remove_absolute(dossier.path_join(relatif))


static func _lister(dossier: String, sous: String) -> PackedStringArray:
	var resultat: PackedStringArray = []
	var chemin: String = dossier.path_join(sous) if not sous.is_empty() else dossier
	if not DirAccess.dir_exists_absolute(chemin):
		return resultat
	for nom: String in DirAccess.get_files_at(chemin):
		resultat.append(sous.path_join(nom) if not sous.is_empty() else nom)
	for d: String in DirAccess.get_directories_at(chemin):
		resultat.append_array(_lister(dossier, sous.path_join(d) if not sous.is_empty() else d))
	return resultat


# --- Rapport de dépannage ---

## Archive ZIP avec le journal, les réglages (sans mots de passe ni identifiants),
## les profils d'émulateurs et l'état du système. Renvoie son chemin, ou "".
static func rapport(donnees: String) -> String:
	var dossier: String = donnees.path_join(RAPPORTS)
	DirAccess.make_dir_recursive_absolute(dossier)
	var chemin: String = dossier.path_join("rapport_%s.zip" % Time.get_datetime_string_from_system().replace(":", "-"))
	var zip := ZIPPacker.new()
	if zip.open(chemin) != OK:
		return ""
	var journal: String = donnees.path_join("journal.log")
	if FileAccess.file_exists(journal):
		_ajouter(zip, "journal.log", masquer(FileAccess.get_file_as_string(journal)))
	var config: Variant = Fichiers.lire_json(donnees.path_join("config.json"))
	if config is Dictionary:
		_ajouter(zip, "config.json", JSON.stringify(nettoyer(config), "\t"))
	_ajouter(zip, "systeme.txt", "\n".join([
		"AegisFE %s" % ProjectSettings.get_setting("application/config/version", ""),
		"Godot %s" % Engine.get_version_info().get("string", ""),
		"Système : %s %s (%s)" % [OS.get_name(), OS.get_version(), OS.get_model_name()],
		"Processeur : %s, %d cœurs" % [OS.get_processor_name(), OS.get_processor_count()],
		"Rendu : %s" % RenderingServer.get_video_adapter_name(),
		"Jeux : %d sur %d consoles" % [Bibliotheque.nombre_total(), Bibliotheque.consoles().size()],
		"Date : %s" % Time.get_datetime_string_from_system(),
	]))
	for nom: String in DirAccess.get_files_at("res://data"):
		if nom.begins_with("emulateurs_") and nom.ends_with(".json"):
			_ajouter(zip, "data/" + nom, FileAccess.get_file_as_string("res://data/" + nom))
	zip.close()
	return chemin


static func _ajouter(zip: ZIPPacker, nom: String, texte: String) -> void:
	zip.start_file(nom)
	zip.write_file(texte.to_utf8_buffer())
	zip.close_file()


# Clés dont la valeur n'a rien à faire dans un rapport.
const CLES_SECRETES: PackedStringArray = ["mot_de_passe", "password", "pass", "passe", "jeton", "token", "cle_api", "api_key", "identifiant", "utilisateur", "login", "devid", "devpassword", "ssid"]


## Copie des réglages sans secrets (récursif).
static func nettoyer(valeur: Variant) -> Variant:
	if valeur is Dictionary:
		var copie: Dictionary = {}
		for cle: Variant in valeur:
			var c: String = String(cle).to_lower()
			var secret: bool = c == "cle"
			for s: String in CLES_SECRETES:
				if c.contains(s):
					secret = true
					break
			copie[cle] = "(masqué)" if secret else nettoyer(valeur[cle])
		return copie
	if valeur is Array:
		return (valeur as Array).map(func(v: Variant) -> Variant: return nettoyer(v))
	return valeur


## Journal : paramètres d'URL sensibles masqués (ssid=, sspassword=, devpassword=…).
static func masquer(texte: String) -> String:
	# Valeur : jusqu'au prochain « & », guillemet ou blanc.
	var re := RegEx.create_from_string("(?i)((?:ss)?(?:password|passwd|pass|ssid|devid|devpassword|token|jeton)=)[^&\" \t\n]+")
	# RetroAchievements : utilisateur (z, u) et clé d'API (y) passent dans l'URL.
	var ra := RegEx.create_from_string("([?&](?:y|z|u)=)[^&\" \t\n]+")
	return ra.sub(re.sub(texte, "$1(masqué)", true), "$1(masqué)", true)


# Orphelin : pas utilisé par une fiche, et soit remplacé (même nom, autre
# extension, déjà noté), soit d'un jeu qui n'est plus dans la bibliothèque.
static func _orphelin(cle: String, console: String, references: Dictionary) -> bool:
	if references.has(cle):
		return false
	if references.has("remplace:" + cle.get_basename()):
		return true
	return not references.has("jeu:%s/%s" % [console, cle.get_file().get_basename()])
