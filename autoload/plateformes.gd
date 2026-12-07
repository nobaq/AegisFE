extends Node
## Catalogue des consoles (nom français, constructeur, année, extensions, famille).

const CHEMIN: String = "res://data/plateformes.json"
const COULEUR_DEFAUT: Color = Color(0.604, 0.627, 0.667)

var _plateformes: Array[Dictionary] = []
var _par_id: Dictionary = {}
var _couleurs: Dictionary = {}


func _ready() -> void:
	_charger()


func toutes() -> Array[Dictionary]:
	return _plateformes


func obtenir(id: String) -> Dictionary:
	return _par_id.get(id, {})


func nom(id: String) -> String:
	return obtenir(id).get("nom", id)


func couleur_famille(famille: String) -> Color:
	return _couleurs.get(famille, COULEUR_DEFAUT)


func couleur(id: String) -> Color:
	return couleur_famille(obtenir(id).get("famille", "Autres"))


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
	Journal.info("%d consoles au catalogue" % _plateformes.size())
