class_name FabriqueTheme
extends RefCounted
## Construit le Theme Godot à partir d'une palette et du format d'affichage.
# Le thème est généré en code pour que les trois palettes partagent exactement
# les mêmes styles : seules les couleurs et l'échelle changent.

const POLICE_TITRE: String = "res://polices/Fraunces.ttf"
const POLICE_TEXTE: String = "res://polices/Inter.ttf"
const TAILLE_TEXTE: int = 18
const RAYON: int = 10
const RAYON_CARTE: int = 14

static var _polices: Dictionary = {}


static func construire(p: Palette, format: String) -> Theme:
	var t := Theme.new()
	var e: float = p.echelle
	# Cibles tactiles d'au moins 52 px : on épaissit les marges des boutons.
	var marge_v: float = (16.0 if format == "tactile" else 10.0) * e
	var marge_h: float = 16.0 * e

	var police_texte: Font = police(400)
	if police_texte != null:
		t.default_font = police_texte
		t.set_font("font", "Button", police(500))
	t.default_font_size = roundi(TAILLE_TEXTE * e)

	_fonds(t, p, e)
	_textes(t, p, e)
	_boutons(t, p, e, marge_h, marge_v)
	_defilement(t, p, e)
	_divers(t, p, e)
	return t


## Taille de police à l'échelle de la palette active, pour les composants.
static func taille(base: int) -> int:
	return roundi(base * Config.palette().echelle)


## Inter à la graisse voulue (400 texte, 600 noms, 800 sigles), mise en cache.
static func police(graisse: int, titre: bool = false, espacement: int = 0) -> Font:
	var cle: String = "%s/%d/%d" % [titre, graisse, espacement]
	if not _polices.has(cle):
		_polices[cle] = _police(POLICE_TITRE if titre else POLICE_TEXTE, graisse, espacement)
	return _polices[cle]


## Inter très grasse et resserrée, pour les titres de jeu (allure d'affiche de cinéma).
# Le dépôt n'a pas de police condensée : on resserre Inter horizontalement.
## « taille » : taille d'affichage, pour resserrer aussi l'espace entre les lettres
## (la transformation n'amincit que le dessin des lettres, pas leur avancée).
static func police_condensee(graisse: int, taille: int) -> Font:
	var cle: String = "condensee/%d/%d" % [graisse, taille]
	if not _polices.has(cle):
		var variation: FontVariation = _police(POLICE_TEXTE, graisse, -roundi(taille * 0.085)) as FontVariation
		if variation != null:
			variation.variation_transform = Transform2D(Vector2(0.84, 0), Vector2(0, 1), Vector2.ZERO)
		_polices[cle] = variation
	return _polices[cle]


static func _fonds(t: Theme, p: Palette, e: float) -> void:
	t.set_type_variation("Fond", "PanelContainer")
	t.set_stylebox("panel", "Fond", _boite(p.fond, 0))

	t.set_stylebox("panel", "PanelContainer", _boite(p.surface, RAYON))

	# Barre latérale plus sombre que la page, comme dans la maquette.
	t.set_type_variation("BarreLaterale", "PanelContainer")
	var barre: StyleBoxFlat = _boite(p.fond.darkened(0.28), 0)
	barre.border_width_right = 1
	barre.border_color = p.bordure.darkened(0.2)
	t.set_stylebox("panel", "BarreLaterale", barre)

	t.set_type_variation("BarreBasse", "PanelContainer")
	var basse: StyleBoxFlat = _boite(p.fond, 0)
	basse.border_width_top = 1
	basse.border_color = p.bordure
	t.set_stylebox("panel", "BarreBasse", basse)

	t.set_type_variation("Encadre", "PanelContainer")
	t.set_stylebox("panel", "Encadre", _cadre(p, p.surface, RAYON_CARTE, 22 * e, 18 * e))

	# Cartes de statistiques et leur pastille d'icône.
	t.set_type_variation("CarteStat", "PanelContainer")
	t.set_stylebox("panel", "CarteStat", _cadre(p, p.surface, RAYON_CARTE, 18 * e, 16 * e))
	t.set_type_variation("PastilleIcone", "PanelContainer")
	t.set_stylebox("panel", "PastilleIcone", _boite(p.surface_2, RAYON, 10 * e, 10 * e))

	# Voile sombre derrière le tiroir tactile et les messages.
	t.set_type_variation("Voile", "Panel")
	t.set_stylebox("panel", "Voile", _boite(Color(0, 0, 0, 0.6), 0))


