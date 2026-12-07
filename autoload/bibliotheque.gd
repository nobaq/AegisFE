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
# Emplacements habituels d'un dossier de ROMs, cherchés à la racine de chaque
# lecteur (Windows) ou du dossier personnel (Linux) pour l'assistant.
const CANDIDATS_ROMS: Array = [
	"Roms", "Emulateurs/Roms", "Emulation/roms", "Emulation/ROMs", "RetroBat/roms",
	"ES-DE/ROMs", "RetroPie/roms", "Jeux/Roms", "Retro/Roms",
]

var _jeux_par_console: Dictionary = {}
var _par_id: Dictionary = {}
var _cles_recherche: Dictionary = {}
var _tache: int = -1
var _scan_en_cours: bool = false


func _ready() -> void:
	charger()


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
	var mots: PackedStringArray = AnalyseRoms.normaliser(texte).split(" ", false)
	var en_tete: Array[Dictionary] = []
	var autres: Array[Dictionary] = []
	if mots.is_empty():
		return en_tete
	for id: String in _cles_recherche:
		var cle: String = _cles_recherche[id]
		var trouve: bool = true
		for mot: String in mots:
			if not cle.contains(mot):
				trouve = false
				break
		if trouve:
			if cle.begins_with(mots[0]):
				en_tete.append(_par_id[id])
			else:
				autres.append(_par_id[id])
	en_tete.sort_custom(trier_par_titre)
	autres.sort_custom(trier_par_titre)
	en_tete.append_array(autres)
	return en_tete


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
	_enregistrer_console(console_de(id))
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


## Fin d'une partie : cumule la durée, date la session, passe « jamais » à « en cours ».
func enregistrer_session(id: String, duree_s: int) -> void:
	var fiche: Dictionary = jeu(id)
	if fiche.is_empty():
		return
	fiche["temps_jeu_s"] = int(fiche["temps_jeu_s"]) + maxi(duree_s, 0)
	fiche["derniere_session"] = Time.get_datetime_string_from_system()
	if fiche["statut"] == "jamais":
		fiche["statut"] = "en-cours"
	_enregistrer_console(console_de(id))
	jeu_modifie.emit(id)


func definir_statut(id: String, statut: String) -> void:
	var fiche: Dictionary = jeu(id)
	if fiche.is_empty() or not statut in ["jamais", "en-cours", "termine"]:
		return
	fiche["statut"] = statut
	_enregistrer_console(console_de(id))
	jeu_modifie.emit(id)


# --- Chargement et scan ---

## Charge les fiches enregistrées du dossier de données.
func charger() -> void:
	var consoles_lues: Dictionary = {}
	if not Config.mode_demo and not Config.dossier_donnees.is_empty():
		var dossier: String = Config.chemin_donnees(DOSSIER_JEUX)
		if DirAccess.dir_exists_absolute(dossier):
			for nom: String in DirAccess.get_files_at(dossier):
				if nom.get_extension() != "json":
					continue
				var donnees: Variant = Fichiers.lire_json(dossier.path_join(nom))
				if donnees is Array:
					consoles_lues[nom.get_basename()] = donnees
				else:
					Journal.erreur("Fiches illisibles, ignorées : %s" % dossier.path_join(nom))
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
	for console: String in par_console:
		var liste: Array[Dictionary] = []
		for brut: Variant in par_console[console]:
			if not brut is Dictionary:
				continue
			# Les fiches lues sur disque peuvent dater d'une version plus ancienne.
			var fiche: Dictionary = AnalyseRoms.fiche_vide(console, brut.get("fichier", ""))
			fiche.merge(brut, true)
			fiche["id"] = "%s/%s" % [console, fiche["fichier"]]
			if fiche["annee"] != null:
				fiche["annee"] = int(fiche["annee"])
			fiche["temps_jeu_s"] = int(fiche["temps_jeu_s"])
			liste.append(fiche)
			_par_id[fiche["id"]] = fiche
			_cles_recherche[fiche["id"]] = _cle_recherche(console, fiche)
		liste.sort_custom(trier_par_titre)
		_jeux_par_console[console] = liste
	bibliotheque_changee.emit()


func scan_en_cours() -> bool:
	return _scan_en_cours


## Lance le scan des dossiers de ROMs dans un fil secondaire.
func scanner() -> bool:
	if _scan_en_cours or Config.mode_demo or Config.dossiers_roms.is_empty() or Config.dossier_donnees.is_empty():
		return false
	_scan_en_cours = true
	var racines: PackedStringArray = Config.dossiers_roms.duplicate()
	var anciennes: Dictionary = _par_id.duplicate(true)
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
		if not Fichiers.ecrire_json(chemin, a_ecrire[console]):
			echecs.append(chemin)
	return echecs


func _scan_fini(resultat: Dictionary) -> void:
	WorkerThreadPool.wait_for_task_completion(_tache)
	_scan_en_cours = false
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
	if not Fichiers.ecrire_json(chemin, _jeux_par_console.get(console, [])):
		Journal.erreur("Impossible d'enregistrer : %s" % chemin)


func _cle_recherche(console: String, fiche: Dictionary) -> String:
	var p: Dictionary = Plateformes.obtenir(console)
	return AnalyseRoms.normaliser("%s %s %s %s" % [fiche["titre"], String(fiche["fichier"]).get_file(), p.get("court", ""), p.get("nom", "")])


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
	bibliotheque_changee.emit()
