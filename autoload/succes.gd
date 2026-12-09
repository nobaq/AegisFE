extends Node
## Succès RetroAchievements : relie un jeu de la collection à sa fiche sur
## retroachievements.org et récupère la progression du compte (succès obtenus,
## points, badges). Lecture seule : rien n'est envoyé au site à part la demande.
# La clé d'API web est dans l'adresse des requêtes : on ne journalise jamais
# une adresse complète.

signal progression_recue(id: String, resultat: Dictionary, erreur: String)

const API: String = "https://retroachievements.org/API/"
const BADGES: String = "https://media.retroachievements.org/Badge/"
## Liste des jeux d'une console gardée une semaine avant d'être redemandée.
const DUREE_LISTE_S: int = 7 * 86400
## Progression gardée cinq minutes : rouvrir une fiche ne refait pas la demande.
const DUREE_PROGRESSION_MS: int = 5 * 60 * 1000
## Au-delà, pas d'empreinte MD5 (fichiers de disque : hachage propre au site).
const TAILLE_MD5_MAX: int = 64 * 1024 * 1024
const POSTES: int = 2

## Listes de jeux par console RetroAchievements : [{id, titres, hashes}].
var _listes: Dictionary = {}
## Rappels en attente d'une liste : id console -> Array[Callable].
var _listes_attendues: Dictionary = {}
## Jeu de la collection -> id RetroAchievements (0 : pas trouvé).
var _correspondances: Dictionary = {}
## Jeu -> {quand, resultat}.
var _progressions: Dictionary = {}
var _file: Array[Dictionary] = []
var _postes: Array[HTTPRequest] = []
var _occupes: Dictionary = {}
var _badges_attendus: Dictionary = {}


func _ready() -> void:
	for i: int in POSTES:
		var http := HTTPRequest.new()
		http.timeout = 30.0
		http.accept_gzip = true
		add_child(http)
		_postes.append(http)
	_charger_correspondances()


## Compte renseigné dans les Paramètres.
func compte_ok() -> bool:
	return not Config.ra_utilisateur.is_empty() and not Config.ra_cle.is_empty()


## Les succès ont un sens pour ce jeu et ce profil (le compte est celui des profils autorisés).
func disponible(fiche: Dictionary) -> bool:
	if not compte_ok() or fiche.is_empty() or Config.mode_demo:
		return false
	if not Profils.succes(Profils.id_actif()):
		return false
	return _id_console(Bibliotheque.console_de(fiche["id"])) > 0


static func _id_console(console: String) -> int:
	var v: Variant = Plateformes.obtenir(console).get("id_retroachievements")
	return int(v) if v != null else 0


## Demande la progression ; la réponse arrive par progression_recue.
func demander(fiche: Dictionary, forcer: bool = false) -> void:
	var id: String = fiche["id"]
	if not disponible(fiche):
		progression_recue.emit(id, {}, tr("Succès indisponibles pour ce jeu."))
		return
	var garde: Dictionary = _progressions.get(id, {})
	if not forcer and not garde.is_empty() and Time.get_ticks_msec() - int(garde["quand"]) < DUREE_PROGRESSION_MS:
		progression_recue.emit(id, garde["resultat"], "")
		return
	var console_ra: int = _id_console(Bibliotheque.console_de(id))
	_avec_liste(console_ra, func(erreur: String) -> void:
		if not erreur.is_empty():
			progression_recue.emit(id, {}, erreur)
			return
		_identifier(fiche, console_ra))


# --- Identification du jeu ---

func _identifier(fiche: Dictionary, console_ra: int) -> void:
	var id: String = fiche["id"]
	if int(_correspondances.get(id, 0)) > 0:
		_demander_progression(id, int(_correspondances[id]))
		return
	var liste: Array = _listes[console_ra]["jeux"]
	var chemin: String = String(fiche.get("chemin", ""))
	var titres: Array[String] = [String(fiche.get("titre", "")), String(fiche.get("fichier", "")).get_basename()]
	var console: String = Bibliotheque.console_de(id)
	# Empreinte et comparaison hors du fil principal : une ROM peut peser 64 Mo.
	WorkerThreadPool.add_task(func() -> void:
		var ra_id: int = _chercher(liste, _empreinte_rom(chemin, console), titres)
		_identifie.call_deferred(id, ra_id), false, "Succès : identification")