static func _textes(t: Theme, p: Palette, e: float) -> void:
	t.set_color("font_color", "Label", p.texte)

	t.set_type_variation("Titre", "Label")
	t.set_font_size("font_size", "Titre", roundi(38 * e))
	t.set_font("font", "Titre", police(500, true))
	t.set_type_variation("SousTitre", "Label")
	t.set_font_size("font_size", "SousTitre", roundi(24 * e))
	t.set_font("font", "SousTitre", police(500, true))

	t.set_type_variation("TexteSecondaire", "Label")
	t.set_color("font_color", "TexteSecondaire", p.texte_secondaire)
	t.set_font_size("font_size", "TexteSecondaire", roundi(15 * e))

	t.set_type_variation("TexteAccent", "Label")
	t.set_color("font_color", "TexteAccent", p.accent)
	t.set_font_size("font_size", "TexteAccent", roundi(15 * e))

	# Surtitres en petites capitales espacées (« MA COLLECTION »).
	t.set_type_variation("Surtitre", "Label")
	t.set_color("font_color", "Surtitre", p.texte_secondaire.darkened(0.15))
	t.set_font_size("font_size", "Surtitre", roundi(13 * e))
	t.set_font("font", "Surtitre", police(500, false, roundi(2 * e)))

	# Grand chiffre des cartes de statistiques.
	t.set_type_variation("Chiffre", "Label")
	t.set_font_size("font_size", "Chiffre", roundi(30 * e))
	t.set_font("font", "Chiffre", police(700))

	# Nom en gras (cartes de consoles).
	t.set_type_variation("Gras", "Label")
	t.set_font_size("font_size", "Gras", roundi(17 * e))
	t.set_font("font", "Gras", police(600))


