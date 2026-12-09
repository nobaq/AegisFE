class_name FabriqueTheme
extends RefCounted
## Construit le Theme Godot à partir d'une palette et du format d'affichage.
# Le thème est généré en code pour que les trois palettes partagent exactement
# les mêmes styles : seules les couleurs et l'échelle changent.

const POLICE_TITRE: String = "res://polices/Fraunces.ttf"
const POLICE_TEXTE: String = "res://polices/Inter.ttf"
const POLICE_CONDENSEE: String = "res://polices/BarlowCondensed-%s.ttf"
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
	_maquette(t, p, e)
	_maquette_cartes(t, p, e)
	_maquette_icones(t, p, e)
	_interlignes(t, e)
	return t


## Taille de police à l'échelle de la palette active, pour les composants.
static func taille(base: int) -> int:
	return roundi(base * Config.palette().echelle)


## Police de texte à la graisse voulue (400 texte, 600 noms, 800 titres), mise en cache.
## Sous Windows, Segoe UI comme la maquette ; ailleurs, Inter (fournie).
## « titre » choisit Fraunces, gardée pour les titres des autres pages.
static func police(graisse: int, titre: bool = false, espacement: int = 0) -> Font:
	var cle: String = "%s/%d/%d" % [titre, graisse, espacement]
	if not _polices.has(cle):
		var segoe: Font = null if titre else _police_systeme("Segoe UI", _graisse_segoe(graisse), espacement)
		_polices[cle] = segoe if segoe != null else _police(POLICE_TITRE if titre else POLICE_TEXTE, graisse, espacement)
	return _polices[cle]


## Titre de jeu de la fiche : Impact sous Windows, sinon Barlow Condensed ExtraBold.
static func police_titre_jeu(espacement: int = 0) -> Font:
	var cle: String = "impact/%d" % espacement
	if not _polices.has(cle):
		var impact: Font = _police_systeme("Impact", 400, espacement)
		_polices[cle] = impact if impact != null else _espacer(police_condensee(850), espacement)
	return _polices[cle]


## Sous-titre de jeu : Bahnschrift (Windows), sinon Barlow Condensed Bold.
static func police_sous_titre_jeu(espacement: int = 0) -> Font:
	var cle: String = "bahnschrift/%d" % espacement
	if not _polices.has(cle):
		var bahn: Font = _police_systeme("Bahnschrift", 700, espacement)
		_polices[cle] = bahn if bahn != null else _espacer(police_condensee(700), espacement)
	return _polices[cle]


# Graisses réellement disponibles dans Segoe UI, choisies comme le ferait un
# navigateur : au-delà de 500 on prend la plus proche au-dessus (800 -> Black).
static func _graisse_segoe(graisse: int) -> int:
	if graisse <= 500:
		return 400 if graisse > 370 else (350 if graisse > 320 else 300)
	for disponible: int in [600, 700, 900]:
		if disponible >= graisse:
			return disponible
	return 900


# Police installée sur le système, ou null si elle n'y est pas (Android…).
static func _police_systeme(nom: String, graisse: int, espacement: int) -> Font:
	if OS.get_name() != "Windows" or OS.get_system_font_path(nom, graisse).is_empty():
		return null
	var systeme := SystemFont.new()
	systeme.font_names = PackedStringArray([nom])
	systeme.font_weight = graisse
	systeme.allow_system_fallback = true
	return _espacer(systeme, espacement)


static func _espacer(base: Font, espacement: int) -> Font:
	if espacement == 0:
		return base
	var variation := FontVariation.new()
	variation.base_font = base
	variation.spacing_glyph = espacement
	return variation


## Texture de dégradé linéaire orientée comme en CSS (0° vers le haut, 90° vers la droite).
static func degrade(couleurs: PackedColorArray, positions: PackedFloat32Array, angle: float) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = positions
	g.colors = couleurs
	var texture := GradientTexture2D.new()
	texture.gradient = g
	var direction := Vector2(sin(deg_to_rad(angle)), -cos(deg_to_rad(angle)))
	# La ligne du dégradé va d'un coin à l'autre, comme en CSS.
	var demi: Vector2 = direction * 0.5 / maxf(absf(direction.x) + absf(direction.y), 0.001)
	texture.fill_from = Vector2(0.5, 0.5) - demi
	texture.fill_to = Vector2(0.5, 0.5) + demi
	texture.width = 4 if is_zero_approx(direction.x) else 256
	texture.height = 4 if is_zero_approx(direction.y) else 256
	return texture


