extends Node
## Catalogue des consoles (nom français, constructeur, année, extensions, famille).

const CHEMIN: String = "res://data/plateformes.json"
const COULEUR_DEFAUT: Color = Color(0.604, 0.627, 0.667)

var _plateformes: Array[Dictionary] = []
var _par_id: Dictionary = {}
var _couleurs: Dictionary = {}
# Images de consoles déjà chargées (clé : chemin + date de modification).
var _images: Dictionary = {}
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


## Couleur choisie par l'utilisateur, sinon celle du catalogue, sinon celle de la famille.
func couleur(id: String) -> Color:
	var perso: Dictionary = Config.perso_console(id)
	if perso.has("couleur"):
		return Color(String(perso["couleur"]))
	var p: Dictionary = obtenir(id)
	if p.has("couleur"):
		return Color(String(p["couleur"]))
	return couleur_famille(p.get("famille", "Autres"))


## Dossier des images de consoles livrées avec l'appli : <id>.png, .jpg ou .webp.
const DOSSIER_IMAGES: String = "res://images/consoles/"


## Image de la console : celle choisie par l'utilisateur, sinon celle livrée
## avec l'appli (images/consoles/<id>.png), sinon null.
func image(id: String) -> Texture2D:
	var relatif: String = String(Config.perso_console(id).get("image", ""))
	var chemin: String = "" if relatif.is_empty() or Config.dossier_donnees.is_empty() else Config.chemin_donnees(relatif)
	if chemin.is_empty() or not FileAccess.file_exists(chemin):
		return image_livree(id)
	var cle: String = "%s@%d" % [chemin, FileAccess.get_modified_time(chemin)]
	if not _images.has(cle):
		var img := Image.load_from_file(chemin)
		_images[cle] = ImageTexture.create_from_image(img) if img != null else null
	return _images[cle]


## Image livrée avec l'appli pour cette console, ou null.
func image_livree(id: String) -> Texture2D:
	for extension: String in ["png", "jpg", "webp"]:
		var chemin: String = DOSSIER_IMAGES + id + "." + extension
		if ResourceLoader.exists(chemin):
			return load(chemin) as Texture2D
	return null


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
