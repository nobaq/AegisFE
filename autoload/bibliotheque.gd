extends Node
## Fiches de jeux : scan des dossiers de ROMs, favoris, temps de jeu, statut, recherche.
# Les fiches vivent dans <données>/jeux/<console>.json. Le scan tourne dans un
# fil secondaire et n'écrit jamais dans les dossiers de ROMs.

signal jeu_modifie(id: String)
## Contenu de la bibliothèque remplacé (chargement, scan).
signal bibliotheque_changee
signal scan_progression(fait: int, total: int, console: String)
signal scan_termine(nb_jeux: int, nb_consoles: int)

const CHEMIN_EXEMPLE: String = "res://data/exemple_bibliotheque.json"
const DOSSIER_JEUX: String = "jeux"
## Champs propres au profil (voir Profils.DEFAUTS) : jamais écrits dans les fiches.
## Longueur maximale du petit mot laissé sur un jeu.
const AVIS_MAX: int = 280
const CHAMPS_PROFIL: Array[String] = ["favori", "statut", "temps_jeu_s", "derniere_session", "etat_reprise", "note", "avis"]
# Emplacements habituels d'un dossier de ROMs, cherchés à la racine de chaque
# lecteur (Windows) ou du dossier personnel (Linux) pour l'assistant.
const CANDIDATS_ROMS: Array = [
	"Emulateurs/Roms", "Roms", "Emulation/roms", "Emulation/ROMs", "RetroBat/roms",
	"ES-DE/ROMs", "RetroPie/roms", "Jeux/Roms", "Retro/Roms",
]

var _jeux_par_console: Dictionary = {}
var _par_id: Dictionary = {}
var _cles_recherche: Dictionary = {}
## Identifiants dans l'ordre alphabétique des titres : la recherche sort ses
## résultats déjà triés, sans retri à chaque frappe.
var _ordre_recherche: Array[String] = []
## Dernière recherche : une saisie qui la prolonge ne parcourt que ses résultats.
var _derniere_recherche: String = ""
var _derniers_trouves: Array[String] = []
var _tache: int = -1
var _scan_en_cours: bool = false


func _ready() -> void:
	Profils.profil_change.connect(_sur_profil_change)
	charger()


# --- Profils ---
# Favoris, statut, temps de jeu et dernière session appartiennent au profil actif :
# ils sont recopiés dans les fiches en mémoire, et jamais écrits dans jeux/<console>.json.

func _appliquer_profil() -> void:
	if not Profils.gere():
		return
	if Profils.a_migrer():
		Profils.adopter(_par_id.values())
	for fiche: Dictionary in _par_id.values():
		fiche.merge(Profils.donnees_jeu(fiche["id"]), true)


func _sur_profil_change() -> void:
	_appliquer_profil()
	bibliotheque_changee.emit()


## Enregistre un changement des champs du profil (favori, statut, temps de jeu).
func _memoriser_perso(fiche: Dictionary) -> void:
	Profils.memoriser(fiche)


## Fiches telles qu'écrites sur disque : sans les champs propres au profil.
static func _pour_disque(liste: Array) -> Array:
	var resultat: Array = []
	for fiche: Variant in liste:
		if fiche is Dictionary:
			var copie: Dictionary = fiche.duplicate()
			for champ: String in CHAMPS_PROFIL:
				copie.erase(champ)
			resultat.append(copie)
	return resultat


# --- Lecture ---

## Consoles qui ont au moins un jeu, dans l'ordre du catalogue.
func consoles() -> Array[String]:
	var resultat: Array[String] = []
	for p: Dictionary in Plateformes.toutes():
		var id: String = p["id"]
		if not _jeux_par_console.get(id, []).is_empty():
			resultat.append(id)
	return resultat


func jeux(console: String) -> Array[Dictionary]:
	var liste: Array[Dictionary] = []
	liste.assign(_jeux_par_console.get(console, []))
	return liste


func nombre_jeux(console: String) -> int:
	return _jeux_par_console.get(console, []).size()


func nombre_total() -> int:
	return _par_id.size()


func jeu(id: String) -> Dictionary:
	return _par_id.get(id, {})


func console_de(id: String) -> String:
	return id.get_slice("/", 0)


func favoris() -> Array[Dictionary]:
	var liste: Array[Dictionary] = []
	for fiche: Dictionary in _par_id.values():
		if fiche["favori"]:
			liste.append(fiche)
	liste.sort_custom(trier_par_titre)
	return liste


## Un jeu tiré au sort, de préférence parmi ceux jamais lancés par le profil.
func jeu_au_hasard() -> Dictionary:
	var jamais: Array[Dictionary] = []
	var tous: Array[Dictionary] = []
	for liste: Array in _jeux_par_console.values():
		for fiche: Dictionary in liste:
			tous.append(fiche)
			if fiche["statut"] == "jamais":
				jamais.append(fiche)
	var choix: Array[Dictionary] = jamais if not jamais.is_empty() else tous
	return {} if choix.is_empty() else choix[randi_range(0, choix.size() - 1)]


## Jeux déjà lancés, du plus récent au plus ancien.
func recents(limite: int = 20) -> Array[Dictionary]:
	var liste: Array[Dictionary] = []
	for fiche: Dictionary in _par_id.values():
		if fiche["derniere_session"] != null:
			liste.append(fiche)
	liste.sort_custom(trier_par_session)
	return liste.slice(0, limite)


## Jeux d'un statut donné (jamais, en-cours, termine), par ordre alphabétique.
func par_statut(statut: String) -> Array[Dictionary]:
	var liste: Array[Dictionary] = []
	for fiche: Dictionary in _par_id.values():
		if fiche["statut"] == statut:
			liste.append(fiche)
	liste.sort_custom(trier_par_titre)
	return liste


func compter_statut(statut: String) -> int:
	var n: int = 0
	for fiche: Dictionary in _par_id.values():
		if fiche["statut"] == statut:
			n += 1
	return n