## Barlow Condensed (OFL), pour les titres de jeu : allure d'affiche de cinéma.
## La graisse choisit le fichier : 800 et plus ExtraBold, 650 et plus Bold, sinon SemiBold.
## « taille » est gardée pour les appels existants ; la police n'en dépend plus.
static func police_condensee(graisse: int, _taille: int = 0) -> Font:
	var fichier: String = POLICE_CONDENSEE % ("ExtraBold" if graisse >= 800 else ("Bold" if graisse >= 650 else "SemiBold"))
	if not _polices.has(fichier):
		_polices[fichier] = load(fichier) if ResourceLoader.exists(fichier) else police(graisse)
	return _polices[fichier]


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
	t.set_stylebox("panel", "Voile", _boite(Color(p.ombre, 0.6), 0))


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
	# Gouttière de 15 px, comme la barre de défilement de la maquette : les
	# pages la réservent pour que la mise en page ne saute pas.
	for type: String in ["VScrollBar", "HScrollBar"]:
		var piste: StyleBoxFlat = _boite(Color(0, 0, 0, 0), 4)
		piste.content_margin_left = 7.5 * e
		piste.content_margin_right = 7.5 * e
		piste.content_margin_top = 7.5 * e
		piste.content_margin_bottom = 7.5 * e
		t.set_stylebox("scroll", type, piste)
		t.set_stylebox("grabber", type, _poignee(p.bordure, type, e))
		t.set_stylebox("grabber_highlight", type, _poignee(p.texte_secondaire, type, e))
		t.set_stylebox("grabber_pressed", type, _poignee(p.accent, type, e))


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
	# Mode Canapé (interface agrandie, vue de loin) : anneau plus épais, avec un halo.
	if p.echelle > 1.0:
		epaisseur += 2
		debord += 2
	var b := StyleBoxFlat.new()
	b.draw_center = false
	b.set_border_width_all(epaisseur)
	b.border_color = p.anneau_focus
	b.set_corner_radius_all(rayon + debord)
	b.set_expand_margin_all(debord)
	if p.echelle > 1.0:
		b.shadow_color = Color(p.anneau_focus, 0.45)
		b.shadow_size = 10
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


# --- Styles du kit d'interface (maquette 1536 × 1060, styles.css) ---
# Les tailles sont celles de la maquette en pixels, multipliées par l'échelle.

