extends Node
## Réglages de l'appli : thème, format d'affichage.
# En V1 les réglages restent en mémoire : leur enregistrement dans
# <données>/config.json arrive avec l'assistant de premier lancement (étape V2).

signal theme_change(nom: String)
## Porte le format effectif (jamais « auto »).
signal format_change(format: String)

const THEMES: Array = ["musee", "oled", "canape"]
const FORMATS: Array = ["auto", "bureau", "portable", "tactile"]
# Sous cette largeur de fenêtre (pixels réels), le format auto réduit la barre latérale.
const LARGEUR_PORTABLE: int = 1400

var theme_nom: String = "musee"
var format: String = "auto"

var _palettes: Dictionary = {}
var _format_effectif_precedent: String = ""


func _ready() -> void:
	TranslationServer.set_locale("fr")
	_installer_actions()
	_format_effectif_precedent = format_effectif()
	get_tree().root.size_changed.connect(_sur_redimensionnement)


func palette() -> Palette:
	if not _palettes.has(theme_nom):
		_palettes[theme_nom] = load("res://themes/%s.tres" % theme_nom)
	return _palettes[theme_nom]


func definir_theme(nom: String) -> void:
	if nom == theme_nom or not THEMES.has(nom):
		return
	theme_nom = nom
	Journal.info("Thème choisi : %s" % nom)
	theme_change.emit(nom)


func definir_format(nouveau: String) -> void:
	if nouveau == format or not FORMATS.has(nouveau):
		return
	format = nouveau
	Journal.info("Format choisi : %s" % nouveau)
	_annoncer_format()


func format_effectif() -> String:
	if format != "auto":
		return format
	if OS.has_feature("mobile") and DisplayServer.is_touchscreen_available():
		return "tactile"
	if DisplayServer.window_get_size().x < LARGEUR_PORTABLE:
		return "portable"
	return "bureau"


func _sur_redimensionnement() -> void:
	if format == "auto":
		_annoncer_format()


func _annoncer_format() -> void:
	var effectif: String = format_effectif()
	if effectif == _format_effectif_precedent:
		return
	_format_effectif_precedent = effectif
	format_change.emit(effectif)


# Garantit A = valider, B = retour, croix et stick gauche pour se déplacer,
# quelle que soit la configuration par défaut de la version de Godot.
func _installer_actions() -> void:
	_ajouter_bouton("ui_accept", JOY_BUTTON_A)
	_ajouter_bouton("ui_cancel", JOY_BUTTON_B)
	_ajouter_bouton("ui_up", JOY_BUTTON_DPAD_UP)
	_ajouter_bouton("ui_down", JOY_BUTTON_DPAD_DOWN)
	_ajouter_bouton("ui_left", JOY_BUTTON_DPAD_LEFT)
	_ajouter_bouton("ui_right", JOY_BUTTON_DPAD_RIGHT)
	_ajouter_axe("ui_up", JOY_AXIS_LEFT_Y, -1.0)
	_ajouter_axe("ui_down", JOY_AXIS_LEFT_Y, 1.0)
	_ajouter_axe("ui_left", JOY_AXIS_LEFT_X, -1.0)
	_ajouter_axe("ui_right", JOY_AXIS_LEFT_X, 1.0)

	# F11 : bascule plein écran / fenêtre, pratique pour tester les formats.
	if not InputMap.has_action("plein_ecran"):
		InputMap.add_action("plein_ecran")
		var touche := InputEventKey.new()
		touche.physical_keycode = KEY_F11
		InputMap.action_add_event("plein_ecran", touche)


func _ajouter_bouton(action: String, bouton: JoyButton) -> void:
	var evenement := InputEventJoypadButton.new()
	evenement.button_index = bouton
	if not InputMap.action_has_event(action, evenement):
		InputMap.action_add_event(action, evenement)


func _ajouter_axe(action: String, axe: JoyAxis, sens: float) -> void:
	var evenement := InputEventJoypadMotion.new()
	evenement.axis = axe
	evenement.axis_value = sens
	if not InputMap.action_has_event(action, evenement):
		InputMap.action_add_event(action, evenement)