func compter_favoris() -> int:
	var n: int = 0
	for fiche: Dictionary in _par_id.values():
		if fiche["favori"]:
			n += 1
	return n


## Temps de jeu cumulé de toute la bibliothèque, en secondes.
func temps_total() -> int:
	var total: int = 0
	for fiche: Dictionary in _par_id.values():
		total += int(fiche["temps_jeu_s"])
	return total


## Tous les mots doivent apparaître (titre, fichier, console), sans tenir
## compte des accents ni de la casse. Les titres qui commencent par le premier
## mot passent devant.
func rechercher(texte: String) -> Array[Dictionary]:
	var normalise: String = AnalyseRoms.normaliser(texte)
	var mots: PackedStringArray = _sans_mots_vides(normalise.split(" ", false))
	var en_tete: Array[Dictionary] = []
	var autres: Array[Dictionary] = []
	if mots.is_empty():
		_derniere_recherche = ""
		_derniers_trouves.clear()
		return en_tete
	# « zel » puis « zeld » : seuls les jeux déjà trouvés peuvent encore correspondre.
	var candidats: Array[String] = _ordre_recherche
	if not _derniere_recherche.is_empty() and normalise.begins_with(_derniere_recherche):
		candidats = _derniers_trouves
	var trouves: Array[String] = []
	for id: String in candidats:
		var cle: String = _cles_recherche.get(id, "")
		var trouve: bool = true
		for mot: String in mots:
			if not cle.contains(mot):
				trouve = false
				break
		if trouve:
			trouves.append(id)
			if cle.begins_with(mots[0]):
				en_tete.append(_par_id[id])
			else:
				autres.append(_par_id[id])
	_derniere_recherche = normalise
	_derniers_trouves = trouves
	en_tete.append_array(autres)
	# Rien trouvé : on tolère une faute de frappe par mot (« zelad », « pokmon »).
	if en_tete.is_empty():
		en_tete = _rechercher_approche(mots)
	return en_tete


# Ordre alphabétique de toute la bibliothèque, refait quand les titres changent.
func _indexer_recherche() -> void:
	var fiches: Array = _par_id.values()
	fiches.sort_custom(trier_par_titre)
	_ordre_recherche.clear()
	for fiche: Dictionary in fiches:
		_ordre_recherche.append(fiche["id"])
	_derniere_recherche = ""
	_derniers_trouves.clear()
	_mots_recherche.clear()


func trier_par_titre(a: Dictionary, b: Dictionary) -> bool:
	return String(a["titre"]).naturalnocasecmp_to(String(b["titre"])) < 0


func trier_par_session(a: Dictionary, b: Dictionary) -> bool:
	# Dates ISO : l'ordre alphabétique est l'ordre chronologique.
	return String(a["derniere_session"]) > String(b["derniere_session"])


# --- Modification ---

func basculer_favori(id: String) -> bool:
	var fiche: Dictionary = jeu(id)
	if fiche.is_empty():
		return false
	fiche["favori"] = not fiche["favori"]
	_memoriser_perso(fiche)
	jeu_modifie.emit(id)
	return fiche["favori"]


## Choisit l'émulateur d'un jeu ("" = celui de la console par défaut).
func definir_coeur(id: String, profil: String) -> void:
	var fiche: Dictionary = jeu(id)
	if fiche.is_empty():
		return
	fiche["coeur"] = null if profil.is_empty() else profil
	_enregistrer_console(console_de(id))
	jeu_modifie.emit(id)


## Exclut un jeu des séries ScreenScraper (ou l'y réintègre). Le choix est
## gardé dans la fiche ; une recherche demandée depuis la fiche reste possible.
func definir_exclu_ss(id: String, exclu: bool) -> void:
	var fiche: Dictionary = jeu(id)
	if fiche.is_empty():
		return
	if exclu:
		fiche["ss_exclu"] = true
	else:
		fiche.erase("ss_exclu")
	_enregistrer_console(console_de(id))
	jeu_modifie.emit(id)


## Fin d'une partie : cumule la durée, date la session, passe « jamais » à « en cours ».
func enregistrer_session(id: String, duree_s: int) -> void:
	var fiche: Dictionary = jeu(id)
	if fiche.is_empty():
		return
	fiche["temps_jeu_s"] = int(fiche["temps_jeu_s"]) + maxi(duree_s, 0)
	Profils.noter_session(id, duree_s)
	fiche["derniere_session"] = Time.get_datetime_string_from_system()
	if fiche["statut"] == "jamais":
		fiche["statut"] = "en-cours"
	_memoriser_perso(fiche)
	jeu_modifie.emit(id)


## État de sauvegarde à reprendre (propre au profil).
func definir_etat_reprise(id: String, chemin: String) -> void:
	var fiche: Dictionary = jeu(id)
	if fiche.is_empty():
		return
	fiche["etat_reprise"] = chemin
	_memoriser_perso(fiche)
	jeu_modifie.emit(id)


## Note (0 à 5, 0 = aucune) et petit mot du profil actif sur ce jeu.
func definir_avis(id: String, note: int, avis: String) -> void:
	var fiche: Dictionary = jeu(id)
	if fiche.is_empty():
		return
	fiche["note"] = clampi(note, 0, 5)
	fiche["avis"] = avis.strip_edges().left(AVIS_MAX)
	_memoriser_perso(fiche)
	jeu_modifie.emit(id)


func definir_statut(id: String, statut: String) -> void:
	var fiche: Dictionary = jeu(id)
	if fiche.is_empty() or not statut in ["jamais", "en-cours", "termine"]:
		return
	fiche["statut"] = statut
	_memoriser_perso(fiche)
	jeu_modifie.emit(id)


# --- Chargement et scan ---