static func _boutons(t: Theme, p: Palette, e: float, mh: float, mv: float) -> void:
	# Bouton standard.
	_styles_bouton(t, "Button", p,
		_boite(p.surface_2, RAYON, mh, mv),
		_boite(p.surface_2.lightened(0.08), RAYON, mh, mv),
		_boite(p.accent, RAYON, mh, mv))
	t.set_stylebox("disabled", "Button", _boite(p.surface, RAYON, mh, mv))
	t.set_stylebox("focus", "Button", _anneau(p, RAYON))
	t.set_constant("h_separation", "Button", roundi(10 * e))
	t.set_constant("icon_max_width", "Button", roundi(22 * e))

	# Bouton principal (Jouer).
	t.set_type_variation("BoutonAccent", "Button")
	_styles_bouton(t, "BoutonAccent", p,
		_boite(p.accent, RAYON, mh * 1.5, mv * 1.2),
		_boite(p.accent.lightened(0.1), RAYON, mh * 1.5, mv * 1.2),
		_boite(p.accent.darkened(0.1), RAYON, mh * 1.5, mv * 1.2))
	t.set_font("font", "BoutonAccent", police(600))
	for etat: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(etat, "BoutonAccent", p.texte_sur_accent)
	for etat: String in ["icon_normal_color", "icon_hover_color", "icon_focus_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		t.set_color(etat, "BoutonAccent", p.texte_sur_accent)

	# Entrées de la barre latérale : transparentes, liseré d'accent quand actives.
	var mv_barre: float = mv * 0.9
	t.set_type_variation("EntreeBarre", "Button")
	_styles_bouton(t, "EntreeBarre", p,
		_boite(Color(0, 0, 0, 0), RAYON, 14 * e, mv_barre),
		_boite(p.surface_2.darkened(0.15), RAYON, 14 * e, mv_barre),
		_boite(p.surface_2, RAYON, 14 * e, mv_barre))
	t.set_type_variation("EntreeBarreActive", "EntreeBarre")
	var actif: StyleBoxFlat = _boite(p.surface_2, RAYON, 14 * e, mv_barre)
	actif.border_width_left = roundi(3 * e)
	actif.border_color = p.accent
	for etat: String in ["normal", "hover", "pressed", "hover_pressed"]:
		t.set_stylebox(etat, "EntreeBarreActive", actif)

	# Faux champ de recherche de la barre haute : ouvre la page Rechercher.
	t.set_type_variation("ChampRecherche", "Button")
	var champ: StyleBoxFlat = _cadre(p, p.surface, 12, 18 * e, 12 * e)
	var champ_survol: StyleBoxFlat = champ.duplicate() as StyleBoxFlat
	champ_survol.border_color = p.texte_secondaire.darkened(0.3)
	_styles_bouton(t, "ChampRecherche", p, champ, champ_survol, champ_survol)
	for etat: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		t.set_color(etat, "ChampRecherche", p.texte_secondaire)
	t.set_font("font", "ChampRecherche", police(400))

	# Petit bouton cerclé (Thème).
	t.set_type_variation("BoutonDiscret", "Button")
	var discret: StyleBoxFlat = _cadre(p, Color(0, 0, 0, 0), RAYON, 12 * e, 7 * e)
	var discret_survol: StyleBoxFlat = _cadre(p, p.surface_2, RAYON, 12 * e, 7 * e)
	_styles_bouton(t, "BoutonDiscret", p, discret, discret_survol, discret_survol)
	t.set_font_size("font_size", "BoutonDiscret", roundi(14 * e))
	for etat: String in ["font_pressed_color", "font_hover_pressed_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		t.set_color(etat, "BoutonDiscret", p.texte)

	# Cartes de jeux et de consoles.
	t.set_type_variation("Carte", "Button")
	var carte: StyleBoxFlat = _cadre(p, p.surface, RAYON_CARTE, 0, 0)
	var carte_survol: StyleBoxFlat = carte.duplicate() as StyleBoxFlat
	carte_survol.bg_color = p.surface_2
	_styles_bouton(t, "Carte", p, carte, carte_survol, carte_survol)
	t.set_stylebox("focus", "Carte", _anneau(p, RAYON_CARTE, 4, 5))

	# Choix exclusifs (thème, format, filtres) : la puce enfoncée est l'option active.
	t.set_type_variation("Puce", "Button")
	var puce: StyleBoxFlat = _cadre(p, p.surface, RAYON, mh * 0.9, mv * 0.8)
	var puce_survol: StyleBoxFlat = _cadre(p, p.surface_2, RAYON, mh * 0.9, mv * 0.8)
	var puce_active: StyleBoxFlat = _boite(p.accent, RAYON, mh * 0.9, mv * 0.8)
	_styles_bouton(t, "Puce", p, puce, puce_survol, puce_active)
	t.set_stylebox("hover_pressed", "Puce", puce_active)
	t.set_font_size("font_size", "Puce", roundi(16 * e))
	for etat: String in ["font_pressed_color", "font_hover_pressed_color", "icon_pressed_color", "icon_hover_pressed_color"]:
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
	var sep: int = roundi(14 * e)
	t.set_constant("separation", "HBoxContainer", sep)
	t.set_constant("separation", "VBoxContainer", sep)
	t.set_constant("h_separation", "GridContainer", roundi(18 * e))
	t.set_constant("v_separation", "GridContainer", roundi(18 * e))
	t.set_constant("h_separation", "HFlowContainer", roundi(18 * e))
	t.set_constant("v_separation", "HFlowContainer", roundi(18 * e))

	t.set_stylebox("panel", "TooltipPanel", _boite(p.surface_2, 8, 12, 8))
	t.set_color("font_color", "TooltipLabel", p.texte)

	t.set_color("font_color", "LineEdit", p.texte)
	t.set_color("font_placeholder_color", "LineEdit", p.texte_secondaire)
	t.set_color("caret_color", "LineEdit", p.accent)
	t.set_stylebox("normal", "LineEdit", _cadre(p, p.surface, RAYON, 14 * e, 10 * e))
	t.set_stylebox("focus", "LineEdit", _anneau(p, RAYON))

	t.set_stylebox("background", "ProgressBar", _boite(p.surface_2, 6))
	t.set_stylebox("fill", "ProgressBar", _boite(p.accent, 6))
	t.set_color("font_color", "ProgressBar", p.texte)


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


## Boîte avec un filet de bordure d'un pixel, le style des cartes de la maquette.
static func _cadre(p: Palette, couleur: Color, rayon: int, marge_h: float, marge_v: float) -> StyleBoxFlat:
	var b: StyleBoxFlat = _boite(couleur, rayon, marge_h, marge_v)
	b.set_border_width_all(1)
	b.border_color = p.bordure
	return b


# Anneau de focus : contour épais dessiné autour du contrôle, sans fond,
# pour rester visible de loin sur une TV.
static func _anneau(p: Palette, rayon: int, epaisseur: int = 3, debord: int = 4) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.draw_center = false
	b.set_border_width_all(epaisseur)
	b.border_color = p.anneau_focus
	b.set_corner_radius_all(rayon + debord)
	b.set_expand_margin_all(debord)
	b.anti_aliasing = true
	return b


static func _police(chemin: String, graisse: int, espacement: int = 0) -> Font:
	if not ResourceLoader.exists(chemin):
		return null
	var variation := FontVariation.new()
	variation.base_font = load(chemin)
	var tag_graisse: int = TextServerManager.get_primary_interface().name_to_tag("wght")
	variation.variation_opentype = {tag_graisse: graisse}
	variation.spacing_glyph = espacement
	return variation
