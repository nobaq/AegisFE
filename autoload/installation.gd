extends Node
## Installation guidée des émulateurs (Windows) : dernière version officielle
## (dépôt GitHub de l'émulateur, data/installations_windows.json), téléchargée
## puis décompressée en version portable dans le dossier des émulateurs, sur H:.
## Rien ne se télécharge sans que l'utilisateur ait vu le nom, la taille et la
## source du fichier, puis confirmé.

signal etat_change(profil: String)

const CATALOGUE: String = "res://data/installations_windows.json"

var _catalogue: Dictionary = {}
var _http: HTTPRequest
## Profil en cours : {profil, console, etape, message, version?, fichier?, url?, taille?}
var _en_cours: Dictionary = {}


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 0.0
	add_child(_http)
	var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOGUE))
	_catalogue = lu if lu is Dictionary else {}


## Fiche d'installation d'un profil d'émulateur, ou {} si rien n'est prévu.
func fiche(profil: String) -> Dictionary:
	if Lanceur.systeme() != "windows":
		return {}
	var f: Variant = _catalogue.get(profil)
	return f if f is Dictionary else {}


func etat() -> Dictionary:
	return _en_cours


func occupe() -> bool:
	return not _en_cours.is_empty() and _en_cours.get("etape") in ["recherche", "telechargement", "decompression"]


## Dossier où l'émulateur sera installé : celui que prévoit son profil ({emus}/<console>/…).
func dossier_cible(console: String, profil: String) -> String:
	if Config.dossiers_emulateurs.is_empty():
		return ""
	var exe: String = String(Lanceur.regle(console, profil, "exe") if Lanceur.regle(console, profil, "exe") != null else "")
	var racine: String = racine_installation(Config.dossiers_emulateurs)
	if exe.begins_with("{emus}/"):
		return Fichiers.normaliser_chemin(racine.path_join(exe.trim_prefix("{emus}/").get_base_dir()))
	return Fichiers.normaliser_chemin(racine.path_join(console))


## Dossier qui reçoit les émulateurs installés : le premier dossier d'émulateurs
## « général ». Un dossier qui contient lui-même un exécutable est celui d'un seul
## émulateur (ex. PCSX2) : on n'y range pas les autres, on prend son parent.
static func racine_installation(dossiers: PackedStringArray) -> String:
	for dossier: String in dossiers:
		if not _contient_executable(dossier):
			return dossier
	return dossiers[0].get_base_dir() if not dossiers.is_empty() else ""


static func _contient_executable(dossier: String) -> bool:
	for fichier: String in DirAccess.get_files_at(dossier):
		if fichier.get_extension().to_lower() == "exe":
			return true
	return false


## Étape 1 : cherche la dernière version et son fichier ; l'utilisateur confirme ensuite.
func preparer(console: String, profil: String, mise_a_jour: bool = false) -> void:
	var f: Dictionary = fiche(profil)
	if f.is_empty() or occupe():
		return
	if not f.has("depot"):
		OS.shell_open(String(f.get("page", "")))
		_en_cours = {"profil": profil, "console": console, "etape": "page", "message": tr("Page officielle de %s ouverte : téléchargez-le et indiquez son exécutable.") % f["nom"]}
		etat_change.emit(profil)
		return
	if Config.dossiers_emulateurs.is_empty():
		# Aucun dossier d'émulateurs (nouvel utilisateur) : on en crée un dans le
		# dossier de données, plutôt que de renvoyer vers un réglage qui n'existe plus.
		var dossier: String = Config.chemin_donnees("emulateurs")
		DirAccess.make_dir_recursive_absolute(dossier)
		var erreur: String = Config.ajouter_dossier_emulateurs(dossier)
		if not erreur.is_empty():
			_en_cours = {"profil": profil, "console": console, "etape": "erreur", "message": erreur}
			etat_change.emit(profil)
			return
	_en_cours = {"profil": profil, "console": console, "etape": "recherche", "mise_a_jour": mise_a_jour, "message": tr("Recherche de la dernière version de %s…") % f["nom"]}
	etat_change.emit(profil)
	_http.download_file = ""
	_http.request_completed.connect(_sur_version.bind(f), CONNECT_ONE_SHOT)
	if _http.request("https://api.github.com/repos/%s/releases/latest" % f["depot"], ["User-Agent: AegisFE", "Accept: application/vnd.github+json"]) != OK:
		_http.request_completed.disconnect(_sur_version)
		_erreur(tr("Connexion impossible."))