## Charge les fiches enregistrées du dossier de données.
func charger() -> void:
	var consoles_lues: Dictionary = {}
	if not Config.mode_demo and not Config.dossier_donnees.is_empty():
		var dossier: String = Config.chemin_donnees(DOSSIER_JEUX)
		if DirAccess.dir_exists_absolute(dossier):
			var noms: Array[String] = []
			for nom: String in DirAccess.get_files_at(dossier):
				if nom.get_extension() == "json":
					noms.append(nom)
			# Un fichier par console, lus en parallèle : le démarrage n'attend que le plus gros.
			var lus: Array = []
			lus.resize(noms.size())
			var groupe: int = WorkerThreadPool.add_group_task(func(i: int) -> void:
				lus[i] = Fichiers.lire_json(dossier.path_join(noms[i])), noms.size(), -1, true, "Lecture des fiches")
			WorkerThreadPool.wait_for_group_task_completion(groupe)
			for i: int in noms.size():
				if lus[i] is Array:
					consoles_lues[noms[i].get_basename()] = lus[i]
				else:
					Journal.erreur("Fiches illisibles, ignorées : %s" % dossier.path_join(noms[i]))
	installer(consoles_lues)
	Journal.info("Bibliothèque chargée : %d jeux sur %d consoles" % [_par_id.size(), consoles().size()])


## Bibliothèque de démonstration (tests et captures).
func charger_exemple() -> void:
	var donnees: Variant = Fichiers.lire_json(CHEMIN_EXEMPLE)
	if not donnees is Dictionary:
		Journal.erreur("Données d'exemple illisibles : %s" % CHEMIN_EXEMPLE)
		return
	var par_console: Dictionary = donnees.get("jeux", {})
	var consoles_exemple: Dictionary = {}
	for console: String in par_console:
		var liste: Array = []
		for brut: Variant in par_console[console]:
			if brut is Dictionary:
				var fiche: Dictionary = AnalyseRoms.fiche_vide(console, brut.get("fichier", ""))
				fiche.merge(brut, true)
				liste.append(fiche)
		consoles_exemple[console] = liste
	installer(consoles_exemple)


## Remplace tout le contenu : console -> liste de fiches.
func installer(par_console: Dictionary) -> void:
	_jeux_par_console.clear()
	_ratios_console.clear()
	_par_id.clear()
	_cles_recherche.clear()
	_charger_masques()
	_fiches_masquees.clear()
	for console: String in par_console:
		var liste: Array[Dictionary] = []
		for brut: Variant in par_console[console]:
			if not brut is Dictionary:
				continue
			# Les fiches lues sur disque peuvent dater d'une version plus ancienne.
			var fiche: Dictionary = AnalyseRoms.fiche_vide(console, brut.get("fichier", ""))
			fiche.merge(brut, true)
			fiche["id"] = "%s/%s" % [console, fiche["fichier"]]
			# Jeu masqué (doublon) : il reste sur le disque, mais pas dans la bibliothèque.
			if _masques.has(fiche["id"]):
				_fiches_masquees[fiche["id"]] = fiche
				continue
			if fiche["annee"] != null:
				fiche["annee"] = int(fiche["annee"])
			fiche["temps_jeu_s"] = int(fiche["temps_jeu_s"])
			liste.append(fiche)
			_par_id[fiche["id"]] = fiche
		liste.sort_custom(trier_par_titre)
		_jeux_par_console[console] = liste
	_calculer_cles_recherche()
	_appliquer_profil()
	_indexer_recherche()
	_charger_collections()
	bibliotheque_changee.emit()


func scan_en_cours() -> bool:
	return _scan_en_cours


## Lance le scan des dossiers de ROMs dans un fil secondaire.
## silencieux : scan du démarrage, la bibliothèque n'est remplacée que si des jeux
## sont apparus ou ont disparu (pas de page redessinée pour rien).
func scanner(silencieux: bool = false) -> bool:
	if _scan_en_cours or Config.mode_demo or Config.dossiers_roms.is_empty() or Config.dossier_donnees.is_empty():
		return false
	_scan_en_cours = true
	_scan_silencieux = silencieux
	var racines: PackedStringArray = Config.dossiers_roms.duplicate()
	var anciennes: Dictionary = _par_id.duplicate(true)
	anciennes.merge(_fiches_masquees.duplicate(true))
	var dossier_jeux: String = Config.chemin_donnees(DOSSIER_JEUX)
	Journal.info("Scan lancé : %s" % ", ".join(racines))
	_tache = WorkerThreadPool.add_task(_scanner_en_fond.bind(racines, anciennes, dossier_jeux), false, "Scan des ROMs")
	return true


func _scanner_en_fond(racines: PackedStringArray, anciennes: Dictionary, dossier_jeux: String) -> void:
	var analyse := AnalyseRoms.new()
	var progression := func(fait: int, total: int, console: String) -> void:
		scan_progression.emit.call_deferred(fait, total, console)
	var resultat: Dictionary = analyse.analyser(racines, anciennes, progression)
	resultat["echecs_ecriture"] = _ecrire_tout(dossier_jeux, resultat["consoles"])
	_scan_fini.call_deferred(resultat)


# Écrit une fiche par console ; les consoles disparues sont vidées, pas supprimées.
func _ecrire_tout(dossier_jeux: String, par_console: Dictionary) -> PackedStringArray:
	var echecs: PackedStringArray = []
	var a_ecrire: Dictionary = par_console.duplicate()
	if DirAccess.dir_exists_absolute(dossier_jeux):
		for nom: String in DirAccess.get_files_at(dossier_jeux):
			if nom.get_extension() == "json" and not a_ecrire.has(nom.get_basename()):
				a_ecrire[nom.get_basename()] = []
	for console: String in a_ecrire:
		var chemin: String = dossier_jeux.path_join(console + ".json")
		if not Fichiers.ecrire_json(chemin, _pour_disque(a_ecrire[console])):
			echecs.append(chemin)
	return echecs


