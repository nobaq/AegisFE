class_name FabriqueTheme
extends RefCounted
## Construit le Theme Godot à partir d'une palette et du format d'affichage.
# Le thème est généré en code pour que les trois palettes partagent exactement
# les mêmes styles : seules les couleurs et l'échelle changent.

const POLICE_TITRE: String = "res://polices/Fraunces.ttf"
const POLICE_TEXTE: String = "res://polices/Inter.ttf"
const TAILLE_TEXTE: int = 22
const RAYON: int = 12
const RAYON_CARTE: int = 14


static func construire(p: Palette, format: String) -> Theme:
	var t := Theme.new()
	var e: float = p.echelle
	# Cibles tactiles d'au moins 52 px : on épaissit les marges des boutons.
	var marge_v: float = (18.0 if format == "tactile" else 12.0) * e
	var marge_h: float = 18.0 * e

	# Polices variables : on fixe la graisse voulue pour chaque usage.
	var police_titre: Font = _police(POLICE_TITRE, 600)
	var police_texte: Font = _police(POLICE_TEXTE, 400)
	var police_bouton: Font = _police(POLICE_TEXTE, 500)
	if police_texte != null:
		t.default_font = police_texte
	if police_bouton != null:
		t.set_font("font", "Button", police_bouton)
	t.default_font_size = roundi(TAILLE_TEXTE * e)

	_fonds(t, p)
	_textes(t, p, e, police_titre)
	_boutons(t, p, e, marge_h, marge_v)
	_defilement(t, p, e)
	_divers(t, p, e)
	return t


## Taille de police à l'échelle de la palette active, pour les composants.
static func taille(base: int) -> int:
	return roundi(base * Config.palette().echelle)


static func _fonds(t: Theme, p: Palette) -> void:
	t.set_type_variation("Fond", "PanelContainer")
	t.set_stylebox("panel", "Fond", _boite(p.fond, 0))

	t.set_stylebox("panel", "PanelContainer", _boite(p.surface, RAYON))

	t.set_type_variation("BarreLaterale", "PanelContainer")
	var barre: StyleBoxFlat = _boite(p.surface, 0)
	barre.border_width_right = 1
	barre.border_color = p.bordure
	t.set_stylebox("panel", "BarreLaterale", barre)

	t.set_type_variation("BarreBasse", "PanelContainer")
	var basse: StyleBoxFlat = _boite(p.surface, 0)
	basse.border_width_top = 1
	basse.border_color = p.bordure
	t.set_stylebox("panel", "BarreBasse", basse)

	t.set_type_variation("Encadre", "PanelContainer")
	var encadre: StyleBoxFlat = _boite(p.surface, RAYON_CARTE, 24, 20)
	encadre.set_border_width_all(1)
	encadre.border_color = p.bordure
	t.set_stylebox("panel", "Encadre", encadre)

	# Voile sombre derrière le tiroir tactile.
	t.set_type_variation("Voile", "Panel")
	t.set_stylebox("panel", "Voile", _boite(Color(0, 0, 0, 0.55), 0))


static func _textes(t: Theme, p: Palette, e: float, police_titre: Font) -> void:
	t.set_color("font_color", "Label", p.texte)

	t.set_type_variation("Titre", "Label")
	t.set_font_size("font_size", "Titre", roundi(44 * e))
	t.set_type_variation("SousTitre", "Label")
	t.set_font_size("font_size", "SousTitre", roundi(30 * e))
	if police_titre != null:
		t.set_font("font", "Titre", police_titre)
		t.set_font("font", "SousTitre", police_titre)

	t.set_type_variation("TexteSecondaire", "Label")
	t.set_color("font_color", "TexteSecondaire", p.texte_secondaire)
	t.set_font_size("font_size", "TexteSecondaire", roundi(18 * e))

	t.set_type_variation("TexteAccent", "Label")
	t.set_color("font_color", "TexteAccent", p.accent)
	t.set_font_size("font_size", "TexteAccent", roundi(18 * e))


