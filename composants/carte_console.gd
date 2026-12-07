class_name CarteConsole
extends Button
## Carte d'une console : bandeau en dégradé avec le sigle, nom, constructeur
## et nombre de jeux.

signal console_choisie(id: String)

const TAILLE: Vector2 = Vector2(264, 200)
const HAUTEUR_BANDEAU: float = 118.0

var id_console: String = ""


func configurer(id: String) -> void:
	id_console = id
	set_meta("cle", "console/" + id)
	var e: float = Config.palette().echelle
	var palette: Palette = Config.palette()
	var p: Dictionary = Plateformes.obtenir(id)

	theme_type_variation = "Carte"
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = TAILLE * e
	tooltip_text = Plateformes.nom(id)

	var colonne := VBoxContainer.new()
	colonne.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	colonne.add_theme_constant_override("separation", 0)
	add_child(colonne)

	var bandeau := DecorConsole.new()
	bandeau.couleur = Plateformes.couleur(id)
	bandeau.fond = palette.surface
	bandeau.image = Plateformes.image(id)
	bandeau.cadrage = Config.cadrage_console(id)
	bandeau.rayon_coins = 14 * e
	bandeau.custom_minimum_size = Vector2(0, HAUTEUR_BANDEAU * e)
	colonne.add_child(bandeau)

	var sigle := Label.new()
	sigle.text = Plateformes.sigle(id)
	sigle.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	sigle.add_theme_font_override("font", FabriqueTheme.police(800, false, roundi(1 * e)))
	sigle.add_theme_font_size_override("font_size", roundi(30 * e))
	sigle.add_theme_color_override("font_color", Color(1, 1, 1, 0.93))
	sigle.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.25))
	sigle.add_theme_constant_override("shadow_offset_y", roundi(2 * e))
	sigle.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	sigle.grow_vertical = Control.GROW_DIRECTION_BEGIN
	sigle.offset_left = 16 * e
	sigle.offset_bottom = -10 * e
	bandeau.add_child(sigle)

	var marge := MarginContainer.new()
	marge.size_flags_vertical = Control.SIZE_EXPAND_FILL
	marge.add_theme_constant_override("margin_left", roundi(16 * e))
	marge.add_theme_constant_override("margin_right", roundi(16 * e))
	marge.add_theme_constant_override("margin_top", roundi(12 * e))
	marge.add_theme_constant_override("margin_bottom", roundi(12 * e))
	colonne.add_child(marge)

	var infos := VBoxContainer.new()
	infos.add_theme_constant_override("separation", roundi(2 * e))
	infos.alignment = BoxContainer.ALIGNMENT_CENTER
	marge.add_child(infos)

	var nom := Label.new()
	nom.theme_type_variation = "Gras"
	nom.text = p.get("nom", id)
	nom.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	nom.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	infos.add_child(nom)

	var detail := Label.new()
	detail.theme_type_variation = "TexteSecondaire"
	detail.text = "%s · %s" % [p.get("constructeur", ""), Affichage.nombre(Bibliotheque.nombre_jeux(id), "%d jeu", "%d jeux")]
	detail.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	infos.add_child(detail)

	Affichage.ignorer_souris(colonne)
	Affichage.animer_focus(self)
	pressed.connect(func() -> void: console_choisie.emit(id_console))