func _scan_fini(resultat: Dictionary) -> void:
	WorkerThreadPool.wait_for_task_completion(_tache)
	_scan_en_cours = false
	if _scan_silencieux and _memes_jeux(resultat["consoles"]):
		Journal.info("Scan du démarrage : aucun changement")
		scan_termine.emit(_par_id.size(), consoles().size())
		return
	for chemin: String in resultat["echecs_ecriture"]:
		Journal.erreur("Impossible d'enregistrer : %s" % chemin)
	for dossier: String in resultat["ignores"]:
		Journal.info("Dossier non reconnu, ignoré : %s" % dossier)
	installer(resultat["consoles"])
	var nb_consoles: int = consoles().size()
	Journal.info("Scan terminé : %d jeux sur %d consoles" % [_par_id.size(), nb_consoles])
	scan_termine.emit(_par_id.size(), nb_consoles)


func _enregistrer_console(console: String) -> void:
	if Config.mode_demo or Config.dossier_donnees.is_empty():
		return
	var chemin: String = Config.chemin_donnees(DOSSIER_JEUX).path_join(console + ".json")
	var liste: Array = (_jeux_par_console.get(console, []) as Array).duplicate()
	for fiche: Dictionary in _fiches_masquees.values():
		if String(fiche["id"]).get_slice("/", 0) == console:
			liste.append(fiche)
	if not Fichiers.ecrire_json(chemin, _pour_disque(liste)):
		Journal.erreur("Impossible d'enregistrer : %s" % chemin)


## Genres dans les deux langues : « course » trouve aussi « racing », et l'inverse.
const SYNONYMES_GENRES: Array = [
	["course", "racing", "pilotage", "conduite", "driving"], ["plates formes", "plateforme", "platform", "platformer"],
	["combat", "fighting", "baston", "versus"], ["role", "rpg", "jrpg"], ["tir", "shooter", "shoot", "fps"],
	["sport", "sports", "football", "foot", "soccer", "tennis", "basket"], ["aventure", "adventure"],
	["reflexion", "puzzle", "casse tete"], ["strategie", "strategy", "tactique"], ["simulation", "simu"],
	["musique", "rythme", "music", "rhythm", "danse"], ["horreur", "horror", "survival"], ["party", "fete", "multijoueur"],
]
## Mots de chaque jeu, préparés à la première recherche tolérante.
var _mots_recherche: Dictionary = {}
## Mots sans valeur dans une recherche (« jeux de course sur PS2 »).
const MOTS_VIDES: Array[String] = ["jeu", "jeux", "de", "des", "du", "le", "la", "les", "un", "une", "sur", "the", "game", "games", "a", "et", "en", "pour"]


func _cle_recherche(console: String, fiche: Dictionary) -> String:
	var p: Dictionary = Plateformes.obtenir(console)
	var genre: String = AnalyseRoms.normaliser(String(fiche.get("genre", "")))
	var extra: PackedStringArray = []
	for groupe: Array in SYNONYMES_GENRES:
		for mot: String in groupe:
			if genre.contains(mot):
				extra.append(" ".join(PackedStringArray(groupe)))
				break
	var annee: String = str(fiche["annee"]) if fiche.get("annee") != null else ""
	return AnalyseRoms.normaliser("%s %s %s %s %s %s %s %s" % [fiche["titre"], String(fiche["fichier"]).get_file(), p.get("court", ""), p.get("nom", ""),
		p.get("sigle", ""), genre, String(fiche.get("studio", "")), annee]) + " " + " ".join(extra)


# --- Aide à l'assistant ---

## Dossiers de ROMs probables sur cette machine (au moins une console reconnue).
func detecter_dossiers_roms() -> PackedStringArray:
	var racines: PackedStringArray = []
	if OS.get_name() == "Windows":
		for i: int in DirAccess.get_drive_count():
			racines.append(DirAccess.get_drive_name(i) + "/")
	else:
		racines.append(OS.get_environment("HOME"))
	var trouves: PackedStringArray = []
	var vus: Dictionary = {}
	for racine: String in racines:
		for candidat: String in CANDIDATS_ROMS:
			var chemin: String = Fichiers.normaliser_chemin(racine.path_join(candidat))
			if vus.has(chemin.to_lower()) or not DirAccess.dir_exists_absolute(chemin):
				continue
			vus[chemin.to_lower()] = true
			if compter_consoles(chemin) > 0:
				trouves.append(chemin)
	return trouves


## Nombre de sous-dossiers reconnus comme des consoles.
func compter_consoles(dossier: String) -> int:
	var n: int = 0
	for nom: String in DirAccess.get_directories_at(dossier):
		if not Plateformes.id_pour_dossier(nom).is_empty():
			n += 1
	return n


# --- Médias ---

## Associe des médias aux jeux, par lot : {id: {type: chemin relatif aux données}}.
## Chaque console touchée n'est enregistrée qu'une fois.
func definir_medias(lot: Dictionary) -> void:
	var touchees: Dictionary = {}
	for id: String in lot:
		var fiche: Dictionary = jeu(id)
		if fiche.is_empty():
			continue
		if not fiche["medias"] is Dictionary:
			fiche["medias"] = {}
		fiche["medias"].merge(lot[id], true)
		touchees[console_de(id)] = true
	for console: String in touchees:
		_enregistrer_console(console)
		_ratios_console.erase(console)
	if not touchees.is_empty():
		bibliotheque_changee.emit()


## Nombre de jeux qui ont un média de ce type.
func compter_medias(type: String) -> int:
	var n: int = 0
	for fiche: Dictionary in _par_id.values():
		if fiche["medias"] is Dictionary and not String(fiche["medias"].get(type, "")).is_empty():
			n += 1
	return n


# --- Forme des jaquettes ---

const RATIO_DEFAUT: float = 0.72
## Écart relatif au-delà duquel une jaquette est « au format inhabituel ».
const ECART_RATIO_MAX: float = 0.2
var _ratios_console: Dictionary = {}
var _consoles_a_enregistrer: Dictionary = {}


