class_name Defis
extends RefCounted
## Défis en famille : pour un jeu, chaque profil note son meilleur score ou son
## meilleur temps, et le classement s'affiche sur la fiche du jeu.
## Fichier commun : <données>/defis.json
## {id_jeu: {"type": "score"|"temps", "records": {id_profil: {"valeur": int, "date": "…"}}}}
# Score : le plus grand gagne. Temps (en secondes) : le plus court gagne.

const FICHIER: String = "defis.json"
const TYPES: Array[String] = ["score", "temps"]


static func _chemin() -> String:
	return Config.chemin_donnees(FICHIER)


static func _tout() -> Dictionary:
	var lu: Variant = Fichiers.lire_json(_chemin())
	return lu if lu is Dictionary else {}


static func du_jeu(id_jeu: String) -> Dictionary:
	var d: Variant = _tout().get(id_jeu)
	return d if d is Dictionary else {}


static func type_du_jeu(id_jeu: String) -> String:
	return String(du_jeu(id_jeu).get("type", "score"))


static func definir_type(id_jeu: String, type: String) -> void:
	if not TYPES.has(type):
		return
	var tout: Dictionary = _tout()
	var d: Dictionary = tout.get(id_jeu, {})
	# Changer de type rend les records précédents incomparables : on repart à zéro.
	if String(d.get("type", "score")) != type:
		d = {"type": type, "records": {}}
	tout[id_jeu] = d
	Fichiers.ecrire_json(_chemin(), tout)


## Enregistre un record ; renvoie true s'il bat le précédent du profil.
static func noter(id_jeu: String, id_profil: String, valeur: int) -> bool:
	if valeur <= 0 or id_profil.is_empty():
		return false
	var tout: Dictionary = _tout()
	var d: Dictionary = tout.get(id_jeu, {"type": "score", "records": {}})
	var records: Dictionary = d.get("records", {})
	var avant: Variant = records.get(id_profil)
	if avant is Dictionary and not meilleur(String(d.get("type", "score")), valeur, int(avant.get("valeur", 0))):
		return false
	records[id_profil] = {"valeur": valeur, "date": Time.get_datetime_string_from_system()}
	d["records"] = records
	tout[id_jeu] = d
	Fichiers.ecrire_json(_chemin(), tout)
	return true


static func effacer(id_jeu: String, id_profil: String) -> void:
	var tout: Dictionary = _tout()
	var d: Dictionary = tout.get(id_jeu, {})
	(d.get("records", {}) as Dictionary).erase(id_profil)
	Fichiers.ecrire_json(_chemin(), tout)


static func meilleur(type: String, a: int, b: int) -> bool:
	return a < b if type == "temps" else a > b


## Classement : [{profil, valeur, date}], le meilleur en premier.
static func classement(id_jeu: String) -> Array[Dictionary]:
	var d: Dictionary = du_jeu(id_jeu)
	var type: String = String(d.get("type", "score"))
	var liste: Array[Dictionary] = []
	var records: Dictionary = d.get("records", {})
	for profil: String in records:
		var r: Variant = records[profil]
		if r is Dictionary:
			liste.append({"profil": profil, "valeur": int(r.get("valeur", 0)), "date": String(r.get("date", ""))})
	liste.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return meilleur(type, a["valeur"], b["valeur"]))
	return liste


## Texte d'une valeur : « 12 450 » pour un score, « 1:23:45 » ou « 3:07 » pour un temps.
static func formater(type: String, valeur: int) -> String:
	if type == "temps":
		var h: int = valeur / 3600
		var m: int = (valeur / 60) % 60
		var s: int = valeur % 60
		return "%d:%02d:%02d" % [h, m, s] if h > 0 else "%d:%02d" % [m, s]
	var brut: String = str(valeur)
	var sortie: String = ""
	for i: int in brut.length():
		if i > 0 and (brut.length() - i) % 3 == 0:
			sortie += " "
		sortie += brut[i]
	return sortie


## Lit une saisie : « 12450 » / « 12 450 » (score) ou « 3:07 », « 1:02:03 », « 95 » (temps, en secondes).
static func lire(type: String, texte: String) -> int:
	var t: String = texte.strip_edges().replace(" ", "").replace(" ", "")
	if type != "temps":
		return int(t) if t.is_valid_int() else 0
	var total: int = 0
	for morceau: String in t.split(":"):
		if not morceau.is_valid_int():
			return 0
		total = total * 60 + int(morceau)
	return total
