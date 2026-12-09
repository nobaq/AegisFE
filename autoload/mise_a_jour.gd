extends Node
## Mises à jour d'AegisFE : vérifie une fois par jour la dernière version publiée
## sur GitHub (data/mise_a_jour.json). Sous Windows, l'installation se fait en
## un appui : l'exécutable est téléchargé, remplacé, puis l'appli redémarre.
## Sur Android, la page de la version s'ouvre (l'installation d'un APK passe
## toujours par l'utilisateur).
# Rien ne s'installe sans un appui de l'utilisateur.

signal etat_change

const REGLAGES: String = "res://data/mise_a_jour.json"
const ETAT: String = "mise_a_jour.json"
const INTERVALLE_S: int = 86400

var _http: HTTPRequest
var _reglages: Dictionary = {}
## Dernière version publiée : {version, notes, page, fichier} ; vide si aucune plus récente.
var _disponible: Dictionary = {}
var _message: String = ""
var _en_cours: bool = false
## Avancement ou erreur de l'installation (affiché sous la version disponible).
var _message_installation: String = ""
var _suivi: Timer
var _taille_attendue: int = 0


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 30.0
	# Fil à part et gros morceaux : le téléchargement ne dépend pas du rythme
	# d'affichage (ralenti quand l'appli est au repos).
	_http.use_threads = true
	_http.download_chunk_size = 1 << 20
	add_child(_http)
	# Pourcentage du téléchargement, mis à jour chaque seconde.
	_suivi = Timer.new()
	_suivi.wait_time = 1.0
	_suivi.timeout.connect(_sur_suivi)
	add_child(_suivi)
	var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))
	_reglages = lu if lu is Dictionary else {}
	_nettoyer_ancien()
	_verifier_si_besoin.call_deferred()


static func version_actuelle() -> String:
	return String(ProjectSettings.get_setting("application/config/version", "0.0.0"))


## Vrai si a est une version plus récente que b (« v1.2.10 » > « 1.2.9 »).
static func plus_recente(a: String, b: String) -> bool:
	var pa: PackedStringArray = a.trim_prefix("v").trim_prefix("V").split(".")
	var pb: PackedStringArray = b.trim_prefix("v").trim_prefix("V").split(".")
	for i: int in maxi(pa.size(), pb.size()):
		var x: int = pa[i].to_int() if i < pa.size() else 0
		var y: int = pb[i].to_int() if i < pb.size() else 0
		if x != y:
			return x > y
	return false


func disponible() -> Dictionary:
	return _disponible


func message() -> String:
	return _message


func en_cours() -> bool:
	return _en_cours


func message_installation() -> String:
	return _message_installation


## Installation en un appui possible : exécutable exporté sous Windows.
func installable() -> bool:
	return OS.get_name() == "Windows" and OS.has_feature("template") and not String(_disponible.get("fichier", "")).is_empty()


func _verifier_si_besoin() -> void:
	if Config.dossier_donnees.is_empty() or Config.mode_demo:
		return
	var etat: Variant = Fichiers.lire_json(Config.chemin_donnees(ETAT))
	if etat is Dictionary and Time.get_unix_time_from_system() - float(etat.get("verifie", 0)) < INTERVALLE_S:
		# Vérifiée depuis moins d'un jour : on garde le résultat noté.
		var d: Variant = etat.get("disponible", {})
		if d is Dictionary and plus_recente(String(d.get("version", "")), version_actuelle()):
			_disponible = d
			etat_change.emit()
		return
	verifier()


## Demande la dernière version publiée.
func verifier() -> void:
	var depot: String = String(_reglages.get("depot", ""))
	if depot.is_empty() or _en_cours:
		return
	_en_cours = true
	_message = tr("Recherche d'une mise à jour…")
	etat_change.emit()
	_http.download_file = ""
	_http.request_completed.connect(_sur_reponse, CONNECT_ONE_SHOT)
	if _http.request("https://api.github.com/repos/%s/releases/latest" % depot,
			["User-Agent: AegisFE", "Accept: application/vnd.github+json"]) != OK:
		_http.request_completed.disconnect(_sur_reponse)
		_fin(tr("Connexion impossible pour chercher une mise à jour."))


func _sur_reponse(resultat: int, code: int, _entetes: PackedStringArray, corps: PackedByteArray) -> void:
	if resultat != HTTPRequest.RESULT_SUCCESS:
		_fin(tr("Pas de connexion : mise à jour non vérifiée."))
		return
	if code == 404:
		_noter({})
		_fin(tr("Aucune version publiée pour l'instant."))
		return
	var d: Variant = JSON.parse_string(corps.get_string_from_utf8())
	if code != 200 or not d is Dictionary:
		_fin(tr("Réponse inattendue de GitHub (%d).") % code)
		return
	var version: String = String(d.get("tag_name", "")).trim_prefix("v")
	if not plus_recente(version, version_actuelle()):
		_noter({})
		_fin(tr("AegisFE est à jour (version %s).") % version_actuelle())
		return
	# Fichier à télécharger selon le système.
	var voulu: String = String(_reglages.get("fichier_windows" if OS.get_name() == "Windows" else "fichier_android", ""))
	var fichier: String = ""
	var taille: int = 0
	for asset: Variant in d.get("assets", []):
		if asset is Dictionary and String(asset.get("name", "")) == voulu:
			fichier = String(asset.get("browser_download_url", ""))
			taille = int(asset.get("size", 0))
	var dispo: Dictionary = {"version": version, "notes": String(d.get("body", "")).left(600),
		"page": String(d.get("html_url", "")), "fichier": fichier, "taille": taille}
	_noter(dispo)
	_disponible = dispo
	Journal.info("Mise à jour disponible : %s" % version)
	_fin(tr("Version %s disponible.") % version)