## Forme de la jaquette d'un jeu (largeur / hauteur) : la sienne si elle est
## connue, sinon la plus courante de sa console. Sert à dimensionner les cartes
## pour qu'aucune jaquette ne laisse de bandes vides.
func ratio_jaquette(fiche: Dictionary) -> float:
	var medias: Variant = fiche.get("medias", {})
	if medias is Dictionary and medias.has("ratio"):
		return clampf(float(medias["ratio"]), 0.5, 2.0)
	return ratio_console(console_de(fiche.get("id", "")))


## Jeux dont la jaquette a une forme très différente de celle de leur console
## (portrait recadré au milieu de boîtes carrées…) : rognée à côté des autres.
func jaquettes_inhabituelles() -> Array[String]:
	var ids: Array[String] = []
	for console: String in _jeux_par_console:
		var reference: float = ratio_console(console)
		for fiche: Dictionary in _jeux_par_console[console]:
			var medias: Variant = fiche["medias"]
			if medias is Dictionary and medias.has("ratio") and absf(float(medias["ratio"]) - reference) / reference > ECART_RATIO_MAX:
				ids.append(fiche["id"])
	return ids


func ratio_console(console: String) -> float:
	if _ratios_console.has(console):
		return _ratios_console[console]
	var ratios: Array[float] = []
	for fiche: Dictionary in _jeux_par_console.get(console, []):
		if fiche["medias"] is Dictionary and fiche["medias"].has("ratio"):
			ratios.append(float(fiche["medias"]["ratio"]))
	var ratio: float = RATIO_DEFAUT
	if not ratios.is_empty():
		ratios.sort()
		ratio = clampf(ratios[floori(ratios.size() / 2.0)], 0.5, 2.0)
	_ratios_console[console] = ratio
	return ratio


## Retient la forme d'une jaquette découverte à l'affichage ; enregistrée un peu
## plus tard, en une fois, sans redessiner les pages.
func memoriser_ratio(id: String, ratio: float) -> void:
	var fiche: Dictionary = jeu(id)
	if fiche.is_empty() or not fiche["medias"] is Dictionary:
		return
	fiche["medias"]["ratio"] = snappedf(ratio, 0.001)
	var console: String = console_de(id)
	_ratios_console.erase(console)
	if _consoles_a_enregistrer.is_empty():
		_enregistrer_en_attente.call_deferred()
	_consoles_a_enregistrer[console] = true


func _enregistrer_en_attente() -> void:
	for console: String in _consoles_a_enregistrer:
		_enregistrer_console(console)
	_consoles_a_enregistrer.clear()


## Description (résumé) d'un jeu, saisie par l'utilisateur.
func definir_resume(id: String, texte: String) -> void:
	var fiche: Dictionary = jeu(id)
	if fiche.is_empty():
		return
	fiche["resume"] = texte.strip_edges()
	# Une description écrite à la main n'est plus remplacée par ScreenScraper.
	fiche["resume_modifie"] = true
	_enregistrer_console(console_de(id))
	jeu_modifie.emit(id)


## Informations reçues de ScreenScraper (titre, année, studio…) et médias
## téléchargés. Enregistré un peu plus tard, en une fois ; « annoncer » redessine
## les pages tout de suite (jeu isolé) plutôt qu'à la fin d'une série.
func definir_infos(id: String, infos: Dictionary, medias: Dictionary, annoncer: bool) -> void:
	var fiche: Dictionary = jeu(id)
	if fiche.is_empty():
		return
	for cle: String in infos:
		if cle == "resume" and bool(fiche.get("resume_modifie", false)):
			continue
		var valeur: Variant = infos[cle]
		# Une info absente sur ScreenScraper ne doit pas effacer celle qu'on avait.
		if valeur == null or (valeur is String and String(valeur).is_empty()):
			continue
		fiche[cle] = valeur
	if not fiche["medias"] is Dictionary:
		fiche["medias"] = {}
	fiche["medias"].merge(medias, true)
	var console: String = console_de(id)
	_cles_recherche[id] = _cle_recherche(console, fiche)
	# Le titre a pu changer : la prochaine recherche repart de toute la liste.
	_derniere_recherche = ""
	_ratios_console.erase(console)
	if _consoles_a_enregistrer.is_empty():
		_enregistrer_en_attente.call_deferred()
	_consoles_a_enregistrer[console] = true
	jeu_modifie.emit(id)
	if annoncer:
		annoncer_changement()


## Retri des listes et pages redessinées après une série de modifications.
func annoncer_changement() -> void:
	for console: String in _jeux_par_console:
		(_jeux_par_console[console] as Array[Dictionary]).sort_custom(trier_par_titre)
	_indexer_recherche()
	bibliotheque_changee.emit()


# --- Jeu à reprendre ---

## Dernier jeu lancé, pour la reprise rapide de l'accueil ({} si aucun).
func dernier_joue() -> Dictionary:
	var liste: Array[Dictionary] = recents(1)
	return liste[0] if not liste.is_empty() else {}


# --- Bilan ScreenScraper ---

## Bilan d'une console : {total, reconnus, introuvables, a_chercher, sans_resume_fr}.
## « sans_resume_fr » compte les jeux reconnus dont le résumé manque ou n'est
## pas en français (ScreenScraper n'en avait qu'en anglais).
func bilan_screenscraper(console: String) -> Dictionary:
	var bilan: Dictionary = {"total": 0, "reconnus": 0, "introuvables": 0, "a_chercher": 0, "exclus": 0, "sans_resume_fr": 0}
	for fiche: Dictionary in _jeux_par_console.get(console, []):
		bilan["total"] += 1
		if fiche.get("screenscraper_id") != null:
			bilan["reconnus"] += 1
			var langue: String = String(fiche.get("resume_langue", ""))
			if String(fiche.get("resume", "")).strip_edges().is_empty() or (not langue.is_empty() and langue != "fr"):
				bilan["sans_resume_fr"] += 1
		elif bool(fiche.get("ss_exclu", false)):
			bilan["exclus"] += 1
		elif bool(fiche.get("ss_introuvable", false)):
			bilan["introuvables"] += 1
		else:
			bilan["a_chercher"] += 1
	return bilan


