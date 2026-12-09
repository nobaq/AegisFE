class_name AideManette
extends PanelContainer
## Rappel des touches sous la page, adapté au dernier appareil utilisé.
## Dessin du pied de la maquette : filet clair, touches alignées à droite, 11 px.

var _appareil: String = "clavier"
var _marge_gauche: float = 30.0
var _marge_droite: float = 45.0
var _marge: MarginContainer


func definir_appareil(appareil: String) -> void:
	if appareil == _appareil:
		return
	_appareil = appareil
	rafraichir()


## Alignement sur les marges des pages (gouttière de défilement comprise à droite).
func definir_marges(gauche: float, droite: float) -> void:
	_marge_gauche = gauche
	_marge_droite = droite
	if is_instance_valid(_marge):
		_marge.add_theme_constant_override("margin_left", roundi(gauche))
		_marge.add_theme_constant_override("margin_right", roundi(droite))


func rafraichir() -> void:
	for enfant: Node in get_children():
		remove_child(enfant)
		enfant.queue_free()

	var p: Palette = Config.palette()
	var e: float = p.echelle
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_marge = MarginContainer.new()
	_marge.add_theme_constant_override("margin_bottom", roundi(17 * e))
	add_child(_marge)
	definir_marges(_marge_gauche, _marge_droite)

	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", roundi(11 * e))
	_marge.add_child(colonne)
	var filet := ColorRect.new()
	filet.color = Color(p.texte_secondaire.lightened(0.1), 0.22)
	filet.custom_minimum_size.y = 1
	colonne.add_child(filet)

	var ligne := HBoxContainer.new()
	ligne.alignment = BoxContainer.ALIGNMENT_END
	ligne.add_theme_constant_override("separation", roundi(16 * e))
	colonne.add_child(ligne)

	var aides: Array
	if _appareil == "manette":
		# Boutons nommés comme sur la manette (Xbox, PlayStation ou Nintendo).
		var b: Array = Manette.libelles()
		aides = [[b[0], tr("Valider")], [b[1], tr("Retour")], [b[2], tr("Rechercher")]]
	else:
		aides = [[tr("Échap"), tr("Retour")], ["Ctrl K", tr("Rechercher")], ["F11", tr("Plein écran")]]
	for aide: Array in aides:
		ligne.add_child(_indice(aide[0], aide[1], e))

	Affichage.ignorer_souris(_marge)


func _indice(touche: String, action: String, e: float) -> Control:
	var groupe := HBoxContainer.new()
	groupe.add_theme_constant_override("separation", roundi(5 * e))

	var badge := PanelContainer.new()
	badge.theme_type_variation = "Touche"
	# Boutons de manette ronds, touches de clavier à peine arrondies.
	if _appareil == "manette":
		var rond := StyleBoxFlat.new()
		rond.bg_color = Color(0, 0, 0, 0)
		rond.set_border_width_all(1)
		rond.border_color = Config.palette().filet(0.22)
		rond.set_corner_radius_all(99)
		rond.content_margin_left = 6 * e
		rond.content_margin_right = 6 * e
		rond.content_margin_top = 2 * e
		rond.content_margin_bottom = 2 * e
		rond.anti_aliasing = true
		badge.add_theme_stylebox_override("panel", rond)
	groupe.add_child(badge)

	var libelle_touche := Label.new()
	libelle_touche.theme_type_variation = "TexteTouche"
	libelle_touche.text = touche
	libelle_touche.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	libelle_touche.add_theme_color_override("font_color", Config.palette().texte_clair())
	badge.add_child(libelle_touche)

	var libelle_action := Label.new()
	libelle_action.theme_type_variation = "TexteTouche"
	libelle_action.text = action
	libelle_action.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	libelle_action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	groupe.add_child(libelle_action)
	return groupe