func _noter(dispo: Dictionary) -> void:
	_disponible = {}
	Fichiers.ecrire_json(Config.chemin_donnees(ETAT), {"verifie": int(Time.get_unix_time_from_system()), "disponible": dispo})


func _fin(texte: String) -> void:
	_en_cours = false
	_message = texte
	etat_change.emit()


## Windows : télécharge puis remplace l'exécutable et redémarre. Ailleurs : ouvre la page.
func installer() -> void:
	if _disponible.is_empty() or _en_cours:
		return
	if not installable():
		OS.shell_open(String(_disponible.get("page", "")))
		return
	var dossier: String = Config.chemin_donnees("mises_a_jour")
	DirAccess.make_dir_recursive_absolute(dossier)
	var cible: String = dossier.path_join("AegisFE-%s.exe" % _disponible["version"])
	_en_cours = true
	_taille_attendue = int(_disponible.get("taille", 0))
	_message_installation = tr("Téléchargement de la version %s…") % _disponible["version"]
	Journal.info("Téléchargement de la mise à jour %s" % _disponible["version"])
	etat_change.emit()
	_http.download_file = cible
	# L'exécutable pèse plus de 100 Mo : pas de délai maximal pendant le téléchargement
	# (le délai de 30 s porte sur toute la requête et le coupait à coup sûr).
	_http.timeout = 0.0
	_suivi.start()
	_http.request_completed.connect(func(resultat: int, code: int, _e: PackedStringArray, _c: PackedByteArray) -> void:
		_suivi.stop()
		_http.download_file = ""
		_http.timeout = 30.0
		var recu: int = 0
		var lu: FileAccess = FileAccess.open(cible, FileAccess.READ)
		if lu != null:
			recu = lu.get_length()
			lu.close()
		if resultat != HTTPRequest.RESULT_SUCCESS or code != 200 or (_taille_attendue > 0 and recu != _taille_attendue):
			DirAccess.remove_absolute(cible)
			Journal.erreur("Mise à jour : téléchargement interrompu (résultat %d, code %d, %d octets sur %d)" % [resultat, code, recu, _taille_attendue])
			_echec(tr("Téléchargement interrompu. Réessayez plus tard."))
			return
		_remplacer(cible), CONNECT_ONE_SHOT)
	if _http.request(String(_disponible["fichier"]), ["User-Agent: AegisFE"]) != OK:
		_suivi.stop()
		_http.timeout = 30.0
		_echec(tr("Connexion impossible pour télécharger la mise à jour."))


func _sur_suivi() -> void:
	if _taille_attendue <= 0:
		return
	var pourcent: int = mini(int(100.0 * _http.get_downloaded_bytes() / _taille_attendue), 100)
	_message_installation = tr("Téléchargement de la version %s : %d %%") % [_disponible["version"], pourcent]
	etat_change.emit()


func _echec(texte: String) -> void:
	_message_installation = texte
	_fin(texte)


# Windows laisse renommer un exécutable en cours d'exécution : l'ancien devient
# AegisFE.exe.ancien (effacé au prochain démarrage), le nouveau prend sa place.
func _remplacer(nouveau: String) -> void:
	var exe: String = OS.get_executable_path()
	var ancien: String = exe + ".ancien"
	DirAccess.remove_absolute(ancien)
	if DirAccess.rename_absolute(exe, ancien) != OK:
		Journal.erreur("Mise à jour : renommage de %s impossible" % exe)
		_echec(tr("Remplacement impossible : fermez AegisFE et remplacez %s par le fichier téléchargé (%s).") % [exe, nouveau])
		return
	if DirAccess.copy_absolute(nouveau, exe) != OK:
		DirAccess.rename_absolute(ancien, exe)
		Journal.erreur("Mise à jour : copie vers %s impossible" % exe)
		_echec(tr("Remplacement impossible ; l'ancienne version est gardée."))
		return
	DirAccess.remove_absolute(nouveau)
	Journal.info("Mise à jour installée : %s, redémarrage" % _disponible["version"])
	OS.create_process(exe, OS.get_cmdline_args())
	get_tree().quit()


func _nettoyer_ancien() -> void:
	if OS.has_feature("template"):
		var ancien: String = OS.get_executable_path() + ".ancien"
		if FileAccess.file_exists(ancien):
			DirAccess.remove_absolute(ancien)