## Jeux non trouvés sur ScreenScraper (d'une console, ou de toutes), par titre.
func introuvables(console: String = "") -> Array[Dictionary]:
	var liste: Array[Dictionary] = []
	for c: String in _jeux_par_console:
		if not console.is_empty() and c != console:
			continue
		for fiche: Dictionary in _jeux_par_console[c]:
			if fiche.get("screenscraper_id") == null and bool(fiche.get("ss_introuvable", false)):
				liste.append(fiche)
	liste.sort_custom(trier_par_titre)
	return liste


# --- Collections personnelles ---
# Listes choisies par l'utilisateur (« À finir », « Soirée canapé »…), rangées
# dans <données>/collections.json : [{id, nom, jeux: [identifiants]}].

signal collections_changees

const FICHIER_COLLECTIONS: String = "collections.json"
const NOM_MAX: int = 40

var _collections: Array[Dictionary] = []


func collections() -> Array[Dictionary]:
	return _collections


func collection(id_collection: String) -> Dictionary:
	for c: Dictionary in _collections:
		if c["id"] == id_collection:
			return c
	return {}


## Jeux d'une collection, par titre ; les jeux disparus du disque sont ignorés.
## Collection intelligente (« regles ») : les jeux qui correspondent, recalculés à chaque fois.
func jeux_collection(id_collection: String) -> Array[Dictionary]:
	var c: Dictionary = collection(id_collection)
	var liste: Array[Dictionary] = []
	if c.get("regles") is Dictionary:
		for fiche: Dictionary in _par_id.values():
			if correspond(fiche, c["regles"]):
				liste.append(fiche)
	else:
		for id: Variant in c.get("jeux", []):
			var fiche: Dictionary = jeu(String(id))
			if not fiche.is_empty():
				liste.append(fiche)
	liste.sort_custom(trier_par_titre)
	return liste


func compter_collection(id_collection: String) -> int:
	var c: Dictionary = collection(id_collection)
	var n: int = 0
	if c.get("regles") is Dictionary:
		for fiche: Dictionary in _par_id.values():
			if correspond(fiche, c["regles"]):
				n += 1
		return n
	for id: Variant in c.get("jeux", []):
		if _par_id.has(String(id)):
			n += 1
	return n


func est_intelligente(id_collection: String) -> bool:
	return collection(id_collection).get("regles") is Dictionary


## Règles d'une collection intelligente (toutes doivent être vraies) :
## consoles [ids], genre (mot contenu), joueurs_min, annee_min, annee_max,
## statut, temps_min_h, favori, jamais_termine.
static func correspond(fiche: Dictionary, r: Dictionary) -> bool:
	if r.get("consoles") is Array and not (r["consoles"] as Array).is_empty():
		if not String(fiche["id"]).get_slice("/", 0) in r["consoles"]:
			return false
	if not String(r.get("genre", "")).is_empty():
		if not String(fiche.get("genre", "")).to_lower().contains(String(r["genre"]).to_lower()):
			return false
	if int(r.get("joueurs_min", 0)) > 1:
		# « 1-4 », « 2 », « 1 à 4 » : on garde le plus grand nombre.
		var maxi_joueurs: int = 0
		for m: RegExMatch in RegEx.create_from_string("[0-9]+").search_all(String(fiche.get("joueurs", ""))):
			maxi_joueurs = maxi(maxi_joueurs, m.get_string().to_int())
		if maxi_joueurs < int(r["joueurs_min"]):
			return false
	var annee: int = int(fiche.get("annee", 0)) if fiche.get("annee") != null else 0
	if int(r.get("annee_min", 0)) > 0 and (annee == 0 or annee < int(r["annee_min"])):
		return false
	if int(r.get("annee_max", 0)) > 0 and (annee == 0 or annee > int(r["annee_max"])):
		return false
	if not String(r.get("statut", "")).is_empty() and fiche.get("statut") != r["statut"]:
		return false
	if bool(r.get("jamais_termine", false)) and fiche.get("statut") == "termine":
		return false
	if float(r.get("temps_min_h", 0)) > 0 and int(fiche.get("temps_jeu_s", 0)) < float(r["temps_min_h"]) * 3600.0:
		return false
	if bool(r.get("favori", false)) and not bool(fiche.get("favori", false)):
		return false
	return true


## Crée une collection intelligente ; renvoie son identifiant, ou "".
func creer_collection_intelligente(nom: String, regles: Dictionary) -> String:
	var id: String = creer_collection(nom)
	if not id.is_empty():
		collection(id)["regles"] = regles
		_enregistrer_collections()
	return id


func definir_regles(id_collection: String, regles: Dictionary) -> void:
	var c: Dictionary = collection(id_collection)
	if c.is_empty():
		return
	c["regles"] = regles
	_enregistrer_collections()


func dans_collection(id_collection: String, id_jeu: String) -> bool:
	return (collection(id_collection).get("jeux", []) as Array).has(id_jeu)


## Crée une collection ; renvoie son identifiant, ou "" si le nom est vide.
func creer_collection(nom: String) -> String:
	nom = nom.strip_edges().left(NOM_MAX)
	if nom.is_empty():
		return ""
	var id: String = "c%d" % int(Time.get_unix_time_from_system())
	while not collection(id).is_empty():
		id += "b"
	_collections.append({"id": id, "nom": nom, "jeux": []})
	_enregistrer_collections()
	return id


func renommer_collection(id_collection: String, nom: String) -> void:
	nom = nom.strip_edges().left(NOM_MAX)
	var c: Dictionary = collection(id_collection)
	if c.is_empty() or nom.is_empty():
		return
	c["nom"] = nom
	_enregistrer_collections()


## Supprime la liste seulement : les jeux, eux, ne bougent pas.
func supprimer_collection(id_collection: String) -> void:
	var c: Dictionary = collection(id_collection)
	if c.is_empty():
		return
	_collections.erase(c)
	_enregistrer_collections()