static func _maquette(t: Theme, p: Palette, e: float) -> void:
	# Barre latérale : dégradé oblique du bleu de surface vers un bleu plus noir.
	t.set_type_variation("BarreLaterale", "PanelContainer")
	var fond_barre := StyleBoxTexture.new()
	fond_barre.texture = degrade(PackedColorArray([p.surface, p.surface.lerp(p.fond, 0.55), p.fond.darkened(0.2)]),
		PackedFloat32Array([0.01, 0.53, 1.0]), 167.0)
	t.set_stylebox("panel", "BarreLaterale", fond_barre)

	# Entrées de navigation : 13 px, rayon 8, liseré cuivré quand actives.
	var marge: float = 9.0 * e
	t.set_type_variation("EntreeBarre", "Button")
	var repos: StyleBoxFlat = _boite(Color(0, 0, 0, 0), 8, marge, marge)
	repos.set_border_width_all(1)
	repos.border_color = Color(0, 0, 0, 0)
	var survol: StyleBoxFlat = repos.duplicate() as StyleBoxFlat
	survol.bg_color = Color(p.texte, 0.05)
	_styles_bouton(t, "EntreeBarre", p, repos, survol, survol)
	t.set_stylebox("focus", "EntreeBarre", _anneau(p, 8, 2, 3))
	t.set_font_size("font_size", "EntreeBarre", roundi(13 * e))
	for etat: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(etat, "EntreeBarre", p.texte_clair())
	t.set_type_variation("EntreeBarreActive", "EntreeBarre")
	var actif: StyleBoxFlat = _boite(Color(p.accent.darkened(0.1), 0.13), 8, marge, marge)
	actif.set_border_width_all(1)
	actif.border_width_left = roundi(3 * e)
	actif.border_color = Color(p.accent.darkened(0.1), 0.38)
	actif.border_blend = false
	for etat: String in ["normal", "hover", "pressed", "hover_pressed"]:
		t.set_stylebox(etat, "EntreeBarreActive", actif)
	for etat: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(etat, "EntreeBarreActive", p.accent_doux())

	# Champ de recherche et bouton carré de la barre haute (39 px, rayon 8).
	t.set_type_variation("ChampRecherche", "Button")
	var champ: StyleBoxFlat = _boite(p.champ(), 8, 13 * e, 8 * e)
	champ.set_border_width_all(1)
	champ.border_color = p.filet(0.22)
	var champ_survol: StyleBoxFlat = champ.duplicate() as StyleBoxFlat
	champ_survol.bg_color = p.champ().lightened(0.06)
	_styles_bouton(t, "ChampRecherche", p, champ, champ_survol, champ_survol)
	for etat: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		t.set_color(etat, "ChampRecherche", p.texte_clair())
	t.set_font("font", "ChampRecherche", police(400))
	t.set_font_size("font_size", "ChampRecherche", roundi(13 * e))
	t.set_constant("h_separation", "ChampRecherche", roundi(10 * e))
	t.set_constant("icon_max_width", "ChampRecherche", roundi(17 * e))
	t.set_type_variation("BoutonIcone", "ChampRecherche")
	var carre: StyleBoxFlat = champ.duplicate() as StyleBoxFlat
	carre.set_content_margin_all(0)
	var carre_survol: StyleBoxFlat = champ_survol.duplicate() as StyleBoxFlat
	carre_survol.set_content_margin_all(0)
	_styles_bouton(t, "BoutonIcone", p, carre, carre_survol, carre_survol)
	for etat: String in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		t.set_color(etat, "BoutonIcone", p.texte_clair())

	# Fil d'Ariane de la barre haute : lien discret.
	t.set_type_variation("Lien", "Button")
	var vide := StyleBoxEmpty.new()
	_styles_bouton(t, "Lien", p, vide, vide, vide)
	t.set_font_size("font_size", "Lien", roundi(13 * e))
	t.set_constant("h_separation", "Lien", roundi(8 * e))
	t.set_constant("icon_max_width", "Lien", roundi(15 * e))
	for etat: String in ["font_color", "font_pressed_color", "font_hover_pressed_color", "icon_normal_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		t.set_color(etat, "Lien", p.texte_secondaire.lightened(0.15))
	for etat: String in ["font_hover_color", "icon_hover_color"]:
		t.set_color(etat, "Lien", p.texte)

	# Touche de clavier (Ctrl K, Échap) : petit cadre, texte 11 px.
	t.set_type_variation("Touche", "PanelContainer")
	var touche: StyleBoxFlat = _boite(Color(0, 0, 0, 0), 4, 6 * e, 2 * e)
	touche.set_border_width_all(1)
	touche.border_color = p.filet(0.22)
	t.set_stylebox("panel", "Touche", touche)
	t.set_type_variation("TexteTouche", "Label")
	t.set_font_size("font_size", "TexteTouche", roundi(11 * e))
	t.set_color("font_color", "TexteTouche", p.texte_secondaire)

	# Onglets « Captures & vidéo / Boîte & disque » : pilule sombre, onglet actif cuivré.
	t.set_type_variation("Onglets", "PanelContainer")
	var onglets: StyleBoxFlat = _boite(p.fond.lerp(p.surface, 0.5), 8, 4 * e, 4 * e)
	onglets.set_border_width_all(1)
	onglets.border_color = Color(p.texte_secondaire.lightened(0.1), 0.3)
	t.set_stylebox("panel", "Onglets", onglets)
	t.set_type_variation("Onglet", "Button")
	var onglet: StyleBoxFlat = _boite(Color(0, 0, 0, 0), 5, 11 * e, 4.5 * e)
	var onglet_actif: StyleBoxFlat = _boite(Color(p.accent.darkened(0.05), 0.2), 5, 11 * e, 4.5 * e)
	var onglet_survol: StyleBoxFlat = _boite(Color(p.texte, 0.05), 5, 11 * e, 4.5 * e)
	_styles_bouton(t, "Onglet", p, onglet, onglet_survol, onglet_actif)
	t.set_stylebox("focus", "Onglet", _anneau(p, 5, 2, 3))
	t.set_font("font", "Onglet", police(650))
	t.set_font_size("font_size", "Onglet", roundi(12 * e))
	for etat: String in ["font_color", "font_hover_color", "font_focus_color"]:
		t.set_color(etat, "Onglet", p.texte_secondaire.lightened(0.2))
	for etat: String in ["font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(etat, "Onglet", p.accent_doux())

	# Bouton secondaire du bandeau (Favoris, Options) : sombre, translucide, rayon 7.
	t.set_type_variation("BoutonDoux", "Button")
	var doux: StyleBoxFlat = _boite(Color(p.champ().darkened(0.12), 0.87), 7, 13 * e, 8 * e)
	doux.set_border_width_all(1)
	doux.border_color = Color(p.texte_secondaire.lightened(0.4), 0.38)
	var doux_survol: StyleBoxFlat = doux.duplicate() as StyleBoxFlat
	doux_survol.bg_color = Color(p.champ().lightened(0.08), 0.92)
	_styles_bouton(t, "BoutonDoux", p, doux, doux_survol, doux_survol)
	t.set_stylebox("focus", "BoutonDoux", _anneau(p, 7, 2, 3))
	t.set_font("font", "BoutonDoux", police(600))
	t.set_font_size("font_size", "BoutonDoux", roundi(13 * e))
	t.set_constant("h_separation", "BoutonDoux", roundi(8 * e))
	t.set_constant("icon_max_width", "BoutonDoux", roundi(19 * e))
	for etat: String in ["font_pressed_color", "font_hover_pressed_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		t.set_color(etat, "BoutonDoux", p.texte)

	# Titres de section (« En images », « Informations ») : Segoe UI Black serré.
	t.set_type_variation("TitreSection", "Label")
	t.set_font("font", "TitreSection", police(800, false, -1))
	t.set_font_size("font_size", "TitreSection", roundi(25 * e))

	# Textes de 13 px (lignes d'informations, méta, à propos).
	t.set_type_variation("Texte13", "Label")
	t.set_font_size("font_size", "Texte13", roundi(13 * e))
	t.set_type_variation("Discret13", "Label")
	t.set_font_size("font_size", "Discret13", roundi(13 * e))
	t.set_color("font_color", "Discret13", p.texte_secondaire)


## Gouttière réservée à droite des pages pour la barre de défilement (maquette : 15 px).
const GOUTTIERE: float = 15.0


## Marge latérale des pages et de la barre haute selon la largeur de la fenêtre
## (styles.css : 30 px, 19 px sous 1110 px, 13 px sous 650 px ou au toucher).
static func marge_page(largeur: float) -> float:
	var marges: float = Config.palette().marges
	if Config.format_effectif() == "tactile" or largeur <= 650.0:
		return 13.0 * marges
	return (19.0 if largeur < 1110.0 else 30.0) * marges


# Boutons dont le dessin est fait par leurs enfants (cartes de médias, ligne
# Statut) : aucun fond, seulement l'anneau de focus.
static func _maquette_cartes(t: Theme, p: Palette, _e: float) -> void:
	var vide := StyleBoxEmpty.new()
	t.set_type_variation("CarteMedia", "Button")
	_styles_bouton(t, "CarteMedia", p, vide, vide, vide)
	t.set_stylebox("focus", "CarteMedia", _anneau(p, 10, 3, 4))
	t.set_type_variation("LigneBouton", "Button")
	var survol := _boite(Color(p.texte, 0.04), 6)
	_styles_bouton(t, "LigneBouton", p, vide, survol, survol)
	t.set_stylebox("focus", "LigneBouton", _anneau(p, 6, 2, 3))


# Poignée de 6 px au milieu de la gouttière de 15 px : Godot la dessine sur
# toute la largeur de la barre, des marges négatives l'amincissent.
static func _poignee(couleur: Color, type: String, e: float) -> StyleBoxFlat:
	var b: StyleBoxFlat = _boite(couleur, 4)
	if type == "VScrollBar":
		b.expand_margin_left = -4.5 * e
		b.expand_margin_right = -4.5 * e
	else:
		b.expand_margin_top = -4.5 * e
		b.expand_margin_bottom = -4.5 * e
	return b


# Petit bouton carré du bandeau (Options) : sans marge intérieure, 40 × 44 px.
static func _maquette_icones(t: Theme, _p: Palette, e: float) -> void:
	t.set_type_variation("BoutonDouxIcone", "BoutonDoux")
	for etat: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var source: StyleBox = t.get_stylebox(etat, "BoutonDoux")
		var copie: StyleBox = source.duplicate() as StyleBox
		copie.content_margin_left = 0
		copie.content_margin_right = 0
		t.set_stylebox(etat, "BoutonDouxIcone", copie)
	t.set_constant("icon_max_width", "BoutonDouxIcone", roundi(17 * e))


# Textes de 13 px à interligne 1,5 comme le corps de la maquette (19,5 px).
static func _interlignes(t: Theme, e: float) -> void:
	var px: int = roundi(13 * e)
	var ecart: int = roundi(19.5 * e - police(400).get_height(px))
	t.set_constant("line_spacing", "Texte13", ecart)
	t.set_constant("line_spacing", "Discret13", ecart)
