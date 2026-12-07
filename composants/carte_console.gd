class_name CarteConsole
extends Button
## Carte d'une console : bandeau aux couleurs de la famille, nom, nombre de jeux.

signal console_choisie(id: String)

const TAILLE: Vector2 = Vector2(300, 196)

var id_console: String = ""


func configurer(id: String) -> void:
	id_console = id
	set_meta("cle", "console/" + id)
	var e: float = Config.palette().echelle
	var p: Dictionary = Plateformes.obtenir(id)
	var couleur: Color = Plateformes.couleur(id)

	theme_type_variation = "Carte"
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = TAILLE * e

	var colonne := VBoxContainer.new()
	colonne.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	colonne.add_theme_constant_override("separation", 0)
	add_child(colonne)

	var bandeau := PanelContainer.new()
	bandeau.custom_minimum_size = Vector2(0, 92 * e)
	var fond := StyleBoxFlat.new()
	fond.bg_color = couleur.darkened(0.5)
	fond.corner_radius_top_left = roundi(14 * e)
	fond.corner_radius_top_right = roundi(14 * e)
	fond.border_width_bottom = roundi(4 * e)
	fond.border_color = couleur
	fond.set_content_margin_all(18 * e)
	fond.anti_aliasing = true
	bandeau.add_theme_stylebox_override("panel", fond)
	colonne.add_child(bandeau)

	var court := Label.new()
	court.theme_type_variation = "SousTitre"
	court.text = p.get("court", id)
	court.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	court.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	court.add_theme_color_override("font_color", couleur.lightened(0.45))
	bandeau.add_child(court)

	var marge := MarginContainer.new()
	marge.size_flags_vertical = Control.SIZE_EXPAND_FILL
	marge.add_theme_constant_override("margin_left", roundi(18 * e))
	marge.add_theme_constant_override("margin_right", roundi(18 * e))
	marge.add_theme_constant_override("margin_top", roundi(10 * e))
	marge.add_theme_constant_override("margin_bottom", roundi(10 * e))
	colonne.add_child(marge)

	var infos := VBoxContainer.new()
	infos.add_theme_constant_override("separation", roundi(2 * e))
	marge.add_child(infos)

	var nom := Label.new()
	nom.text = p.get("nom", id)
	nom.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	nom.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nom.add_theme_font_size_override("font_size", roundi(19 * e))
	infos.add_child(nom)

	var detail := Label.new()
	detail.theme_type_variation = "TexteSecondaire"
	detail.text = "%s · %s" % [p.get("constructeur", ""), Affichage.annee(p.get("annee"))]
	detail.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	infos.add_child(detail)

	var nombre: int = Bibliotheque.nombre_jeux(id)
	var compte := Label.new()
	compte.theme_type_variation = "TexteAccent"
	compte.text = Affichage.nombre(nombre, "%d jeu", "%d jeux")
	infos.add_child(compte)

	Affichage.ignorer_souris(colonne)
	Affichage.animer_focus(self)
	pressed.connect(func() -> void: console_choisie.emit(id_console))