## Ajoute le jeu à la collection, ou l'en retire ; renvoie vrai s'il y est.
func basculer_collection(id_collection: String, id_jeu: String) -> bool:
	var c: Dictionary = collection(id_collection)
	if c.is_empty():
		return false
	var jeux_c: Array = c["jeux"]
	var present: bool = jeux_c.has(id_jeu)
	if present:
		jeux_c.erase(id_jeu)
	else:
		jeux_c.append(id_jeu)
	_enregistrer_collections()
	return not present


func _charger_collections() -> void:
	_collections.clear()
	if Config.mode_demo or Config.dossier_donnees.is_empty():
		return
	var donnees: Variant = Fichiers.lire_json(Config.chemin_donnees(FICHIER_COLLECTIONS))
	if not donnees is Array:
		return
	for brut: Variant in donnees:
		if brut is Dictionary and not String(brut.get("id", "")).is_empty():
			var jeux_c: Array = []
			for id: Variant in brut.get("jeux", []):
				jeux_c.append(String(id))
			var c: Dictionary = {"id": String(brut["id"]), "nom": String(brut.get("nom", "")), "jeux": jeux_c}
			if brut.get("regles") is Dictionary:
				c["regles"] = brut["regles"]
			_collections.append(c)


func _enregistrer_collections() -> void:
	if not Config.mode_demo and not Config.dossier_donnees.is_empty():
		if not Fichiers.ecrire_json(Config.chemin_donnees(FICHIER_COLLECTIONS), _collections):
			Journal.erreur("Impossible d'enregistrer : %s" % Config.chemin_donnees(FICHIER_COLLECTIONS))
	collections_changees.emit()


# --- Jeux masqués ---
# Doublons écartés par le contrôle de la collection, dans <données>/masques.json.
# Les fichiers restent intacts ; « Tout réafficher » les rend à la bibliothèque.

const FICHIER_MASQUES: String = "masques.json"
var _masques: Dictionary = {}
## Fiches des jeux masqués, gardées telles quelles pour les réécrire sur disque.
var _fiches_masquees: Dictionary = {}


func _charger_masques() -> void:
	_masques.clear()
	if Config.mode_demo or Config.dossier_donnees.is_empty():
		return
	var lu: Variant = Fichiers.lire_json(Config.chemin_donnees(FICHIER_MASQUES))
	if lu is Array:
		for id: Variant in lu:
			_masques[String(id)] = true


func nombre_masques() -> int:
	return _masques.size()


## Toutes les fiches, console -> liste (pour le contrôle, hors du fil principal : copie).
func copie_par_console() -> Dictionary:
	var copie: Dictionary = {}
	for console: String in _jeux_par_console:
		copie[console] = (_jeux_par_console[console] as Array).duplicate(true)
	return copie


## Masque ces jeux et recharge la bibliothèque.
func masquer(ids: Array) -> void:
	for id: Variant in ids:
		_masques[String(id)] = true
	_enregistrer_masques_et_recharger()


func tout_reafficher() -> void:
	_masques.clear()
	_enregistrer_masques_et_recharger()


func _enregistrer_masques_et_recharger() -> void:
	if not Config.mode_demo and not Config.dossier_donnees.is_empty():
		Fichiers.ecrire_json(Config.chemin_donnees(FICHIER_MASQUES), _masques.keys())
	charger()


static func _sans_mots_vides(mots: PackedStringArray) -> PackedStringArray:
	var utiles: PackedStringArray = []
	for m: String in mots:
		if not m in MOTS_VIDES:
			utiles.append(m)
	return utiles if not utiles.is_empty() else mots


# Recherche tolérante : chaque mot de 4 lettres ou plus peut différer d'une
# lettre (deux à partir de 8) d'un mot du jeu, ou du début d'un mot ; une
# inversion de deux lettres compte pour une. La première lettre doit être juste.
func _rechercher_approche(mots: PackedStringArray) -> Array[Dictionary]:
	var resultat: Array[Dictionary] = []
	if _mots_recherche.is_empty():
		for id: String in _ordre_recherche:
			_mots_recherche[id] = String(_cles_recherche.get(id, "")).split(" ", false)
	for id: String in _ordre_recherche:
		var mots_cle: PackedStringArray = _mots_recherche.get(id, PackedStringArray())
		var ok: bool = true
		for mot: String in mots:
			if not _mot_proche(mot, mots_cle):
				ok = false
				break
		if ok:
			resultat.append(_par_id[id])
	return resultat


static func _mot_proche(mot: String, mots_cle: PackedStringArray) -> bool:
	var tolerance: int = 0 if mot.length() < 4 else (1 if mot.length() < 8 else 2)
	var initiale: String = mot[0]
	for m: String in mots_cle:
		if not m.begins_with(initiale):
			continue
		if m.begins_with(mot):
			return true
		if tolerance == 0 or m.length() < mot.length() - tolerance:
			continue
		# Mot entier, ou début de mot (« turimso » contre « turismo »).
		if distance(mot, m.left(mot.length() + tolerance) if m.length() > mot.length() + tolerance else m) <= tolerance \
				or distance(mot, m.left(mot.length())) <= tolerance:
			return true
	return false


## Distance d'édition avec inversion de deux lettres voisines (Damerau, version simple).
static func distance(a: String, b: String) -> int:
	var la: int = a.length()
	var lb: int = b.length()
	var d: Array[PackedInt32Array] = []
	for i: int in la + 1:
		var ligne := PackedInt32Array()
		ligne.resize(lb + 1)
		ligne[0] = i
		d.append(ligne)
	for j: int in lb + 1:
		d[0][j] = j
	for i: int in range(1, la + 1):
		for j: int in range(1, lb + 1):
			var cout: int = 0 if a[i - 1] == b[j - 1] else 1
			var v: int = mini(mini(d[i - 1][j] + 1, d[i][j - 1] + 1), d[i - 1][j - 1] + cout)
			if i > 1 and j > 1 and a[i - 1] == b[j - 2] and a[i - 2] == b[j - 1]:
				v = mini(v, d[i - 2][j - 2] + 1)
			d[i][j] = v
	return d[la][lb]