func _sur_version(resultat: int, code: int, _e: PackedStringArray, corps: PackedByteArray, f: Dictionary) -> void:
	if resultat != HTTPRequest.RESULT_SUCCESS or code != 200:
		_erreur(tr("Version de %s introuvable (%d). La page officielle reste disponible.") % [f["nom"], code])
		return
	var d: Variant = JSON.parse_string(corps.get_string_from_utf8())
	var choisi: Dictionary = choisir_fichier(d.get("assets", []) if d is Dictionary else [], String(f.get("fichier", "")))
	if choisi.is_empty():
		_erreur(tr("Aucun fichier Windows reconnu dans la dernière version de %s.") % f["nom"])
		return
	# Mise à jour : rien à faire si l'exécutable est plus récent que la version publiée.
	if _en_cours.get("mise_a_jour", false):
		var exe: String = Lanceur.trouver_executable(_en_cours["console"], _en_cours["profil"])
		if not exe.is_empty() and not est_plus_recente(String(d.get("published_at", "")), FileAccess.get_modified_time(exe)):
			_en_cours["etape"] = "a_jour"
			_en_cours["message"] = tr("%s est à jour (dernière version : %s).") % [f["nom"], d.get("tag_name", "")]
			etat_change.emit(_en_cours["profil"])
			return
	_en_cours.merge({"etape": "confirmation", "version": String(d.get("tag_name", "")), "fichier": choisi["nom"],
		"url": choisi["url"], "taille": choisi["taille"], "source": "github.com/" + String(f["depot"]),
		"message": tr("%s %s : %s (%s), depuis github.com/%s, installé dans %s.") % [f["nom"], d.get("tag_name", ""), choisi["nom"],
			Affichage.taille(int(choisi["taille"])), f["depot"], dossier_cible(_en_cours["console"], _en_cours["profil"])]}, true)
	etat_change.emit(_en_cours["profil"])


## Fichier de la version qui correspond au motif : {nom, url, taille} ou {}.
static func choisir_fichier(assets: Array, motif: String) -> Dictionary:
	var re := RegEx.create_from_string(motif)
	for a: Variant in assets:
		if a is Dictionary and re.search(String(a.get("name", ""))) != null:
			return {"nom": String(a["name"]), "url": String(a.get("browser_download_url", "")), "taille": int(a.get("size", 0))}
	return {}


## Étape 2 (après confirmation) : téléchargement, décompression, mode portable.
func installer() -> void:
	if _en_cours.get("etape") != "confirmation":
		return
	var dossier: String = Config.chemin_donnees("telechargements")
	DirAccess.make_dir_recursive_absolute(dossier)
	var archive: String = dossier.path_join(String(_en_cours["fichier"]))
	_en_cours["archive"] = archive
	_en_cours["etape"] = "telechargement"
	_en_cours["message"] = tr("Téléchargement de %s…") % _en_cours["fichier"]
	etat_change.emit(_en_cours["profil"])
	_http.download_file = archive
	_http.request_completed.connect(_sur_telechargement, CONNECT_ONE_SHOT)
	if _http.request(String(_en_cours["url"]), ["User-Agent: AegisFE"]) != OK:
		_http.request_completed.disconnect(_sur_telechargement)
		_erreur(tr("Connexion impossible."))


func progression() -> float:
	if _en_cours.get("etape") != "telechargement" or int(_en_cours.get("taille", 0)) <= 0:
		return -1.0
	return clampf(float(_http.get_downloaded_bytes()) / int(_en_cours["taille"]), 0.0, 1.0)


func annuler() -> void:
	if _en_cours.get("etape") == "telechargement":
		_http.cancel_request()
		DirAccess.remove_absolute(String(_en_cours.get("archive", "")))
	var profil: String = String(_en_cours.get("profil", ""))
	_en_cours = {}
	etat_change.emit(profil)