func _identifie(id: String, ra_id: int) -> void:
	if ra_id <= 0:
		progression_recue.emit(id, {}, tr("Ce jeu n'a pas été trouvé sur RetroAchievements (ou n'a pas de succès)."))
		return
	_correspondances[id] = ra_id
	_enregistrer_correspondances()
	_demander_progression(id, ra_id)


## Empreinte telle que RetroAchievements la calcule pour les cartouches : MD5 du
## fichier, sans l'en-tête iNES (NES) ni l'en-tête de copieur (SNES). Vide pour
## une archive ou un gros fichier.
static func _empreinte_rom(chemin: String, console: String) -> String:
	if chemin.is_empty() or chemin.get_extension().to_lower() in ["zip", "7z", "rar", "chd", "iso", "cso", "cue", "bin", "m3u"]:
		return ""
	var f := FileAccess.open(chemin, FileAccess.READ)
	if f == null or f.get_length() > TAILLE_MD5_MAX:
		return ""
	var debut: int = 0
	if console == "nes" and f.get_length() > 16:
		var entete: PackedByteArray = f.get_buffer(4)
		debut = 16 if entete == PackedByteArray([0x4E, 0x45, 0x53, 0x1A]) else 0
	elif console == "snes" and f.get_length() % 1024 == 512:
		debut = 512
	f.seek(debut)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	while f.get_position() < f.get_length():
		ctx.update(f.get_buffer(1 << 20))
	return ctx.finish().hex_encode()


## Par empreinte d'abord, sinon par titre normalisé (« Legend of Zelda, The » = « The Legend of Zelda »).
static func _chercher(liste: Array, empreinte: String, titres: Array[String]) -> int:
	if not empreinte.is_empty():
		for jeu: Dictionary in liste:
			if (jeu["hashes"] as Array).has(empreinte):
				return int(jeu["id"])
	var voulus: Array[String] = []
	for t: String in titres:
		var n: String = normaliser(t)
		if not n.is_empty() and not voulus.has(n):
			voulus.append(n)
	for jeu: Dictionary in liste:
		for t: String in jeu["titres"]:
			if voulus.has(t):
				return int(jeu["id"])
	return 0


## Titre réduit à des mots simples : sans accents, ponctuation, régions ni article en tête.
static func normaliser(titre: String) -> String:
	var t: String = titre.to_lower()
	var re := RegEx.create_from_string("\\([^)]*\\)|\\[[^\\]]*\\]")
	t = re.sub(t, "", true)
	# « Legend of Zelda, The: A Link… » -> « the legend of zelda: a link… »
	var re_article := RegEx.create_from_string("^(.*?), (the|a|an|le|la|les)\\b(.*)$")
	var m: RegExMatch = re_article.search(t)
	if m != null:
		t = m.get_string(2) + " " + m.get_string(1) + m.get_string(3)
	for paire: Array in [["àâä", "a"], ["éèêë", "e"], ["îï", "i"], ["ôö", "o"], ["ùûü", "u"], ["ç", "c"], ["&", " and "]]:
		for c: String in paire[0]:
			t = t.replace(c, paire[1])
	t = RegEx.create_from_string("[^a-z0-9]+").sub(t, " ", true).strip_edges()
	for article: String in ["the ", "a ", "le ", "la ", "les "]:
		if t.begins_with(article):
			t = t.substr(article.length())
			break
	return t


# --- Liste des jeux d'une console ---

func _chemin_liste(console_ra: int) -> String:
	return Config.chemin_donnees("cache/retroachievements/console_%d.json" % console_ra)


func _avec_liste(console_ra: int, rappel: Callable) -> void:
	if _listes.has(console_ra):
		rappel.call("")
		return
	# Sur disque et récente : pas de requête.
	var chemin: String = _chemin_liste(console_ra)
	if FileAccess.file_exists(chemin) and Time.get_unix_time_from_system() - FileAccess.get_modified_time(chemin) < DUREE_LISTE_S:
		var lue: Variant = JSON.parse_string(FileAccess.get_file_as_string(chemin))
		if lue is Array:
			_listes[console_ra] = {"jeux": _preparer_liste(lue)}
			rappel.call("")
			return
	if _listes_attendues.has(console_ra):
		_listes_attendues[console_ra].append(rappel)
		return
	_listes_attendues[console_ra] = [rappel]
	_requete("API_GetGameList.php", {"i": console_ra, "f": 1, "h": 1}, func(donnees: Variant, erreur: String) -> void:
		if erreur.is_empty() and not donnees is Array:
			erreur = tr("Réponse inattendue de RetroAchievements.")
		if erreur.is_empty():
			DirAccess.make_dir_recursive_absolute(chemin.get_base_dir())
			var f := FileAccess.open(chemin, FileAccess.WRITE)
			if f != null:
				f.store_string(JSON.stringify(donnees))
				f.close()
			_listes[console_ra] = {"jeux": _preparer_liste(donnees)}
		for r: Callable in _listes_attendues[console_ra]:
			r.call(erreur)
		_listes_attendues.erase(console_ra))


## Garde l'id, les titres normalisés (« A | B » donne deux titres) et les empreintes.
static func _preparer_liste(brute: Array) -> Array:
	var jeux: Array = []
	for j: Variant in brute:
		if not j is Dictionary:
			continue
		var titre: String = String(j.get("Title", ""))
		# Hacks, démos et sous-ensembles : jamais le jeu de la collection.
		if titre.begins_with("~") or titre.contains("[Subset"):
			continue
		var titres: Array[String] = []
		for morceau: String in titre.split(" | "):
			var n: String = normaliser(morceau)
			if not n.is_empty():
				titres.append(n)
		var hashes: Array = []
		for h: Variant in j.get("Hashes", []):
			hashes.append(String(h).to_lower())
		jeux.append({"id": int(j.get("ID", 0)), "titres": titres, "hashes": hashes})
	return jeux


# --- Progression ---

func _demander_progression(id: String, ra_id: int) -> void:
	_requete("API_GetGameInfoAndUserProgress.php", {"g": ra_id, "u": Config.ra_utilisateur}, func(donnees: Variant, erreur: String) -> void:
		if erreur.is_empty() and not donnees is Dictionary:
			erreur = tr("Réponse inattendue de RetroAchievements.")
		if not erreur.is_empty():
			progression_recue.emit(id, {}, erreur)
			return
		var resultat: Dictionary = lire_progression(donnees, ra_id)
		_progressions[id] = {"quand": Time.get_ticks_msec(), "resultat": resultat}
		progression_recue.emit(id, resultat, ""))


## Réponse du site -> {ra_id, titre, total, obtenus, points_total, points_obtenus, succes: [...]}.
## Les succès obtenus d'abord (le plus récent en tête), puis les autres dans l'ordre du site.
static func lire_progression(d: Dictionary, ra_id: int) -> Dictionary:
	var liste: Array[Dictionary] = []
	var points_total: int = 0
	var points_obtenus: int = 0
	var brutes: Variant = d.get("Achievements", {})
	if brutes is Dictionary:
		for a: Variant in (brutes as Dictionary).values():
			if not a is Dictionary:
				continue
			var date: String = String(a.get("DateEarnedHardcore", "") if a.get("DateEarnedHardcore") != null else "")
			if date.is_empty() and a.get("DateEarned") != null:
				date = String(a["DateEarned"])
			var points: int = int(a.get("Points", 0))
			points_total += points
			if not date.is_empty():
				points_obtenus += points
			liste.append({
				"titre": String(a.get("Title", "")), "description": String(a.get("Description", "")),
				"points": points, "badge": String(a.get("BadgeName", "")),
				"obtenu": not date.is_empty(), "date": date, "ordre": int(a.get("DisplayOrder", 0)),
			})
	liste.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		if x["obtenu"] != y["obtenu"]:
			return x["obtenu"]
		if x["obtenu"]:
			return String(x["date"]) > String(y["date"])
		return int(x["ordre"]) < int(y["ordre"]))
	var obtenus: int = 0
	for a: Dictionary in liste:
		if a["obtenu"]:
			obtenus += 1
	return {
		"ra_id": ra_id, "titre": String(d.get("Title", "")), "total": liste.size(), "obtenus": obtenus,
		"points_total": points_total, "points_obtenus": points_obtenus, "succes": liste,
	}