# Clés de recherche de toute la bibliothèque, calculées sur tous les cœurs
# (c'est l'étape la plus longue du chargement).
func _calculer_cles_recherche() -> void:
	var fiches: Array = _par_id.values()
	# Array (et non PackedStringArray) : la fonction anonyme doit écrire dans le même tableau.
	var cles: Array = []
	cles.resize(fiches.size())
	var groupe: int = WorkerThreadPool.add_group_task(func(i: int) -> void:
		var fiche: Dictionary = fiches[i]
		cles[i] = _cle_recherche(console_de(fiche["id"]), fiche), fiches.size(), -1, true, "Clés de recherche")
	WorkerThreadPool.wait_for_group_task_completion(groupe)
	for i: int in fiches.size():
		_cles_recherche[fiches[i]["id"]] = cles[i]


var _scan_silencieux: bool = false


func _memes_jeux(par_console: Dictionary) -> bool:
	var avant: Dictionary = {}
	for id: String in _par_id:
		avant[id] = true
	for id: String in _fiches_masquees:
		avant[id] = true
	var n: int = 0
	for liste: Variant in par_console.values():
		for f: Variant in liste:
			n += 1
			if not avant.has(String((f as Dictionary).get("id", ""))):
				return false
	return n == avant.size()


## Coop à deux sur le même écran : true / false choisi sur la fiche, null = deviner.
func definir_coop(id: String, coop: Variant) -> void:
	var fiche: Dictionary = jeu(id)
	if fiche.is_empty():
		return
	if coop is bool:
		fiche["coop"] = coop
	else:
		fiche.erase("coop")
	_enregistrer_console(console_de(id))
	jeu_modifie.emit(id)


## Médias utilisés par au moins une fiche (chemins relatifs, en minuscules) :
## sert au nettoyage du cache des médias.
func medias_references() -> Dictionary:
	var refs: Dictionary = {}
	for source: Dictionary in [_par_id, _fiches_masquees]:
		for fiche: Variant in source.values():
			var medias: Variant = (fiche as Dictionary).get("medias", {})
			if not medias is Dictionary:
				continue
			for valeur: Variant in (medias as Dictionary).values():
				for chemin: Variant in (valeur if valeur is Array else [valeur]):
					if chemin is String and not (chemin as String).is_empty():
						var c: String = (chemin as String).replace("\\", "/").to_lower()
						refs[c] = true
						# Même dossier, même nom : l'autre fichier est une version remplacée.
						refs["remplace:" + c.get_basename()] = true
			# Jeu présent : ses médias pas encore notés dans la fiche restent utiles.
			var fichier: String = String((fiche as Dictionary).get("fichier", "")).get_file().get_basename().to_lower()
			var console: String = String((fiche as Dictionary).get("id", "")).get_slice("/", 0)
			refs["jeu:%s/%s" % [console, fichier]] = true
	return refs


# --- Import depuis un autre frontend (voir Importation) ---

signal import_frontend_termine(message: String)

var _import_en_cours: bool = false


func import_en_cours() -> bool:
	return _import_en_cours


## Lance l'import ; renvoie un message d'erreur, ou "" si c'est parti.
func importer(dossier: String) -> String:
	if _import_en_cours or Config.mode_demo or Config.dossier_donnees.is_empty():
		return tr("Import impossible pour l'instant.")
	if Importation.detecter(dossier).is_empty():
		return tr("Aucun frontend reconnu dans ce dossier (ES-DE, Batocera / EmulationStation, LaunchBox).")
	# Instantané pris ici : le fil secondaire ne touche pas aux fiches vivantes.
	var index: Dictionary = {}
	var fiches: Dictionary = {}
	for id: String in _par_id:
		var fiche: Dictionary = _par_id[id]
		var base: String = String(fiche.get("fichier", "")).get_file().get_basename()
		var cle: String = base.to_lower()
		if not index.has(cle):
			index[cle] = []
		index[cle].append(id)
		var medias: Variant = fiche.get("medias", {})
		fiches[id] = {"console": console_de(id), "base": base, "medias": (medias as Dictionary).duplicate() if medias is Dictionary else {}}
	_import_en_cours = true
	var donnees: String = Config.dossier_donnees
	Journal.info("Import lancé depuis %s (%s)" % [dossier, Importation.detecter(dossier)])
	WorkerThreadPool.add_task(func() -> void:
		var changements: Array = Importation.lire(dossier, index)
		var copies: Dictionary = Importation.copier(changements, fiches, donnees)
		_fin_import.call_deferred(changements, copies), false, "Import d'un frontend")
	return ""


func _fin_import(changements: Array, copies: Dictionary) -> void:
	_import_en_cours = false
	var nb_jeux: int = 0
	var nb_medias: int = 0
	var video: bool = false
	for c: Dictionary in changements:
		var fiche: Dictionary = jeu(c["id"])
		if fiche.is_empty():
			continue
		var infos: Dictionary = Importation.infos_manquantes(fiche, c["infos"])
		var medias: Dictionary = copies.get(c["id"], {})
		if infos.is_empty() and medias.is_empty():
			continue
		nb_jeux += 1
		nb_medias += medias.size()
		video = video or medias.has("video")
		definir_infos(c["id"], infos, medias, false)
	annoncer_changement()
	# Vidéos MP4 reprises : converties en arrière-plan comme celles de ScreenScraper.
	if video and Scraper.has_method("convertir_videos_auto"):
		Scraper.convertir_videos_auto()
	var message: String = tr("Import terminé : %d jeux reconnus, %d complétés, %d médias copiés.") % [changements.size(), nb_jeux, nb_medias]
	if changements.is_empty():
		message = tr("Import terminé : aucun jeu de ce frontend ne correspond à votre bibliothèque (les noms de fichiers doivent être identiques).")
	Journal.info(message)
	import_frontend_termine.emit(message)