func _sur_telechargement(resultat: int, code: int, _e: PackedStringArray, _c: PackedByteArray) -> void:
	_http.download_file = ""
	var archive: String = String(_en_cours.get("archive", ""))
	if resultat != HTTPRequest.RESULT_SUCCESS or code != 200:
		DirAccess.remove_absolute(archive)
		_erreur(tr("Téléchargement interrompu (%d). Réessayez plus tard.") % code)
		return
	_en_cours["etape"] = "decompression"
	_en_cours["message"] = tr("Décompression…")
	etat_change.emit(_en_cours["profil"])
	var cible: String = dossier_cible(_en_cours["console"], _en_cours["profil"])
	var profil: String = _en_cours["profil"]
	WorkerThreadPool.add_task(func() -> void:
		var erreur: String = decompresser(archive, cible)
		_fin_installation.call_deferred(profil, cible, erreur), false, "Installation d'un émulateur")


## Décompresse avec tar (fourni par Windows 10 et 11 : ZIP et 7z). Renvoie une erreur ou "".
static func decompresser(archive: String, cible: String) -> String:
	DirAccess.make_dir_recursive_absolute(cible)
	var sortie: Array = []
	var tar: String = OS.get_environment("SystemRoot").path_join("System32/tar.exe")
	if not FileAccess.file_exists(tar):
		tar = "tar"
	var code: int = OS.execute(tar, ["-xmf", archive.replace("/", "\\"), "-C", cible.replace("/", "\\")], sortie, true)
	if code != 0:
		return TranslationServer.translate("Décompression impossible (%d) : %s") % [code, "".join(sortie).strip_edges().left(200)]
	return ""


func _fin_installation(profil: String, cible: String, erreur: String) -> void:
	DirAccess.remove_absolute(String(_en_cours.get("archive", "")))
	if not erreur.is_empty():
		_erreur(erreur)
		return
	var console: String = _en_cours["console"]
	var f: Dictionary = fiche(profil)
	# L'archive peut contenir un sous-dossier : on retrouve l'exécutable.
	Config.definir_executable(console, profil, "")
	var exe: String = Lanceur.trouver_executable(console, profil)
	if exe.is_empty():
		_erreur(tr("Installé dans %s, mais l'exécutable n'a pas été trouvé : indiquez-le avec « Choisir l'exécutable… ».") % cible)
		return
	# Mode portable : réglages et sauvegardes restent dans le dossier de l'émulateur.
	for nom: String in f.get("portable", []):
		var chemin: String = exe.get_base_dir().path_join(nom)
		if not FileAccess.file_exists(chemin):
			var fichier := FileAccess.open(chemin, FileAccess.WRITE)
			if fichier != null:
				fichier.close()
	for nom: String in f.get("dossiers_portables", []):
		DirAccess.make_dir_recursive_absolute(exe.get_base_dir().path_join(nom))
	Journal.info("Émulateur installé : %s %s dans %s" % [f.get("nom", profil), _en_cours.get("version", ""), exe])
	_en_cours["etape"] = "fini"
	_en_cours["message"] = tr("%s est installé : %s") % [f.get("nom", profil), exe]
	etat_change.emit(profil)


func _erreur(message: String) -> void:
	_en_cours["etape"] = "erreur"
	_en_cours["message"] = message
	Journal.erreur("Installation : %s" % message)
	etat_change.emit(String(_en_cours.get("profil", "")))


## Mise à jour possible : l'exécutable est dans le dossier que gère l'installation
## guidée (on y redécompresse la nouvelle version, même structure).
func peut_mettre_a_jour(console: String, profil: String) -> bool:
	if not fiche(profil).has("depot"):
		return false
	var exe: String = Lanceur.trouver_executable(console, profil)
	var cible: String = dossier_cible(console, profil)
	return not exe.is_empty() and not cible.is_empty() and Fichiers.normaliser_chemin(exe).to_lower().begins_with(cible.to_lower() + "/")


## Version publiée (date ISO de GitHub) plus récente que l'exécutable (horodatage Unix) ?
## Une marge d'un jour évite de proposer la version déjà installée.
static func est_plus_recente(publiee: String, mtime_exe: int) -> bool:
	if publiee.is_empty():
		return false
	var t: int = Time.get_unix_time_from_datetime_string(publiee.trim_suffix("Z"))
	return t > mtime_exe + 86400
