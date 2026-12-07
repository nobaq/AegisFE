extends Node
## Fiches de jeux, favoris, temps de jeu, statut.
# En V1 la bibliothèque vient des données d'exemple ; le scan réel des
# dossiers de ROMs la remplace à l'étape V2.

signal jeu_modifie(id: String)

const CHEMIN_EXEMPLE: String = "res://data/exemple_bibliotheque.json"

var _jeux_par_console: Dictionary = {}
var _par_id: Dictionary = {}


func _ready() -> void:
	_charger_exemple()


## Consoles qui ont au moins un jeu, dans l'ordre du catalogue.
func consoles() -> Array[String]:
	var resultat: Array[String] = []
	for p: Dictionary in Plateformes.toutes():
		var id: String = p["id"]
		if _jeux_par_console.has(id):
			resultat.append(id)
	return resultat


func jeux(console: String) -> Array[Dictionary]:
	var liste: Array[Dictionary] = []
	liste.assign(_jeux_par_console.get(console, []))
	return liste


func nombre_jeux(console: String) -> int:
	return _jeux_par_console.get(console, []).size()


func jeu(id: String) -> Dictionary:
	return _par_id.get(id, {})


func console_de(id: String) -> String:
	return id.get_slice("/", 0)


func favoris() -> Array[Dictionary]:
	var liste: Array[Dictionary] = []
	for fiche: Dictionary in _par_id.values():
		if fiche["favori"]:
			liste.append(fiche)
	liste.sort_custom(_trier_par_titre)
	return liste


## Jeux déjà lancés, du plus récent au plus ancien.
func recents(limite: int = 20) -> Array[Dictionary]:
	var liste: Array[Dictionary] = []
	for fiche: Dictionary in _par_id.values():
		if fiche["derniere_session"] != null:
			liste.append(fiche)
	liste.sort_custom(_trier_par_session)
	return liste.slice(0, limite)


func basculer_favori(id: String) -> bool:
	var fiche: Dictionary = jeu(id)
	if fiche.is_empty():
		return false
	fiche["favori"] = not fiche["favori"]
	jeu_modifie.emit(id)
	return fiche["favori"]


func _charger_exemple() -> void:
	var donnees: Variant = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_EXEMPLE))
	if not donnees is Dictionary:
		Journal.erreur("Données d'exemple illisibles : %s" % CHEMIN_EXEMPLE)
		return
	var par_console: Dictionary = donnees.get("jeux", {})
	var total: int = 0
	for console: String in par_console:
		var liste: Array[Dictionary] = []
		for brut: Variant in par_console[console]:
			if brut is Dictionary:
				var fiche: Dictionary = _completer_fiche(console, brut)
				liste.append(fiche)
				_par_id[fiche["id"]] = fiche
		liste.sort_custom(_trier_par_titre)
		_jeux_par_console[console] = liste
		total += liste.size()
	Journal.info("Bibliothèque d'exemple : %d jeux" % total)


# Donne à chaque fiche tous les champs prévus, même absents du fichier.
func _completer_fiche(console: String, brut: Dictionary) -> Dictionary:
	var fichier: String = brut.get("fichier", "")
	var annee: Variant = brut.get("annee")
	return {
		"id": "%s/%s" % [console, fichier],
		"fichier": fichier,
		"titre": brut.get("titre", fichier.get_basename()),
		"annee": int(annee) if annee != null else null,
		"studio": brut.get("studio", ""),
		"genre": brut.get("genre", ""),
		"joueurs": brut.get("joueurs", ""),
		"resume": brut.get("resume", ""),
		"medias": brut.get("medias", {}),
		"disques": brut.get("disques", []),
		"favori": bool(brut.get("favori", false)),
		"statut": brut.get("statut", "jamais"),
		"temps_jeu_s": int(brut.get("temps_jeu_s", 0)),
		"derniere_session": brut.get("derniere_session"),
		"coeur": brut.get("coeur"),
		"screenscraper_id": brut.get("screenscraper_id"),
		"crc32": brut.get("crc32"),
	}


func _trier_par_titre(a: Dictionary, b: Dictionary) -> bool:
	return String(a["titre"]).naturalnocasecmp_to(String(b["titre"])) < 0


func _trier_par_session(a: Dictionary, b: Dictionary) -> bool:
	# Dates ISO : l'ordre alphabétique est l'ordre chronologique.
	return String(a["derniere_session"]) > String(b["derniere_session"])