static func _boutons(t: Theme, p: Palette, e: float, mh: float, mv: float) -> void:
	# Bouton standard.
	_styles_bouton(t, "Button", p,
		_boite(p.surface_2, RAYON, mh, mv),
		_boite(p.surface_2.lightened(0.08), RAYON, mh, mv),
		_boite(p.accent, RAYON, mh, mv))
	t.set_stylebox("disabled", "Button", _boite(p.surface, RAYON, mh, mv))
	t.set_stylebox("focus", "Button", _anneau(p, RAYON))
	t.set_constant("h_separation", "Button", roundi(12 * e))
	t.set_constant("icon_max_width", "Button", roundi(28 * e))

	# Bouton principal (Jouer).
	t.set_type_variation("BoutonAccent", "Button")
	_styles_bouton(t, "BoutonAccent", p,
		_boite(p.accent, RAYON, mh * 1.4, mv),
		_boite(p.accent.lightened(0.1), RAYON, mh * 1.4, mv),
		_boite(p.accent.darkened(0.1), RAYON, mh * 1.4, mv))
	for etat: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(etat, "BoutonAccent", p.texte_sur_accent)
	for etat: String in ["icon_normal_color", "icon_hover_color", "icon_focus_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		t.set_color(etat, "BoutonAccent", p.texte_sur_accent)

	# Entrées de la barre latérale.
	t.set_type_variation("BoutonLateral", "Button")
	_styles_bouton(t, "BoutonLateral", p,
		_boite(Color(0, 0, 0, 0), RAYON, mh, mv),
		_boite(p.surface_2, RAYON, mh, mv),
		_boite(p.surface_2, RAYON, mh, mv))
	for etat: String in ["font_color", "icon_normal_color"]:
		t.set_color(etat, "BoutonLateral", p.texte_secondaire)
	for etat: String in ["font_pressed_color", "font_hover_pressed_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		t.set_color(etat, "BoutonLateral", p.texte)

	# Entrée active : fond légèrement relevé et texte en accent.
	t.set_type_variation("BoutonLateralActif", "BoutonLateral")
	var actif: StyleBoxFlat = _boite(p.surface_2, RAYON, mh, mv)
	actif.border_width_left = roundi(4 * e)
	actif.border_color = p.accent
	for etat: String in ["normal", "hover", "pressed", "hover_pressed"]:
		t.set_stylebox(etat, "BoutonLateralActif", actif)
	for etat: String in ["font_color", "font_hover_color", "font_focus_color", "icon_normal_color", "icon_hover_color", "icon_focus_color"]:
		t.set_color(etat, "BoutonLateralActif", p.accent)

	# Cartes de jeux et de consoles.
	t.set_type_variation("Carte", "Button")
	var carte: StyleBoxFlat = _boite(p.surface, RAYON_CARTE, 0, 0)
	carte.set_border_width_all(1)
	carte.border_color = p.bordure
	var carte_survol: StyleBoxFlat = carte.duplicate() as StyleBoxFlat
	carte_survol.bg_color = p.surface_2
	_styles_bouton(t, "Carte", p, carte, carte_survol, carte_survol)
	t.set_stylebox("focus", "Carte", _anneau(p, RAYON_CARTE, 5, 6))

	# Choix exclusifs (thème, format) : la puce enfoncée est l'option active.
	t.set_type_variation("Puce", "Button")
	var puce_active: StyleBoxFlat = _boite(p.accent, RAYON, mh, mv)
	_styles_bouton(t, "Puce", p,
		_boite(p.surface_2, RAYON, mh, mv),
		_boite(p.surface_2.lightened(0.08), RAYON, mh, mv),
		puce_active)
	t.set_stylebox("hover_pressed", "Puce", puce_active)
	for etat: String in ["font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(etat, "Puce", p.texte_sur_accent)


static func _styles_bouton(t: Theme, type: String, p: Palette, normal: StyleBox, survol: StyleBox, enfonce: StyleBox) -> void:
	t.set_stylebox("normal", type, normal)
	t.set_stylebox("hover", type, survol)
	t.set_stylebox("pressed", type, enfonce)
	t.set_stylebox("hover_pressed", type, enfonce)
	t.set_stylebox("focus", type, _anneau(p, RAYON))
	t.set_color("font_color", type, p.texte)
	t.set_color("font_hover_color", type, p.texte)
	t.set_color("font_focus_color", type, p.texte)
	t.set_color("font_pressed_color", type, p.texte_sur_accent)
	t.set_color("font_hover_pressed_color", type, p.texte_sur_accent)
	t.set_color("font_disabled_color", type, p.texte_secondaire)
	t.set_color("icon_normal_color", type, p.texte)
	t.set_color("icon_hover_color", type, p.texte)
	t.set_color("icon_focus_color", type, p.texte)
	t.set_color("icon_pressed_color", type, p.texte_sur_accent)
	t.set_color("icon_hover_pressed_color", type, p.texte_sur_accent)


static func _defilement(t: Theme, p: Palette, e: float) -> void:
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	for type: String in ["VScrollBar", "HScrollBar"]:
		var piste: StyleBoxFlat = _boite(Color(0, 0, 0, 0), 4)
		piste.content_margin_left = 3 * e
		piste.content_margin_right = 3 * e
		piste.content_margin_top = 3 * e
		piste.content_margin_bottom = 3 * e
		t.set_stylebox("scroll", type, piste)
		t.set_stylebox("grabber", type, _boite(p.bordure, 4))
		t.set_stylebox("grabber_highlight", type, _boite(p.texte_secondaire, 4))
		t.set_stylebox("grabber_pressed", type, _boite(p.accent, 4))


static func _divers(t: Theme, p: Palette, e: float) -> void:
	var sep: int = roundi(16 * e)
	t.set_constant("separation", "HBoxContainer", sep)
	t.set_constant("separation", "VBoxContainer", sep)
	t.set_constant("h_separation", "GridContainer", roundi(24 * e))
	t.set_constant("v_separation", "GridContainer", roundi(24 * e))
	t.set_constant("h_separation", "HFlowContainer", roundi(24 * e))
	t.set_constant("v_separation", "HFlowContainer", roundi(24 * e))

	t.set_stylebox("panel", "TooltipPanel", _boite(p.surface_2, 8, 12, 8))
	t.set_color("font_color", "TooltipLabel", p.texte)

	t.set_color("font_color", "LineEdit", p.texte)
	t.set_color("font_placeholder_color", "LineEdit", p.texte_secondaire)
	t.set_color("caret_color", "LineEdit", p.accent)
	t.set_stylebox("normal", "LineEdit", _boite(p.surface_2, RAYON, 16 * e, 10 * e))
	t.set_stylebox("focus", "LineEdit", _anneau(p, RAYON))


static func _boite(couleur: Color, rayon: int, marge_h: float = 0.0, marge_v: float = 0.0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = couleur
	b.set_corner_radius_all(rayon)
	b.content_margin_left = marge_h
	b.content_margin_right = marge_h
	b.content_margin_top = marge_v
	b.content_margin_bottom = marge_v
	b.anti_aliasing = true
	return b


# Anneau de focus : contour épais dessiné autour du contrôle, sans fond,
# pour rester visible de loin sur une TV.
static func _anneau(p: Palette, rayon: int, epaisseur: int = 4, debord: int = 4) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.draw_center = false
	b.set_border_width_all(epaisseur)
	b.border_color = p.anneau_focus
	b.set_corner_radius_all(rayon + debord)
	b.set_expand_margin_all(debord)
	b.anti_aliasing = true
	return b


static func _police(chemin: String, graisse: int) -> Font:
	if not ResourceLoader.exists(chemin):
		return null
	var variation := FontVariation.new()
	variation.base_font = load(chemin)
	var tag_graisse: int = TextServerManager.get_primary_interface().name_to_tag("wght")
	variation.variation_opentype = {tag_graisse: graisse}
	return variation