# --- Badges (images mises en cache, jamais retéléchargées) ---

func badge(nom: String, rappel: Callable) -> void:
	if nom.is_empty() or not nom.is_valid_filename():
		rappel.call(null)
		return
	var relatif: String = "medias/retroachievements/%s.png" % nom
	var chemin: String = Config.chemin_donnees(relatif)
	if FileAccess.file_exists(chemin):
		Scraper.texture(relatif, rappel)
		return
	if _badges_attendus.has(nom):
		_badges_attendus[nom].append(rappel)
		return
	_badges_attendus[nom] = [rappel]
	DirAccess.make_dir_recursive_absolute(chemin.get_base_dir())
	_file.append({"url": BADGES + nom + ".png", "fichier": chemin, "rappel": func(_d: Variant, erreur: String) -> void:
		for r: Callable in _badges_attendus[nom]:
			if erreur.is_empty():
				Scraper.texture(relatif, r)
			else:
				r.call(null)
		_badges_attendus.erase(nom)})
	_servir()


# --- Requêtes ---

func _requete(point: String, parametres: Dictionary, rappel: Callable) -> void:
	var morceaux: PackedStringArray = ["y=" + Config.ra_cle.uri_encode()]
	for cle: String in parametres:
		morceaux.append("%s=%s" % [cle, str(parametres[cle]).uri_encode()])
	_file.append({"url": API + point + "?" + "&".join(morceaux), "point": point, "rappel": rappel})
	_servir()


func _servir() -> void:
	for http: HTTPRequest in _postes:
		if _file.is_empty():
			return
		if _occupes.has(http):
			continue
		var tache: Dictionary = _file.pop_front()
		_occupes[http] = tache
		http.download_file = String(tache.get("fichier", ""))
		http.request_completed.connect(_termine.bind(http), CONNECT_ONE_SHOT)
		var erreur: Error = http.request(tache["url"], ["User-Agent: AegisFE"])
		if erreur != OK:
			http.request_completed.disconnect(_termine)
			_occupes.erase(http)
			(tache["rappel"] as Callable).call(null, tr("Connexion à RetroAchievements impossible."))


func _termine(resultat: int, code: int, _entetes: PackedStringArray, corps: PackedByteArray, http: HTTPRequest) -> void:
	var tache: Dictionary = _occupes.get(http, {})
	_occupes.erase(http)
	var rappel: Callable = tache.get("rappel", Callable())
	var erreur: String = ""
	var donnees: Variant = null
	if resultat != HTTPRequest.RESULT_SUCCESS:
		erreur = tr("RetroAchievements ne répond pas. Vérifiez la connexion à Internet.")
	elif code == 401 or code == 403:
		erreur = tr("Compte RetroAchievements refusé : vérifiez le nom et la clé d'API web dans les Paramètres.")
	elif code != 200:
		erreur = tr("RetroAchievements a renvoyé une erreur (%d).") % code
	elif not tache.has("fichier"):
		donnees = JSON.parse_string(corps.get_string_from_utf8())
	if not erreur.is_empty():
		Journal.erreur("RetroAchievements : %s (%s)" % [erreur, tache.get("point", "badge")])
		if tache.has("fichier"):
			DirAccess.remove_absolute(String(tache["fichier"]))
	if rappel.is_valid():
		rappel.call(donnees, erreur)
	_servir()


# --- Correspondances mémorisées ---

func _chemin_correspondances() -> String:
	return Config.chemin_donnees("cache/retroachievements/correspondances.json")


func _charger_correspondances() -> void:
	if Config.dossier_donnees.is_empty():
		return
	var chemin: String = _chemin_correspondances()
	if FileAccess.file_exists(chemin):
		var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(chemin))
		if lu is Dictionary:
			_correspondances = lu


func _enregistrer_correspondances() -> void:
	var chemin: String = _chemin_correspondances()
	DirAccess.make_dir_recursive_absolute(chemin.get_base_dir())
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_correspondances, "\t"))
		f.close()
