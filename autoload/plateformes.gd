extends Node
## Catalogue des consoles (nom français, constructeur, année, extensions, famille).

const CHEMIN: String = "res://data/plateformes.json"
const COULEUR_DEFAUT: Color = Color(0.604, 0.627, 0.667)

var _plateformes: Array[Dictionary] = []
var _par_id: Dictionary = {}
var _couleurs: Dictionary = {}
# Nom de dossier en minuscules -> id de console. Lu par le fil du scan :
# rempli une fois au démarrage, jamais modifié ensuite.
var _par_dossier: Dictionary = {}


func _ready() -> void:
	_charger()


func toutes() -> Array[Dictionary]:
	return _plateformes


func obtenir(id: String) -> Dictionary:
	return _par_id.get(id, {})


func nom(id: String) -> String:
	return obtenir(id).get("nom", id)


## Console correspondant à un nom de dossier de ROMs (« megadrive », « Switch 2 »…), ou "".
func id_pour_dossier(nom_dossier: String) -> String:
	return _par_dossier.get(nom_dossier.to_lower(), "")


func extensions(id: String) -> PackedStringArray:
	return PackedStringArray(obtenir(id).get("extensions", []))


func couleur_famille(famille: String) -> Color:
	return _couleurs.get(famille, COULEUR_DEFAUT)


## Couleur propre à la console si le catalogue en donne une, sinon celle de sa famille.
func couleur(id: String) -> Color:
	var p: Dictionary = obtenir(id)
	if p.has("couleur"):
		return Color(String(p["couleur"]))
	return couleur_famille(p.get("famille", "Autres"))


## Sigle affiché en grand sur les cartes (SNES, PS, MD…).
func sigle(id: String) -> String:
	var p: Dictionary = obtenir(id)
	return p.get("sigle", String(p.get("court", id)).to_upper())


func _charger() -> void:
	var donnees: Variant = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	if not donnees is Dictionary:
		Journal.erreur("Catalogue des consoles illisible : %s" % CHEMIN)
		return
	var familles: Dictionary = donnees.get("familles", {})
	for famille: String in familles:
		_couleurs[famille] = Color(String(familles[famille]))
	for brut: Variant in donnees.get("plateformes", []):
		if brut is Dictionary:
			var p: Dictionary = brut
			_plateformes.append(p)
			_par_id[p["id"]] = p
			for dossier: Variant in p.get("dossiers", [p["id"]]):
				_par_dossier[String(dossier).to_lower()] = p["id"]
	Journal.info("%d consoles au catalogue" % _plateformes.size())
