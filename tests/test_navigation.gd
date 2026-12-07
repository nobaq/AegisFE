extends Node
## Test automatique de la navigation : simule des appuis de manette sur tous les
## écrans, dans les trois thèmes et les trois formats, et vérifie que le focus
## n'est jamais perdu.
# Lancement : Godot --headless --path <projet> res://tests/test_navigation.tscn

const PRINCIPAL: PackedScene = preload("res://scenes/principal.tscn")

var _echecs: int = 0
var _etapes: int = 0


func _ready() -> void:
	# Bibliothèque d'exemple : le test ne dépend ni des ROMs ni du dossier de données.
	Config.mode_demo = true
	Bibliotheque.charger_exemple()
	add_child(PRINCIPAL.instantiate())
	await _images(5)
	_verifier("démarrage")

	for format: String in ["bureau", "portable", "tactile"]:
		Config.definir_format(format)
		await _images(3)
		_verifier("format " + format)
		await _parcours(format)

	for nom: String in Config.THEMES:
		Config.definir_theme(nom)
		await _images(3)
		_verifier("thème " + nom)

	print("--- %d étapes, %d échec(s)" % [_etapes, _echecs])
	get_tree().quit(1 if _echecs > 0 else 0)


func _parcours(format: String) -> void:
	var tactile: bool = format == "tactile"
	# Accueil -> fiche -> actions -> retour.
	await _appuyer("ui_accept")
	await _appuyer("ui_accept")
	await _appuyer("ui_right")
	await _appuyer("ui_accept")
	await _appuyer("ui_accept")
	await _appuyer("ui_cancel")
	# Descente dans les étagères puis sortie vers la barre latérale.
	for i: int in 3:
		await _appuyer("ui_down")
	for i: int in 2:
		await _appuyer("ui_right")
	for i: int in 8:
		await _appuyer("ui_left")
	if tactile:
		await _appuyer("ui_cancel")
	# Toute la barre se descend jusqu'à « Quitter », sans fuir vers la page,
	# puis se remonte jusqu'à « Accueil » sans en sortir.
	for i: int in 8:
		await _appuyer("ui_down")
	_exiger_entree("Quitter")
	for i: int in 8:
		await _appuyer("ui_up")
	_exiger_entree("Accueil")
	# Rechercher (champ de saisie) -> retour vers la barre.
	await _appuyer("ui_down")
	_exiger_entree("Rechercher")
	await _appuyer("ui_accept")
	await _appuyer("ui_cancel" if tactile else "ui_left")
	_exiger_entree("Rechercher")
	# Consoles -> liste (barre d'outils, filtre) -> fiche -> retours.
	await _appuyer("ui_down")
	_exiger_entree("Consoles")
	await _appuyer("ui_accept")
	await _appuyer("ui_accept")
	await _appuyer("ui_right")
	await _appuyer("ui_accept")
	await _appuyer("ui_down")
	await _appuyer("ui_down")
	await _appuyer("ui_accept")
	await _appuyer("ui_cancel")
	await _appuyer("ui_cancel")
	await _appuyer("ui_cancel")
	# Paramètres : changement de thème à la manette.
	for i: int in 3:
		await _appuyer("ui_down")
	_exiger_entree("Paramètres")
	await _appuyer("ui_accept")
	await _appuyer("ui_accept")
	await _appuyer("ui_down")
	await _appuyer("ui_right")
	await _appuyer("ui_accept")
	await _appuyer("ui_cancel")
	await _appuyer("ui_cancel")


func _appuyer(action: String) -> void:
	var appui := InputEventAction.new()
	appui.action = action
	appui.pressed = true
	Input.parse_input_event(appui)
	await _images(2)
	var relache := InputEventAction.new()
	relache.action = action
	relache.pressed = false
	Input.parse_input_event(relache)
	await _images(2)
	_verifier(action)


func _verifier(contexte: String) -> void:
	_etapes += 1
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus == null:
		_echecs += 1
		print("ÉCHEC  %-14s focus perdu" % contexte)
		return
	var cle: String = String(focus.get_meta("cle", ""))
	var texte: String = (focus as Button).text if focus is Button else ""
	print("ok     %-14s %s %s %s" % [contexte, focus.get_class(), cle, texte])


## Vérifie que le focus est sur l'entrée de barre attendue (repérée par son
## infobulle, présente aussi quand la barre est réduite aux icônes).
func _exiger_entree(attendue: String) -> void:
	_etapes += 1
	var focus: Control = get_viewport().gui_get_focus_owner()
	var obtenue: String = focus.tooltip_text if focus != null else "(aucun)"
	if obtenue == attendue:
		print("ok     entrée attendue : %s" % attendue)
	else:
		_echecs += 1
		print("ÉCHEC  entrée attendue : %s, obtenue : %s" % [attendue, obtenue])


func _images(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame
