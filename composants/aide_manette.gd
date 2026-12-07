class_name AideManette
extends PanelContainer
## Rappel des touches en bas de l'écran, adapté au dernier appareil utilisé.

var _appareil: String = "clavier"


func definir_appareil(appareil: String) -> void:
	if appareil == _appareil:
		return
	_appareil = appareil
	rafraichir()


func rafraichir() -> void:
	for enfant: Node in get_children():
		remove_child(enfant)
		enfant.queue_free()

	var e: float = Config.palette().echelle
	theme_type_variation = "BarreBasse"
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var marge := MarginContainer.new()
	marge.add_theme_constant_override("margin_left", roundi(32 * e))
	marge.add_theme_constant_override("margin_right", roundi(32 * e))
	marge.add_theme_constant_override("margin_top", roundi(10 * e))
	marge.add_theme_constant_override("margin_bottom", roundi(10 * e))
	add_child(marge)

	var ligne := HBoxContainer.new()
	ligne.alignment = BoxContainer.ALIGNMENT_END
	ligne.add_theme_constant_override("separation", roundi(28 * e))
	marge.add_child(ligne)

	var aides: Array
	if _appareil == "manette":
		aides = [["A", tr("Valider")], ["B", tr("Retour")], ["Y", tr("Rechercher")]]
	else:
		aides = [[tr("Entrée"), tr("Valider")], [tr("Échap"), tr("Retour")], ["Ctrl+K", tr("Rechercher")], ["F11", tr("Plein écran")]]
	for aide: Array in aides:
		ligne.add_child(_indice(aide[0], aide[1], e))

	Affichage.ignorer_souris(marge)


func _indice(touche: String, action: String, e: float) -> Control:
	var p: Palette = Config.palette()
	var groupe := HBoxContainer.new()
	groupe.add_theme_constant_override("separation", roundi(10 * e))

	var badge := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = p.surface_2
	style.set_border_width_all(1)
	style.border_color = p.bordure
	# Boutons de manette ronds, touches de clavier arrondies.
	style.set_corner_radius_all(roundi((999 if _appareil == "manette" else 6) * e))
	style.content_margin_left = 10 * e
	style.content_margin_right = 10 * e
	style.content_margin_top = 2 * e
	style.content_margin_bottom = 2 * e
	badge.add_theme_stylebox_override("panel", style)
	groupe.add_child(badge)

	var libelle_touche := Label.new()
	libelle_touche.text = touche
	libelle_touche.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	libelle_touche.add_theme_font_size_override("font_size", roundi(16 * e))
	badge.add_child(libelle_touche)

	var libelle_action := Label.new()
	libelle_action.theme_type_variation = "TexteSecondaire"
	libelle_action.text = action
	libelle_action.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	groupe.add_child(libelle_action)
	return groupe
