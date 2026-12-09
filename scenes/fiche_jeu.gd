extends Page
## Fiche d'un jeu, d'après la maquette du kit d'interface (1536 × 1060).
## En haut, un bandeau compact : plateforme, titre, année · genre · studio,
## Jouer / Favoris / Options, et la jaquette à droite.
## Dessous, « En images » (Captures & vidéo / Boîte & disque) puis « À propos »,
## et le panneau Informations (le statut s'y change). Les réglages plus rares
## (émulateur, exécutable, médias, ScreenScraper, description) sont dans Options.
# Paramètres : {"id": identifiant du jeu}.
# Les tailles sont celles de la maquette, en pixels à 1536 px de large ; les
# blocs suivent la largeur disponible en gardant les proportions de la grille.

const STATUTS: Array[String] = ["jamais", "en-cours", "termine"]
const FILTRES_IMAGES: PackedStringArray = ["*.png, *.jpg, *.jpeg, *.webp, *.bmp ; Images"]
const FILTRES_VIDEOS: PackedStringArray = ["*.ogv, *.mp4, *.mkv, *.webm, *.avi, *.mov ; Vidéos"]
## Grille du bas : médias 2,7 parts, Informations 1 part (226 px au moins).
const PARTS_MEDIAS: float = 2.7
const LARGEUR_MIN_INFOS: float = 226.0
## Carte vidéo 1,14 part, vignettes 1 part ; la carte vidéo est au format 4 / 2,5.
const PARTS_VIDEO: float = 1.14
const FORMAT_VIDEO: float = 4.0 / 2.5
## Part maximale de la hauteur de fenêtre occupée par une image de la galerie.
const HAUTEUR_MEDIAS_MAX: float = 0.5
## Cartes de l'onglet Boîte & disque : format 4 / 4,5.
const FORMAT_BOITE: float = 4.0 / 4.5
const VIGNETTES_MAX: int = 4
## Filtre des visuels de la maquette (saturation, luminosité).
const CODE_FILTRE: String = """
shader_type canvas_item;
uniform float saturation = 1.0;
uniform float luminosite = 1.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float l = dot(c.rgb, vec3(0.2126, 0.7152, 0.0722));
	c.rgb = clamp(mix(vec3(l), c.rgb, saturation) * luminosite, 0.0, 1.0);
	COLOR = c * COLOR;
}
"""

## Onglet des médias, gardé d'une fiche à l'autre.
static var _onglet_medias: String = "en_jeu"
static var _filtre: Shader

var _fiche: Dictionary = {}
var _console: String = ""
var _colonne: VBoxContainer
var _defilement: Control
var _bouton_jouer: Button
var _bouton_favori: Button
var _bouton_statut: Button
var _valeur_statut: Label
var _valeur_emulateur: Label
var _actions_haut: Control
var _zone_medias: VBoxContainer
var _edition: TextEdit
## Toutes les images, dans l'ordre de la visionneuse : {chemin, legende, relatif}.
var _galerie: Array[Dictionary] = []
## Onglet « Captures & vidéo » : index dans _galerie, ou -1 pour la vidéo.
var _en_jeu: Array[int] = []
## Onglet « Boîte & disque » : index dans _galerie.
var _boite: Array[int] = []
## Jeux proposés par ScreenScraper pour le choix manuel : [{gameid, titre, annee}].
var _choix_ss: Array = []

# Message et choix ScreenScraper : encart en bas à droite, comme la notice de la maquette.
var _notice: PanelContainer
var _message: Label
var _zone_choix: HFlowContainer
var _attente_largeur: Timer
## Largeur de colonne de la dernière construction : un redimensionnement qui
## ne la change pas (hauteur seule) ne reconstruit rien.
var _largeur_construite: float = -1.0

# Clip de la carte vidéo, figé sur une image (miniature).
var _video: VideoStreamPlayer

# Menu Options (par-dessus la page).
var _options: Control
var _contenu_options: VBoxContainer
var _bouton_coeur: Button

# Visionneuse plein écran (images et vidéo).
# Succès RetroAchievements : réponse gardée d'une reconstruction à l'autre.
var _ra_resultat: Dictionary = {}
var _ra_erreur: String = ""
var _ra_demande: bool = false
var _ra_zone: VBoxContainer
var _visionneuse: Control
var _vue: TextureRect
var _lecteur: VideoStreamPlayer
var _legende: Label
var _bouton_fermer: Button
var _bouton_retirer: Button
var _index_vue: int = 0


func titre_page() -> String:
	return _fiche.get("titre", "")


func fil_ariane() -> Array[Dictionary]:
	if _fiche.is_empty():
		return []
	return [
		{"texte": Plateformes.nom(_console), "page": "liste_jeux", "parametres": {"console": _console}},
		{"texte": tr("Fiche du jeu")},
	]


func controle_initial() -> Control:
	if _bouton_jouer != null:
		return _bouton_jouer
	return super()


func gerer_retour() -> bool:
	if _visionneuse != null and _visionneuse.visible:
		_fermer_visionneuse()
		return true
	if _options != null and _options.visible:
		_fermer_options("options")
		return true
	if _edition != null:
		_annuler_description()
		return true
	return false


func _ready() -> void:
	_fiche = Bibliotheque.jeu(parametres.get("id", ""))
	_colonne = creer_colonne()
	_defilement = get_child(get_child_count() - 1)
	if _fiche.is_empty():
		entete(_colonne, tr("Jeu introuvable"))
		_colonne.add_child(bouton(tr("Retour"), "retour", "retour", demander.bind("retour", {})))
		return
	_console = Bibliotheque.console_de(_fiche["id"])
	if not _fiche["medias"] is Dictionary:
		_fiche["medias"] = {}
	Scraper.medias_modifies.connect(_sur_medias)
	Scraper.ss_jeu_traite.connect(_sur_ss_traite)
	Scraper.ss_recherche_terminee.connect(_sur_ss_recherche)
	Scraper.ss_jaquettes_recues.connect(_sur_ss_jaquettes)
	Succes.progression_recue.connect(_sur_progression_ra)
	_creer_notice()
	_construire()
	_creer_options()
	_creer_visionneuse()
	# Les tailles de texte et les paliers dépendent de la largeur de la fenêtre.
	_attente_largeur = Timer.new()
	_attente_largeur.one_shot = true
	_attente_largeur.wait_time = 0.2
	_attente_largeur.timeout.connect(func() -> void:
		# Seule la hauteur a changé : la mise en page reste valable.
		if _edition == null and absf(_largeur_colonne() - _largeur_construite) >= 1.0:
			_reconstruire(_cle_focus_actuelle()))
	add_child(_attente_largeur)
	get_viewport().size_changed.connect(func() -> void:
		if is_inside_tree():
			_attente_largeur.start())


func _process(_delta: float) -> void:
	if _notice != null:
		_notice.visible = not _message.text.is_empty() or _zone_choix.get_child_count() > 0


## Largeur de la fenêtre en pixels de la maquette (les paliers de styles.css).
func _largeur_fenetre() -> float:
	return get_viewport_rect().size.x


## Largeur de la colonne de contenu, d'après la zone qui accueille la page
## (sa taille ne dépend pas du contenu) : marges, gouttière et plafond déduits.
func _largeur_colonne() -> float:
	var e: float = echelle()
	var zone: Control = get_parent() as Control
	var largeur: float = zone.size.x if zone != null and zone.size.x > 0.0 else size.x
	var marges: float = 2.0 * FabriqueTheme.marge_page(_largeur_fenetre()) * e + FabriqueTheme.GOUTTIERE * e
	return minf(largeur - marges, LARGEUR_MAX * e)


func _construire() -> void:
	vider(_colonne)
	_edition = null
	_video = null
	_message.text = ""
	var e: float = echelle()
	_largeur_construite = _largeur_colonne()
	_colonne.add_theme_constant_override("separation", roundi(24 * e))
	_construire_galerie()
	_bandeau(e)
	# Deux colonnes (médias 2,7 parts, Informations 1 part, écart 22 px) ;
	# sous 900 px ou hors format bureau, tout s'empile, Informations en dernier.
	var vw: float = _largeur_fenetre()
	var large: bool = Config.format_effectif() == "bureau" and vw > 900.0
	var corps: BoxContainer = HBoxContainer.new() if large else VBoxContainer.new()
	corps.add_theme_constant_override("separation", roundi((22 if vw >= 1110.0 else 15) * e))
	_colonne.add_child(corps)
	var gauche := VBoxContainer.new()
	gauche.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gauche.size_flags_stretch_ratio = PARTS_MEDIAS
	gauche.add_theme_constant_override("separation", roundi(14 * e))
	corps.add_child(gauche)
	_medias(gauche, e)
	_a_propos(gauche, e)
	_mon_avis(gauche, e)
	_defis_famille(gauche, e)
	_succes_ra(gauche, e)
	_informations(corps, e, large)
	_afficher_choix_ss(e)
	_verifier_emulateur()


func _reconstruire(cle: String) -> void:
	_construire()
	focaliser.call_deferred(cle)


func _cle_focus_actuelle() -> String:
	var focus: Control = get_viewport().gui_get_focus_owner()
	return String(focus.get_meta("cle", "")) if focus != null and is_ancestor_of(focus) else ""


func _texte(texte: String, variation: String) -> Label:
	var l := Label.new()
	l.text = texte
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not variation.is_empty():
		l.theme_type_variation = variation
	return l


func _rangee(e: float) -> HFlowContainer:
	var rangee := HFlowContainer.new()
	rangee.add_theme_constant_override("h_separation", roundi(12 * e))
	rangee.add_theme_constant_override("v_separation", roundi(12 * e))
	return rangee


func _espace(hauteur: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = hauteur
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _pastille(couleur: Color, cote: float, lueur: float = 0.0) -> Panel:
	var point := Panel.new()
	var rond := StyleBoxFlat.new()
	rond.bg_color = couleur
	rond.set_corner_radius_all(99)
	rond.anti_aliasing = true
	if lueur > 0.0:
		rond.shadow_color = Color(couleur, 0.8)
		rond.shadow_size = roundi(lueur)
	point.add_theme_stylebox_override("panel", rond)
	point.custom_minimum_size = Vector2(cote, cote)
	point.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	point.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return point


func _icone(chemin: String, cote: float, couleur: Color) -> TextureRect:
	var image := TextureRect.new()
	image.texture = load(chemin)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2(cote, cote)
	image.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	image.modulate = couleur
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return image


## Filtre saturation / luminosité des visuels (styles.css : filter).
static func _materiau(saturation: float, luminosite: float) -> ShaderMaterial:
	if _filtre == null:
		_filtre = Shader.new()
		_filtre.code = CODE_FILTRE
	var m := ShaderMaterial.new()
	m.shader = _filtre
	m.set_shader_parameter("saturation", saturation)
	m.set_shader_parameter("luminosite", luminosite)
	return m


## Titre de section : filet cuivré de 3 × 20 px puis le titre en Segoe UI Black.
func _titre_section(texte: String, e: float, taille: float = 25.0, filet: bool = true) -> HBoxContainer:
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(10 * e))
	if filet:
		var barre := Panel.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Config.palette().accent
		style.set_corner_radius_all(2)
		style.shadow_color = Color(Config.palette().accent, 0.5)
		style.shadow_size = roundi(6 * e)
		barre.add_theme_stylebox_override("panel", style)
		barre.custom_minimum_size = Vector2(3, 20) * e
		barre.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ligne.add_child(barre)
	var titre: Label = _texte(texte, "TitreSection")
	titre.autowrap_mode = TextServer.AUTOWRAP_OFF
	titre.add_theme_font_size_override("font_size", roundi(taille * e))
	ligne.add_child(_interligne_css(titre, 1.16))
	return ligne


# --- Bandeau : illustration, titre, détails, actions, jaquette ---
# Compact, comme la reprise rapide de l'accueil : l'illustration en fond sous
# un voile sombre à gauche, le texte lisible dessus, la jaquette droite à
# droite. Le reste de la fiche apparaît dès l'ouverture.

const HAUTEUR_BANDEAU: float = 260.0
const HAUTEUR_BANDEAU_TACTILE: float = 300.0


func _bandeau(e: float) -> void:
	var p: Palette = Config.palette()
	var vw: float = _largeur_fenetre()
	var tactile: bool = Config.format_effectif() == "tactile" or vw <= 650.0
	var couleur: Color = Plateformes.couleur(_console)

	var cadre: PanelContainer = Affichage.cadre_arrondi(16 * e, Color(p.accent, 0.25), Color(p.ombre, 0.35), 18 * e, Vector2(0, 8) * e)
	cadre.custom_minimum_size.y = (HAUTEUR_BANDEAU_TACTILE if tactile else HAUTEUR_BANDEAU) * e
	_colonne.add_child(cadre)
	var interieur: Control = cadre.get_meta("interieur")
	# Fond aux couleurs de la console, puis l'illustration quand elle arrive.
	interieur.add_child(Affichage.rect_degrade(PackedColorArray([couleur.darkened(0.55), p.surface]), PackedFloat32Array([0.0, 1.0]), 110.0))
	interieur.add_child(_illustration_bandeau())
	# Voile sombre à gauche (en bas au format étroit) : le texte reste lisible.
	if tactile:
		interieur.add_child(Affichage.rect_degrade(PackedColorArray([Color(p.fond, 0.1), Color(p.fond, 0.8), Color(p.fond, 0.97)]),
			PackedFloat32Array([0.0, 0.45, 1.0]), 0.0))
	else:
		interieur.add_child(Affichage.rect_degrade(PackedColorArray([Color(p.fond, 0.96), Color(p.fond, 0.78), Color(p.fond, 0.1)]),
			PackedFloat32Array([0.0, 0.5, 1.0]), 90.0))

	var marge := MarginContainer.new()
	for cote: String in ["left", "right"]:
		marge.add_theme_constant_override("margin_" + cote, roundi((18 if tactile else 30) * e))
	for cote: String in ["top", "bottom"]:
		marge.add_theme_constant_override("margin_" + cote, roundi((18 if tactile else 24) * e))
	Affichage.poser_dessus(cadre, marge)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(28 * e))
	marge.add_child(ligne)

	var textes := VBoxContainer.new()
	textes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	textes.alignment = BoxContainer.ALIGNMENT_END if tactile else BoxContainer.ALIGNMENT_CENTER
	textes.add_theme_constant_override("separation", roundi(6 * e))
	ligne.add_child(textes)
	textes.add_child(_badge_plateforme(e))

	var titre := Label.new()
	titre.text = String(_fiche["titre"])
	titre.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	titre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titre.max_lines_visible = 2
	titre.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	titre.add_theme_font_override("font", FabriqueTheme.police_titre_jeu(0))
	titre.add_theme_font_size_override("font_size", roundi((34.0 if tactile else clampf(0.028 * vw, 36.0, 46.0)) * e))
	titre.add_theme_color_override("font_color", p.texte)
	_ombre(titre, 0.5)
	textes.add_child(titre)
	# Logo du jeu (ScreenScraper « wheel ») à la place du titre, quand il existe :
	# le titre reste en repli tant que l'image n'est pas prête.
	var logo_relatif: String = String(_fiche["medias"].get("logo", "")) if _fiche["medias"] is Dictionary else ""
	if not logo_relatif.is_empty() and FileAccess.file_exists(Config.chemin_donnees(logo_relatif)):
		var logo := TextureRect.new()
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		logo.custom_minimum_size = Vector2((300.0 if tactile else 440.0) * e, (72.0 if tactile else 104.0) * e)
		logo.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		logo.visible = false
		textes.add_child(logo)
		textes.move_child(logo, titre.get_index())
		var ref_logo: WeakRef = weakref(logo)
		var ref_titre: WeakRef = weakref(titre)
		Scraper.texture_fichier(Config.chemin_donnees(logo_relatif), 300, func(tex: Texture2D) -> void:
			var l: TextureRect = ref_logo.get_ref() as TextureRect
			var t: Label = ref_titre.get_ref() as Label
			if tex == null or l == null or t == null:
				return
			# Logo très large : on garde la hauteur prévue, la largeur suit.
			l.custom_minimum_size.x = minf(l.custom_minimum_size.y * tex.get_width() / maxf(1.0, tex.get_height()), l.custom_minimum_size.x)
			l.texture = tex
			l.visible = true
			t.visible = false)

	# Année · genre · studio, en une ligne discrète.
	var details: PackedStringArray = []
	for valeur: String in [Affichage.annee(_fiche["annee"]), String(_fiche["genre"]), String(_fiche["studio"])]:
		if not valeur.strip_edges().is_empty() and valeur != "—":
			details.append(valeur)
	if not details.is_empty():
		var ligne_details: Label = _texte("  ·  ".join(details), "TexteSecondaire")
		ligne_details.max_lines_visible = 2
		ligne_details.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		textes.add_child(ligne_details)

	textes.add_child(_espace(8 * e))
	_actions_haut = _actions(e)
	textes.add_child(_actions_haut)

	# Jaquette droite à droite, sauf au format étroit.
	if not tactile:
		var ratio: float = Bibliotheque.ratio_jaquette(_fiche)
		var hauteur: float = (HAUTEUR_BANDEAU - 48.0) * e
		var jaquette: PanelContainer = Affichage.jaquette(_fiche, _console, Vector2(hauteur * ratio, hauteur), e)
		jaquette.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ligne.add_child(jaquette)


# Illustration (fanart), sinon capture ou écran titre, en fondu ; sans visuel,
# le dégradé de la console suffit.
func _illustration_bandeau() -> TextureRect:
	var image := TextureRect.new()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.material = _materiau(1.1, 1.0)
	image.modulate.a = 0.0
	var medias: Dictionary = _fiche["medias"]
	for cle: String in ["fanart", "capture", "titre_ecran"]:
		var relatif: String = String(medias.get(cle, ""))
		if relatif.is_empty() or not FileAccess.file_exists(Config.chemin_donnees(relatif)):
			continue
		var ref: WeakRef = weakref(image)
		Scraper.texture(relatif, func(tex: Texture2D) -> void:
			var vivante: TextureRect = ref.get_ref() as TextureRect
			if tex != null and vivante != null:
				vivante.texture = tex
				vivante.create_tween().tween_property(vivante, "modulate:a", 0.6, 0.3))
		break
	return image


# Badge « ● PLAYSTATION 2 » : capitales espacées, cuivre sur brun translucide.
func _badge_plateforme(e: float) -> Control:
	var p: Palette = Config.palette()
	var badge := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(p.accent.darkened(0.8), 0.79)
	style.set_border_width_all(1)
	style.border_color = Color(p.accent, 0.5)
	style.set_corner_radius_all(roundi(5 * e))
	style.content_margin_left = 10 * e
	style.content_margin_right = 10 * e
	style.content_margin_top = 6.75 * e
	style.content_margin_bottom = 6.75 * e
	style.anti_aliasing = true
	badge.add_theme_stylebox_override("panel", style)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(8 * e))
	badge.add_child(ligne)
	ligne.add_child(_pastille(p.accent, 7 * e, 6 * e))
	var nom: Label = _texte(Plateformes.nom(_console).to_upper(), "")
	nom.autowrap_mode = TextServer.AUTOWRAP_OFF
	nom.add_theme_font_override("font", FabriqueTheme.police(750, false, roundi(1.75 * e)))
	nom.add_theme_font_size_override("font_size", roundi(11 * e))
	nom.add_theme_color_override("font_color", p.accent_doux())
	ligne.add_child(nom)
	return badge



# Interligne serré à la manière de CSS : chaque ligne occupe « facteur » fois
# la taille de police, les jambages débordent à parts égales en haut et en bas
# (Godot, lui, garde toute la hauteur de la police au-dessus de la 1re ligne).
func _interligne_css(label: Label, facteur: float) -> MarginContainer:
	var police: Font = label.get_theme_font("font")
	var px: int = label.get_theme_font_size("font_size")
	var debord: int = roundi((police.get_height(px) - facteur * px) / 2.0)
	var marge := MarginContainer.new()
	marge.add_theme_constant_override("margin_top", -debord)
	marge.add_theme_constant_override("margin_bottom", -debord)
	marge.add_child(label)
	return marge


# Le texte reste lisible quelle que soit l'illustration derrière.
func _ombre(label: Label, force: float = 0.6) -> void:
	label.add_theme_color_override("font_shadow_color", Color(Config.palette().ombre_teintee, force))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", roundi(4 * echelle()))
	label.add_theme_constant_override("shadow_outline_size", roundi(10 * echelle()))


# Jouer (dégradé cuivré, 44 px), Favoris, Options ; Retour au toucher.
func _actions(e: float) -> Control:
	var ligne: HFlowContainer = _rangee(e)
	ligne.add_theme_constant_override("h_separation", roundi(10 * e))
	_bouton_jouer = _bouton_or(tr("Jouer"), e)
	ligne.add_child(_bouton_jouer)
	# Sauvegarde de fin de partie : on repart d'où l'on s'était arrêté.
	if not Lanceur.etat_reprise(_fiche).is_empty():
		var reprendre: Button = bouton(tr("Reprendre"), "reprendre_etat", "recents", func() -> void:
			_message.text = ""
			if Lanceur.lancer(_fiche["id"], true):
				_message.text = tr("Reprise de la partie…"))
		reprendre.theme_type_variation = "BoutonDoux"
		reprendre.custom_minimum_size.y = 44 * e
		reprendre.tooltip_text = tr("Relance le jeu sur l'état enregistré à la fin de la dernière partie.")
		ligne.add_child(reprendre)
	_bouton_favori = bouton(tr("Favoris"), "favori", "favoris", _basculer_favori)
	_bouton_favori.theme_type_variation = "BoutonDoux"
	_bouton_favori.custom_minimum_size.y = 44 * e
	ligne.add_child(_bouton_favori)
	_actualiser_favori()
	# Manuel (PDF de ScreenScraper) : ouvert dans la visionneuse PDF du système,
	# Godot ne sachant pas afficher un PDF lui-même.
	var manuel: String = String(_fiche["medias"].get("manuel", "")) if _fiche["medias"] is Dictionary else ""
	if not manuel.is_empty() and FileAccess.file_exists(Config.chemin_donnees(manuel)):
		var b_manuel: Button = bouton(tr("Manuel"), "manuel", "collection", func() -> void:
			OS.shell_open(ProjectSettings.globalize_path(Config.chemin_donnees(manuel))))
		b_manuel.theme_type_variation = "BoutonDoux"
		b_manuel.custom_minimum_size.y = 44 * e
		ligne.add_child(b_manuel)
	var options: Button = bouton("", "options", "plus_options", _ouvrir_options)
	options.theme_type_variation = "BoutonDouxIcone"
	options.tooltip_text = tr("Options du jeu")
	options.custom_minimum_size = Vector2(40, 44) * e
	options.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ligne.add_child(options)
	# Au toucher, pas de touche Retour : un bouton la remplace.
	if Config.format_effectif() == "tactile":
		var retour: Button = bouton(tr("Retour"), "retour", "retour", demander.bind("retour", {}))
		retour.theme_type_variation = "BoutonDoux"
		retour.custom_minimum_size.y = 44 * e
		ligne.add_child(retour)
	return ligne


# Bouton Jouer : dégradé cuivré (109°), liseré clair et halo, texte sombre.
# Le dégradé est dessiné par ses enfants ; le bouton garde focus et appui.
func _bouton_or(texte: String, e: float) -> Button:
	var p: Palette = Config.palette()
	var b: Button = bouton("", "jouer", "", _jouer)
	b.theme_type_variation = "CarteMedia"
	b.tooltip_text = texte
	b.add_theme_stylebox_override("focus", _anneau_bouton(7 * e))
	var cadre: PanelContainer = Affichage.cadre_arrondi(7 * e, p.accent.lightened(0.35),
		Color(p.accent.darkened(0.03), 0.32), 14 * e, Vector2(0, 5) * e)
	cadre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(cadre)
	var interieur: Control = cadre.get_meta("interieur")
	interieur.add_child(Affichage.rect_degrade(PackedColorArray([p.accent.lightened(0.22), p.accent.lerp(p.accent_chaud, 0.25)]),
		PackedFloat32Array([0.0, 1.0]), 109.0))
	var centre := CenterContainer.new()
	interieur.add_child(centre)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(8 * e))
	centre.add_child(ligne)
	ligne.add_child(_icone("res://icones/jouer.svg", 17 * e, p.texte_sur_accent))
	var libelle: Label = _texte(texte, "")
	libelle.autowrap_mode = TextServer.AUTOWRAP_OFF
	var police: Font = FabriqueTheme.police(800)
	libelle.add_theme_font_override("font", police)
	libelle.add_theme_font_size_override("font_size", roundi(13 * e))
	libelle.add_theme_color_override("font_color", p.texte_sur_accent)
	ligne.add_child(libelle)
	var largeur: float = police.get_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(13 * e)).x
	# 24 px de part et d'autre, icône de 19 px (son cadre SVG), écart 8, liseré.
	b.custom_minimum_size = Vector2(largeur + (19 + 8 + 2 * 24 + 2) * e, 44 * e)
	Affichage.ignorer_souris(cadre)
	return b


func _anneau_bouton(rayon: float) -> StyleBoxFlat:
	var anneau := StyleBoxFlat.new()
	anneau.draw_center = false
	anneau.set_border_width_all(3)
	anneau.border_color = Config.palette().anneau_focus
	anneau.set_corner_radius_all(roundi(rayon + 4))
	anneau.set_expand_margin_all(4)
	anneau.anti_aliasing = true
	return anneau


func _jouer() -> void:
	_message.text = ""
	if Lanceur.lancer(_fiche["id"]):
		_message.text = tr("Lancement…")


func _basculer_favori() -> void:
	Bibliotheque.basculer_favori(_fiche["id"])
	_actualiser_favori()


func _actualiser_favori() -> void:
	var favori: bool = _fiche["favori"]
	_bouton_favori.icon = load("res://icones/favori_plein.svg" if favori else "res://icones/favoris.svg")
	_bouton_favori.tooltip_text = tr("Retirer des favoris") if favori else tr("Ajouter aux favoris")
	# Favori : l'étoile pleine et le texte passent au cuivre, comme dans la maquette.
	var couleur: Color = Config.palette().accent if favori else Config.palette().texte
	for etat: String in ["font_color", "font_hover_color", "font_focus_color", "icon_normal_color", "icon_hover_color", "icon_focus_color"]:
		_bouton_favori.add_theme_color_override(etat, couleur)


func _statut_suivant() -> void:
	var i: int = STATUTS.find(String(_fiche["statut"]))
	Bibliotheque.definir_statut(_fiche["id"], STATUTS[(i + 1) % STATUTS.size()])
	_actualiser_statut()


func _actualiser_statut() -> void:
	if is_instance_valid(_valeur_statut):
		_valeur_statut.text = Affichage.statut(_fiche["statut"])


func _actualiser_technique() -> void:
	if is_instance_valid(_valeur_emulateur):
		_valeur_emulateur.text = _nom_emulateur_case()


## Nom seul, pour la ligne Émulateur (« par défaut » ne tiendrait pas).
func _nom_emulateur_case() -> String:
	if Lanceur.profils(_console).is_empty():
		return tr("Aucun")
	return Lanceur.nom_profil(_console, Lanceur.profil_du_jeu(_fiche))


func _nom_emulateur() -> String:
	if Lanceur.profils(_console).is_empty():
		return tr("Aucun émulateur prévu")
	var nom: String = Lanceur.nom_profil(_console, Lanceur.profil_du_jeu(_fiche))
	return tr("Émulateur : %s (par défaut)") % nom if _fiche["coeur"] == null else tr("Émulateur : %s") % nom


# Prévient dès l'ouverture de la fiche si le jeu ne pourra pas se lancer.
func _verifier_emulateur() -> void:
	var profil: String = Lanceur.profil_du_jeu(_fiche)
	if profil.is_empty():
		_message.text = tr("Aucun émulateur n'est prévu pour cette console.")
	elif Config.mode_demo:
		_message.text = ""
	elif Lanceur.par_intent(_console, profil):
		_message.text = "" if not Lanceur.paquet_installe(_console, profil).is_empty() \
			else tr("%s n'est pas installé sur cet appareil.") % Lanceur.nom_profil(_console, profil)
	elif Lanceur.trouver_executable(_console, profil).is_empty():
		_message.text = tr("%s est introuvable : indiquez son exécutable dans Options.") % Lanceur.nom_profil(_console, profil)
	else:
		_message.text = ""


# --- Encart de messages (bas droite) ---

func _creer_notice() -> void:
	var e: float = echelle()
	var p: Palette = Config.palette()
	_notice = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = p.surface
	style.set_border_width_all(1)
	style.border_color = Color(p.accent, 0.33)
	style.set_corner_radius_all(roundi(8 * e))
	style.content_margin_left = 14 * e
	style.content_margin_right = 14 * e
	style.content_margin_top = 9 * e
	style.content_margin_bottom = 9 * e
	style.shadow_color = Color(p.ombre, 0.4)
	style.shadow_size = roundi(12 * e)
	style.anti_aliasing = true
	_notice.add_theme_stylebox_override("panel", style)
	_notice.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_notice.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_notice.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_notice.offset_right = -(16 + FabriqueTheme.GOUTTIERE) * e
	_notice.offset_bottom = -16 * e
	_notice.hide()
	add_child(_notice)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", roundi(10 * e))
	_notice.add_child(colonne)
	_message = _texte("", "Texte13")
	_message.autowrap_mode = TextServer.AUTOWRAP_OFF
	colonne.add_child(_message)
	_zone_choix = _rangee(e)
	_zone_choix.custom_minimum_size.x = 0
	colonne.add_child(_zone_choix)


# --- Informations : panneau compact de six lignes ---

func _informations(parent: BoxContainer, e: float, large: bool) -> void:
	var p: Palette = Config.palette()
	var cadre: PanelContainer = Affichage.cadre_arrondi(12 * e, Color(p.texte_secondaire.lightened(0.1), 0.29),
		Color(p.ombre_teintee, 0.38), 17 * e, Vector2(0, 10) * e)
	cadre.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	cadre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cadre.size_flags_stretch_ratio = 1.0
	if large:
		cadre.custom_minimum_size.x = LARGEUR_MIN_INFOS * e
	parent.add_child(cadre)
	var interieur: Control = cadre.get_meta("interieur")
	interieur.add_child(Affichage.rect_degrade(PackedColorArray([p.surface_2.lightened(0.03), p.surface.darkened(0.15)]),
		PackedFloat32Array([0.0, 0.87]), 151.0))
	var marge := MarginContainer.new()
	marge.add_theme_constant_override("margin_left", roundi(16 * e) + 1)
	marge.add_theme_constant_override("margin_right", roundi(16 * e) + 1)
	marge.add_theme_constant_override("margin_top", roundi(15 * e) + 1)
	marge.add_theme_constant_override("margin_bottom", roundi(15 * e) + 1)
	interieur.add_child(marge)
	var liste := VBoxContainer.new()
	liste.add_theme_constant_override("separation", 0)
	marge.add_child(liste)
	liste.add_child(_titre_section(tr("Informations"), e, 21.0, false))
	liste.add_child(_espace(12 * e))

	var lignes: Array = [
		["statut", tr("Statut"), Affichage.statut(_fiche["statut"])],
		["", tr("Temps de jeu"), Affichage.duree(_fiche["temps_jeu_s"])],
	]
	if _fiche["derniere_session"] != null:
		lignes.append(["", tr("Dernière session"), Affichage.date(_fiche["derniere_session"])])
	lignes.append_array([
		["", tr("Console"), Plateformes.nom(_console)],
		["", tr("Sortie"), Affichage.annee(_fiche["annee"])],
		["", tr("Développeur"), String(_fiche["studio"])],
		["coop", tr("Coop à 2"), _texte_coop()],
		["emulateur", tr("Émulateur"), _nom_emulateur_case()],
	])
	for i: int in lignes.size():
		var derniere: bool = i == lignes.size() - 1
		var cle: String = lignes[i][0]
		var ligne: HBoxContainer = _ligne_info(lignes[i][1], lignes[i][2], e)
		var valeur: Label = ligne.get_child(1)
		var marge_ligne := MarginContainer.new()
		marge_ligne.add_theme_constant_override("margin_top", roundi(7 * e))
		marge_ligne.add_theme_constant_override("margin_bottom", roundi((0 if derniere else 7) * e))
		marge_ligne.add_child(ligne)
		if cle == "statut":
			# Le statut se change ici, d'un appui : Jamais lancé -> En cours -> Terminé.
			_bouton_statut = Button.new()
			_bouton_statut.theme_type_variation = "LigneBouton"
			_bouton_statut.focus_mode = Control.FOCUS_ALL
			_bouton_statut.tooltip_text = tr("Changer le statut")
			_bouton_statut.set_meta("cle", "statut")
			_bouton_statut.pressed.connect(_statut_suivant)
			Affichage.focus_au_survol(_bouton_statut)
			marge_ligne.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			_bouton_statut.add_child(marge_ligne)
			_bouton_statut.custom_minimum_size.y = marge_ligne.get_combined_minimum_size().y
			marge_ligne.minimum_size_changed.connect(func() -> void:
				_bouton_statut.custom_minimum_size.y = marge_ligne.get_combined_minimum_size().y)
			Affichage.ignorer_souris(marge_ligne)
			valeur.add_theme_color_override("font_color", p.accent_doux().lightened(0.15))
			_valeur_statut = valeur
			liste.add_child(_bouton_statut)
		elif cle == "coop":
			# Coop à deux : deviné (genre, joueurs) ou choisi ici d'un appui.
			var b := Button.new()
			b.theme_type_variation = "LigneBouton"
			b.focus_mode = Control.FOCUS_ALL
			b.tooltip_text = tr("Automatique, Oui ou Non")
			b.set_meta("cle", "coop")
			b.pressed.connect(_coop_suivant)
			Affichage.focus_au_survol(b)
			marge_ligne.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			b.add_child(marge_ligne)
			b.custom_minimum_size.y = marge_ligne.get_combined_minimum_size().y
			marge_ligne.minimum_size_changed.connect(func() -> void:
				b.custom_minimum_size.y = marge_ligne.get_combined_minimum_size().y)
			Affichage.ignorer_souris(marge_ligne)
			liste.add_child(b)
		else:
			liste.add_child(marge_ligne)
			if cle == "emulateur":
				_valeur_emulateur = valeur
		if not derniere:
			liste.add_child(_separateur(p))


## « libellé ........ valeur » en 13 px ; une valeur vide s'affiche « — ».
func _ligne_info(libelle: String, valeur: String, e: float) -> HBoxContainer:
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(10 * e))
	var gauche: Label = _texte(libelle, "Discret13")
	gauche.autowrap_mode = TextServer.AUTOWRAP_OFF
	ligne.add_child(gauche)
	var droite: Label = _texte(valeur if not valeur.strip_edges().is_empty() else "—", "Texte13")
	droite.autowrap_mode = TextServer.AUTOWRAP_OFF
	droite.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	droite.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	droite.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	droite.add_theme_font_override("font", FabriqueTheme.police(600))
	ligne.add_child(droite)
	return ligne


func _separateur(p: Palette) -> ColorRect:
	var filet := ColorRect.new()
	filet.color = Color(p.texte_secondaire.lightened(0.15), 0.16)
	filet.custom_minimum_size.y = 1
	filet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return filet


# --- À propos (description), encadré sous les médias ---

func _a_propos(parent: VBoxContainer, e: float) -> void:
	var p: Palette = Config.palette()
	var cadre := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(p.surface.lerp(p.surface_2, 0.25), 0.6)
	style.set_border_width_all(1)
	style.border_color = Color(p.texte_secondaire.lightened(0.1), 0.17)
	style.set_corner_radius_all(roundi(9 * e))
	style.content_margin_left = 15 * e + 1
	style.content_margin_right = 15 * e + 1
	style.content_margin_top = 13 * e + 1
	style.content_margin_bottom = 13 * e + 1
	style.anti_aliasing = true
	cadre.add_theme_stylebox_override("panel", style)
	parent.add_child(cadre)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", roundi(4 * e))
	cadre.add_child(colonne)
	colonne.add_child(_titre_section(tr("À propos"), e, 16.0, false))
	# xml_unescape : les fiches récupérées avant la correction gardent des &quot;.
	var resume: String = String(_fiche["resume"]).xml_unescape()
	var texte: Label = _texte(resume if not resume.is_empty() else tr("Aucune description pour l'instant. Options › Modifier la description pour en écrire une."), "Texte13")
	texte.add_theme_color_override("font_color", p.texte_secondaire.lightened(0.3) if not resume.is_empty() else p.texte_secondaire)
	texte.set_meta("cle", "description_texte_lu")
	# Lignes de 84 caractères au plus, comme la maquette (le chiffre 0 de
	# Segoe UI fait 0,54 em) : un vide à droite prend le reste, au prorata.
	var max_largeur: float = 84.0 * 0.54 * 13.0 * e
	var limite := HBoxContainer.new()
	limite.add_theme_constant_override("separation", 0)
	texte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	limite.add_child(texte)
	var reste := Control.new()
	reste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reste.mouse_filter = Control.MOUSE_FILTER_IGNORE
	limite.add_child(reste)
	colonne.add_child(limite)
	limite.resized.connect(func() -> void:
		texte.size_flags_stretch_ratio = maxf(minf(max_largeur, limite.size.x), 1.0)
		reste.size_flags_stretch_ratio = maxf(limite.size.x - max_largeur, 0.0))


func _modifier_description() -> void:
	var e: float = echelle()
	var texte: Control = _chercher_cle(_colonne, "description_texte_lu")
	if texte == null:
		return
	# Le texte est dans une marge qui limite sa largeur : l'éditeur se place à côté.
	var ancre: Node = texte.get_parent()
	var parent: Node = ancre.get_parent()
	var rang: int = ancre.get_index()
	texte.hide()
	_edition = TextEdit.new()
	_edition.text = String(_fiche["resume"]).xml_unescape()
	_edition.placeholder_text = tr("Écrivez ici la description du jeu…")
	_edition.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_edition.custom_minimum_size = Vector2(0, 220) * e
	_edition.set_meta("cle", "description_texte")
	parent.add_child(_edition)
	parent.move_child(_edition, rang + 1)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(12 * e))
	ligne.add_child(bouton(tr("Enregistrer"), "description_enregistrer", "termine", _enregistrer_description))
	ligne.add_child(bouton(tr("Annuler"), "description_annuler", "fermer", _annuler_description))
	parent.add_child(ligne)
	parent.move_child(ligne, rang + 2)
	_edition.grab_focus()


func _enregistrer_description() -> void:
	Bibliotheque.definir_resume(_fiche["id"], _edition.text)
	_reconstruire("options")
	_message.text = tr("Description enregistrée.")


func _annuler_description() -> void:
	_reconstruire("options")


# --- Menu Options ---
# Par-dessus la page, qui est masquée le temps du menu : la manette reste dans le menu.

func _creer_options() -> void:
	var e: float = echelle()
	_options = Control.new()
	_options.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_options.hide()
	add_child(_options)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_options.add_child(centre)
	var cadre := PanelContainer.new()
	cadre.theme_type_variation = "Encadre"
	cadre.custom_minimum_size = Vector2(980, 0) * e
	centre.add_child(cadre)
	_contenu_options = VBoxContainer.new()
	_contenu_options.add_theme_constant_override("separation", roundi(14 * e))
	cadre.add_child(_contenu_options)
	get_viewport().gui_focus_changed.connect(_retenir_focus_options)


var _dernier_focus_options: Control


# Tant que le menu est ouvert, le focus n'en sort pas (barre latérale, barre haute…).
func _retenir_focus_options(focus: Control) -> void:
	if not _options.visible:
		return
	if _options.is_ancestor_of(focus):
		_dernier_focus_options = focus
	elif is_instance_valid(_dernier_focus_options):
		_dernier_focus_options.grab_focus.call_deferred()


func _ouvrir_options() -> void:
	_mode_options = "options"
	_remplir_options()
	_pauser_video(true)
	_defilement.hide()
	_options.show()
	focaliser.call_deferred("opt_coeur" if _bouton_coeur != null else "opt_jaquette")


func _fermer_options(cle_focus: String) -> void:
	Scraper.annuler_apercus()
	_options.hide()
	_defilement.show()
	_pauser_video(false)
	focaliser.call_deferred(cle_focus)


func _remplir_options() -> void:
	vider(_contenu_options)
	var e: float = echelle()
	var titre: Label = _texte(tr("Options · %s") % _fiche["titre"], "SousTitre")
	titre.add_theme_font_size_override("font_size", roundi(28 * e))
	_contenu_options.add_child(titre)
	# Détails absents du panneau Informations de la fiche.
	var details: PackedStringArray = [tr("Fichier : %s") % _fiche["fichier"]]
	if not String(_fiche["genre"]).strip_edges().is_empty():
		details.append(tr("Genre : %s") % _fiche["genre"])
	if not Affichage.joueurs(_fiche["joueurs"]).is_empty():
		details.append(Affichage.joueurs(_fiche["joueurs"]))
	var fichier: Label = _texte("  ·  ".join(details), "TexteSecondaire")
	fichier.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_contenu_options.add_child(fichier)

	_bouton_coeur = null
	if not Lanceur.profils(_console).is_empty():
		var lancement: HFlowContainer = _groupe_options(tr("Lancement"), e)
		_bouton_coeur = bouton(_nom_emulateur(), "opt_coeur", "consoles", _coeur_suivant)
		_bouton_coeur.disabled = Lanceur.profils(_console).size() <= 1
		lancement.add_child(_bouton_coeur)
		lancement.add_child(bouton(tr("Choisir l'exécutable…"), "opt_executable", "dossier", _apres_options.bind(_choisir_executable)))
	# Android : épingler le jeu sur l'écran d'accueil.
	if RaccourcisAndroid.disponible():
		var raccourci: HFlowContainer = _groupe_options(tr("Écran d'accueil"), e)
		raccourci.add_child(bouton(tr("Ajouter à l'écran d'accueil"), "opt_raccourci", "ajouter", func() -> void:
			_fermer_options("options")
			_message.text = RaccourcisAndroid.epingler(_fiche)))

	var medias: HFlowContainer = _groupe_options(tr("Jaquette et médias"), e)
	var a_jaquette: bool = not String(_fiche["medias"].get("jaquette", "")).is_empty()
	medias.add_child(bouton(tr("Changer la jaquette…") if a_jaquette else tr("Ajouter une jaquette…"), "opt_jaquette", "dossier", _apres_options.bind(_choisir_jaquette)))
	# Les autres boîtes connues de ScreenScraper (autres régions, boîte 3D), sans rien télécharger soi-même.
	if _fiche.get("screenscraper_id") != null and int(_fiche["screenscraper_id"]) > 0:
		medias.add_child(bouton(tr("Jaquettes ScreenScraper…"), "opt_jaquettes_ss", "liste", func() -> void: _lister_jaquettes_ss()))
	medias.add_child(bouton(tr("Ajouter des images…"), "opt_images", "dossier", _apres_options.bind(_choisir_images)))
	if String(_fiche["medias"].get("video", "")).is_empty():
		medias.add_child(bouton(tr("Ajouter une vidéo…"), "opt_video", "dossier", _apres_options.bind(_choisir_video)))
	else:
		medias.add_child(bouton(tr("Remplacer la vidéo…"), "opt_video", "dossier", _apres_options.bind(_choisir_video)))
		medias.add_child(bouton(tr("Retirer la vidéo"), "opt_retirer_video", "fermer", _apres_options.bind(Scraper.retirer_video.bind(_fiche["id"]))))

	# Collections personnelles : une puce par liste, et de quoi en créer une.
	var collections: HFlowContainer = _groupe_options(tr("Collections"), e)
	for c: Dictionary in Bibliotheque.collections():
		# Les collections intelligentes se remplissent seules.
		if c.get("regles") is Dictionary:
			continue
		var id_c: String = c["id"]
		var puce := Button.new()
		puce.theme_type_variation = "Puce"
		puce.text = String(c["nom"])
		puce.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		puce.toggle_mode = true
		puce.button_pressed = Bibliotheque.dans_collection(id_c, _fiche["id"])
		puce.focus_mode = Control.FOCUS_ALL
		puce.set_meta("cle", "opt_collection_" + id_c)
		puce.pressed.connect(func() -> void: Bibliotheque.basculer_collection(id_c, _fiche["id"]))
		Affichage.focus_au_survol(puce)
		collections.add_child(puce)
	var nouvelle := LineEdit.new()
	nouvelle.placeholder_text = tr("Nouvelle collection")
	nouvelle.max_length = Bibliotheque.NOM_MAX
	nouvelle.custom_minimum_size = Vector2(260, 0) * e
	nouvelle.focus_mode = Control.FOCUS_ALL
	nouvelle.set_meta("cle", "opt_collection_nom")
	collections.add_child(nouvelle)
	var creer: Button = bouton(tr("Créer et ajouter"), "opt_collection_creer", "ajouter", _creer_collection.bind(nouvelle))
	nouvelle.text_submitted.connect(func(_t: String) -> void: _creer_collection(nouvelle))
	collections.add_child(creer)

	var infos: HFlowContainer = _groupe_options(tr("Informations"), e)
	infos.add_child(bouton(tr("Modifier la description"), "opt_description", "", _apres_options.bind(_modifier_description, "description_texte")))
	infos.add_child(bouton(tr("Chercher sur ScreenScraper"), "opt_ss", "rechercher", _apres_options.bind(_identifier_ss)))
	infos.add_child(bouton(tr("Choisir dans une liste…"), "opt_ss_liste", "liste", func() -> void: _rechercher_ss()))
	var exclu: bool = bool(_fiche.get("ss_exclu", false))
	infos.add_child(bouton(tr("Réintégrer au scraping") if exclu else tr("Exclure du scraping"), "opt_ss_exclu", "", _apres_options.bind(_basculer_exclu_ss)))

	var fin := HBoxContainer.new()
	fin.add_child(bouton(tr("Fermer"), "opt_fermer", "fermer", _fermer_options.bind("options")))
	_contenu_options.add_child(fin)


func _creer_collection(champ: LineEdit) -> void:
	var id_c: String = Bibliotheque.creer_collection(champ.text)
	if id_c.is_empty():
		champ.grab_focus()
		return
	Bibliotheque.basculer_collection(id_c, _fiche["id"])
	_remplir_options()
	focaliser.call_deferred("opt_collection_" + id_c)


func _groupe_options(titre: String, e: float) -> HFlowContainer:
	var libelle: Label = _texte(titre, "Gras")
	_contenu_options.add_child(libelle)
	var rangee: HFlowContainer = _rangee(e)
	_contenu_options.add_child(rangee)
	return rangee


# Ferme le menu puis lance l'action (sélecteur de fichiers, recherche…) ;
# le focus va ensuite à « cle_focus ».
func _apres_options(action: Callable, cle_focus: String = "options") -> void:
	_fermer_options(cle_focus)
	action.call()


# Le choix tourne entre « par défaut » puis chaque profil de la console ; le menu reste ouvert.
func _coeur_suivant() -> void:
	var choix: Array[String] = [""]
	choix.append_array(Array(Lanceur.profils(_console)))
	var actuel: String = "" if _fiche["coeur"] == null else String(_fiche["coeur"])
	var i: int = maxi(choix.find(actuel), 0)
	Bibliotheque.definir_coeur(_fiche["id"], choix[(i + 1) % choix.size()])
	_bouton_coeur.text = _nom_emulateur()
	_actualiser_technique()
	_verifier_emulateur()


func _choisir_executable() -> void:
	var profil: String = Lanceur.profil_du_jeu(_fiche)
	var actuel: String = Lanceur.trouver_executable(_console, profil)
	var depart: String = actuel.get_base_dir() if not actuel.is_empty() else (Config.dossiers_emulateurs[0] if not Config.dossiers_emulateurs.is_empty() else "")
	var filtres: PackedStringArray = ["*.exe ; " + tr("Programmes")] if Lanceur.systeme() == "windows" else []
	choisir_fichier(tr("Exécutable de %s") % Lanceur.nom_profil(_console, profil), depart, filtres, _definir_executable.bind(profil))


func _definir_executable(chemin: String, profil: String) -> void:
	Config.definir_executable(_console, profil, chemin)
	_verifier_emulateur()
	if _message.text.is_empty():
		_message.text = tr("Exécutable enregistré pour %s.") % Lanceur.nom_profil(_console, profil)


func _choisir_jaquette() -> void:
	choisir_fichier(tr("Jaquette de %s") % _fiche["titre"], Config.dossier_artbox, FILTRES_IMAGES, func(chemin: String) -> void:
		_message.text = tr("Préparation de la jaquette…")
		Scraper.definir_jaquette(_fiche["id"], chemin))


func _choisir_images() -> void:
	choisir_fichiers(tr("Images de %s") % _fiche["titre"], Config.dossier_artbox, FILTRES_IMAGES, func(chemins: PackedStringArray) -> void:
		_message.text = tr("Ajout des images…")
		Scraper.ajouter_images(_fiche["id"], chemins))


func _choisir_video() -> void:
	choisir_fichier(tr("Vidéo de %s") % _fiche["titre"], "", FILTRES_VIDEOS, func(chemin: String) -> void:
		_message.text = tr("Préparation de la vidéo…")
		Scraper.definir_video(_fiche["id"], chemin))


func _sur_medias(id: String, erreur: String) -> void:
	if id != _fiche.get("id", ""):
		return
	_reconstruire(_cle_focus_actuelle())
	_message.text = erreur


# --- ScreenScraper : identification et choix manuel ---

# Un jeu exclu n'est plus repris par les séries ScreenScraper (le choix est
# gardé dans sa fiche), mais « Chercher sur ScreenScraper » reste possible.
func _basculer_exclu_ss() -> void:
	var exclu: bool = not bool(_fiche.get("ss_exclu", false))
	Bibliotheque.definir_exclu_ss(_fiche["id"], exclu)
	_message.text = tr("Ce jeu ne sera plus cherché sur ScreenScraper lors des séries.") if exclu else tr("Ce jeu sera de nouveau cherché sur ScreenScraper.")


func _identifier_ss() -> void:
	_choix_ss.clear()
	var erreur: String = Scraper.ss_identifier(_fiche["id"])
	_message.text = erreur if not erreur.is_empty() else tr("Recherche sur ScreenScraper…")


## Ouvre le panneau de choix, champ prérempli du titre, et lance la recherche.
func _rechercher_ss(texte: String = "") -> void:
	if texte.strip_edges().is_empty():
		texte = _fiche["titre"]
	_texte_choix = texte
	_choix_ss.clear()
	_choix_attente = true
	var erreur: String = Scraper.ss_rechercher(_fiche["id"], texte)
	_choix_erreur = erreur
	_choix_attente = erreur.is_empty()
	_ouvrir_choix("choix_champ")


func _sur_ss_traite(id: String, erreur: String) -> void:
	if id != _fiche.get("id", ""):
		return
	_reconstruire(_cle_focus_actuelle())
	if erreur.is_empty():
		_message.text = tr("Infos et médias récupérés sur ScreenScraper.")
	elif bool(_fiche.get("ss_introuvable", false)):
		# Pas reconnu par son fichier : on propose les jeux au titre proche.
		_message.text = erreur
		_rechercher_ss(_fiche["titre"])
	else:
		_message.text = erreur


func _sur_ss_recherche(id: String, resultats: Array, erreur: String) -> void:
	if id != _fiche.get("id", ""):
		return
	_choix_ss = resultats
	_choix_erreur = erreur
	_choix_attente = false
	# Seul le panneau de choix change : la fiche reste telle quelle.
	if _options.visible and _mode_options == "choix":
		_remplir_choix()
		focaliser.call_deferred("ss_choix_0" if not resultats.is_empty() else "choix_champ")
	else:
		_ouvrir_choix("ss_choix_0" if not resultats.is_empty() else "choix_champ")


# --- Panneau de choix manuel ---
# Dans le même cadre que les Options : champ de recherche libre, puis les
# propositions avec l'aperçu de leur boîte, l'année, la région et le studio.
# Le jeu choisi est mémorisé (identifiant ScreenScraper) : plus de question ensuite.

var _mode_options: String = "options"
var _texte_choix: String = ""
var _choix_erreur: String = ""
var _choix_attente: bool = false
var _champ_choix: LineEdit


func _ouvrir_choix(cle_focus: String) -> void:
	_mode_options = "choix"
	_remplir_choix()
	_pauser_video(true)
	_defilement.hide()
	_options.show()
	focaliser.call_deferred(cle_focus)


func _remplir_choix() -> void:
	vider(_contenu_options)
	var e: float = echelle()
	var titre: Label = _texte(tr("Quel est ce jeu ?"), "SousTitre")
	titre.add_theme_font_size_override("font_size", roundi(28 * e))
	_contenu_options.add_child(titre)
	_contenu_options.add_child(_texte(tr("Fichier : %s") % _fiche["fichier"], "TexteSecondaire"))

	var recherche: HFlowContainer = _rangee(e)
	_contenu_options.add_child(recherche)
	_champ_choix = LineEdit.new()
	_champ_choix.text = _texte_choix
	_champ_choix.placeholder_text = tr("Titre à chercher")
	_champ_choix.custom_minimum_size = Vector2(420, 0) * e
	_champ_choix.focus_mode = Control.FOCUS_ALL
	_champ_choix.set_meta("cle", "choix_champ")
	_champ_choix.text_submitted.connect(func(t: String) -> void: _rechercher_ss(t))
	recherche.add_child(_champ_choix)
	recherche.add_child(bouton(tr("Chercher"), "choix_chercher", "rechercher", func() -> void: _rechercher_ss(_champ_choix.text)))

	var etat: String = ""
	if _choix_attente:
		etat = tr("Recherche de « %s »…") % _texte_choix
	elif not _choix_erreur.is_empty():
		etat = _choix_erreur
	elif _choix_ss.is_empty():
		etat = tr("Aucun jeu trouvé pour « %s ». Essayez un titre plus court ou en anglais.") % _texte_choix
	else:
		etat = Affichage.nombre(_choix_ss.size(), "%d proposition : choisissez le bon jeu.", "%d propositions : choisissez le bon jeu.")
	_contenu_options.add_child(_texte(etat, "TexteSecondaire"))

	if not _choix_ss.is_empty():
		var grille := GridContainer.new()
		grille.columns = 3 if Config.format_effectif() == "bureau" else 2
		grille.add_theme_constant_override("h_separation", roundi(10 * e))
		grille.add_theme_constant_override("v_separation", roundi(10 * e))
		_contenu_options.add_child(grille)
		for i: int in mini(_choix_ss.size(), 9):
			grille.add_child(_carte_choix(i, _choix_ss[i], e))

	var fin := HBoxContainer.new()
	fin.add_child(bouton(tr("Annuler"), "choix_annuler", "fermer", _fermer_options.bind("options")))
	_contenu_options.add_child(fin)


func _carte_choix(i: int, choix: Dictionary, e: float) -> Button:
	var p: Palette = Config.palette()
	var carte := Button.new()
	carte.theme_type_variation = "Carte"
	carte.focus_mode = Control.FOCUS_ALL
	carte.custom_minimum_size = Vector2(300, 124) * e
	carte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	carte.set_meta("cle", "ss_choix_%d" % i)
	carte.pressed.connect(_choisir_ss.bind(int(choix["gameid"])))
	Affichage.focus_au_survol(carte)

	var marge := MarginContainer.new()
	marge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for cote: String in ["left", "top", "right", "bottom"]:
		marge.add_theme_constant_override("margin_" + cote, roundi(10 * e))
	carte.add_child(marge)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(12 * e))
	marge.add_child(ligne)

	# Aperçu de la boîte : un aplat tant qu'il n'est pas arrivé.
	var fond := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = p.surface_2
	style.set_corner_radius_all(roundi(6 * e))
	fond.add_theme_stylebox_override("panel", style)
	fond.custom_minimum_size = Vector2(74, 104) * e
	ligne.add_child(fond)
	var image := TextureRect.new()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fond.add_child(image)
	var ref: WeakRef = weakref(image)
	Scraper.apercu_ss(str(int(choix["gameid"])), String(choix.get("jaquette", "")), func(tex: Texture2D) -> void:
		var vivante: TextureRect = ref.get_ref() as TextureRect
		if tex != null and vivante != null:
			vivante.texture = tex
			vivante.modulate.a = 0.0
			vivante.create_tween().tween_property(vivante, "modulate:a", 1.0, 0.2))

	var textes := VBoxContainer.new()
	textes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	textes.alignment = BoxContainer.ALIGNMENT_CENTER
	ligne.add_child(textes)
	var nom: Label = _texte(String(choix["titre"]), "Gras")
	nom.max_lines_visible = 2
	nom.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	textes.add_child(nom)
	var details: PackedStringArray = []
	if choix["annee"] != null:
		details.append(str(int(choix["annee"])))
	if not String(choix.get("region", "")).is_empty():
		details.append(String(choix["region"]))
	if not String(choix.get("studio", "")).is_empty():
		details.append(String(choix["studio"]))
	var detail: Label = _texte("  ·  ".join(details), "TexteSecondaire")
	detail.max_lines_visible = 2
	detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	textes.add_child(detail)
	Affichage.ignorer_souris(marge)
	return carte


# Propositions de ScreenScraper : désormais dans leur propre panneau.
func _afficher_choix_ss(_e: float) -> void:
	vider(_zone_choix)


func _choisir_ss(gameid: int) -> void:
	_choix_ss.clear()
	Scraper.annuler_apercus()
	var erreur: String = Scraper.ss_identifier(_fiche["id"], gameid)
	_fermer_options("options")
	_message.text = erreur if not erreur.is_empty() else tr("Récupération des infos…")


# --- Choix de la jaquette parmi celles de ScreenScraper ---
# Toutes les boîtes connues du jeu (régions, 2D ou 3D), avec leur aperçu :
# un appui télécharge celle choisie et elle remplace la jaquette actuelle.

const LARGEUR_CARTE_JAQUETTE: float = 156.0
const HAUTEUR_APERCU_JAQUETTE: float = 196.0
## Au-delà, la liste défile dans le panneau.
const JAQUETTES_SANS_DEFILEMENT: int = 6

var _jaquettes_ss: Array = []
var _jaquettes_attente: bool = false
var _jaquettes_erreur: String = ""


func _lister_jaquettes_ss() -> void:
	_jaquettes_ss.clear()
	_jaquettes_erreur = Scraper.ss_lister_jaquettes(_fiche["id"])
	_jaquettes_attente = _jaquettes_erreur.is_empty()
	_mode_options = "jaquettes"
	_remplir_jaquettes()
	focaliser.call_deferred("jaq_annuler")


func _sur_ss_jaquettes(id: String, jaquettes: Array, erreur: String) -> void:
	if id != _fiche.get("id", "") or _mode_options != "jaquettes" or not _options.visible:
		return
	_jaquettes_ss = jaquettes
	_jaquettes_erreur = erreur
	_jaquettes_attente = false
	_remplir_jaquettes()
	focaliser.call_deferred("jaq_0" if not jaquettes.is_empty() else "jaq_annuler")


func _remplir_jaquettes() -> void:
	vider(_contenu_options)
	var e: float = echelle()
	var titre: Label = _texte(tr("Choisir la jaquette"), "SousTitre")
	titre.add_theme_font_size_override("font_size", roundi(28 * e))
	_contenu_options.add_child(titre)
	var etat: String = ""
	if _jaquettes_attente:
		etat = tr("Recherche des jaquettes sur ScreenScraper…")
	elif not _jaquettes_erreur.is_empty():
		etat = _jaquettes_erreur
	else:
		etat = Affichage.nombre(_jaquettes_ss.size(), "%d jaquette proposée : elle remplacera l'actuelle.", "%d jaquettes proposées : celle choisie remplacera l'actuelle.")
	_contenu_options.add_child(_texte(etat, "TexteSecondaire"))

	if not _jaquettes_ss.is_empty():
		var flux := HFlowContainer.new()
		flux.add_theme_constant_override("h_separation", roundi(12 * e))
		flux.add_theme_constant_override("v_separation", roundi(12 * e))
		var marge := MarginContainer.new()
		marge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# Place pour l'anneau de focus et l'agrandissement des cartes.
		for cote: String in ["left", "top", "right", "bottom"]:
			marge.add_theme_constant_override("margin_" + cote, roundi(10 * e))
		marge.add_child(flux)
		if _jaquettes_ss.size() > JAQUETTES_SANS_DEFILEMENT:
			var defilement := ScrollContainer.new()
			defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			defilement.follow_focus = true
			defilement.custom_minimum_size = Vector2(0, (HAUTEUR_APERCU_JAQUETTE + 90.0) * 2.0 * e)
			defilement.add_child(marge)
			_contenu_options.add_child(defilement)
		else:
			_contenu_options.add_child(marge)
		for i: int in _jaquettes_ss.size():
			flux.add_child(_carte_jaquette(i, _jaquettes_ss[i], e))

	var fin := HBoxContainer.new()
	fin.add_child(bouton(tr("Annuler"), "jaq_annuler", "fermer", _fermer_options.bind("options")))
	_contenu_options.add_child(fin)


func _carte_jaquette(i: int, jaquette: Dictionary, e: float) -> Button:
	var p: Palette = Config.palette()
	var carte := Button.new()
	carte.theme_type_variation = "Carte"
	carte.focus_mode = Control.FOCUS_ALL
	carte.custom_minimum_size = Vector2(LARGEUR_CARTE_JAQUETTE, HAUTEUR_APERCU_JAQUETTE + 76.0) * e
	carte.tooltip_text = ScreenScraper.libelle_jaquette(jaquette)
	carte.set_meta("cle", "jaq_%d" % i)
	carte.pressed.connect(_choisir_jaquette_ss.bind(i))
	Affichage.focus_au_survol(carte)
	Affichage.animer_focus(carte)

	var marge := MarginContainer.new()
	marge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for cote: String in ["left", "top", "right", "bottom"]:
		marge.add_theme_constant_override("margin_" + cote, roundi(8 * e))
	carte.add_child(marge)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", roundi(6 * e))
	marge.add_child(colonne)

	# Aperçu entier (jamais rogné), sur un aplat tant qu'il n'est pas arrivé.
	var fond := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = p.surface_2
	style.set_corner_radius_all(roundi(6 * e))
	fond.add_theme_stylebox_override("panel", style)
	fond.custom_minimum_size = Vector2(0, HAUTEUR_APERCU_JAQUETTE) * e
	colonne.add_child(fond)
	var image := TextureRect.new()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fond.add_child(image)
	var ref: WeakRef = weakref(image)
	Scraper.apercu_ss(String(jaquette["cle"]), String(jaquette["url"]), func(tex: Texture2D) -> void:
		var vivante: TextureRect = ref.get_ref() as TextureRect
		if tex != null and vivante != null:
			vivante.texture = tex
			vivante.modulate.a = 0.0
			vivante.create_tween().tween_property(vivante, "modulate:a", 1.0, 0.2))

	var libelle: Label = _texte(ScreenScraper.libelle_jaquette(jaquette), "TexteSecondaire")
	libelle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	libelle.max_lines_visible = 2
	libelle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	libelle.add_theme_font_size_override("font_size", roundi(15 * e))
	colonne.add_child(libelle)
	Affichage.ignorer_souris(marge)
	return carte


func _choisir_jaquette_ss(i: int) -> void:
	if i < 0 or i >= _jaquettes_ss.size():
		return
	var jaquette: Dictionary = _jaquettes_ss[i]
	_jaquettes_ss.clear()
	var erreur: String = Scraper.ss_choisir_jaquette(_fiche["id"], jaquette)
	_fermer_options("options")
	_message.text = erreur if not erreur.is_empty() else tr("Téléchargement de la jaquette…")


# --- En images : onglets « Captures & vidéo » et « Boîte & disque » ---

func _construire_galerie() -> void:
	_galerie.clear()
	_en_jeu.clear()
	_boite.clear()
	var medias: Dictionary = _fiche["medias"]
	if not String(medias.get("video", "")).is_empty():
		_en_jeu.append(-1)
	# Captures ajoutées à la main d'abord, puis celles de ScreenScraper ;
	# l'illustration (déjà en fond du bandeau) ferme la marche.
	var numero: int = 0
	for relatif: Variant in medias.get("images", []):
		numero += 1
		_en_jeu.append(_galerie.size())
		_galerie.append({"chemin": Config.chemin_donnees(String(relatif)), "legende": tr("Image %d") % numero, "relatif": String(relatif)})
	for paire: Array in [["capture", tr("Capture de gameplay")], ["titre_ecran", tr("Écran titre")], ["fanart", tr("Illustration")]]:
		var i: int = _ajouter_media(paire[0], paire[1])
		if i >= 0:
			_en_jeu.append(i)
	# Boîte : faces de l'Artbox (jaquette, dos, tranche, disque, manuel), logo.
	var a_face: bool = false
	for annexe: Dictionary in Scraper.annexes_artbox(_fiche):
		a_face = a_face or annexe["legende"] == tr("Jaquette")
		_boite.append(_galerie.size())
		_galerie.append({"chemin": annexe["chemin"], "legende": annexe["legende"], "relatif": ""})
	if not a_face:
		var i: int = _ajouter_media("jaquette", tr("Jaquette"))
		if i >= 0:
			_boite.insert(0, i)
	var logo: int = _ajouter_media("logo", tr("Logo"))
	if logo >= 0:
		_boite.append(logo)


## Ajoute un média du jeu à la galerie s'il existe ; renvoie son index, sinon -1.
func _ajouter_media(cle: String, legende: String) -> int:
	var relatif: String = String(_fiche["medias"].get(cle, ""))
	if relatif.is_empty() or not FileAccess.file_exists(Config.chemin_donnees(relatif)):
		return -1
	_galerie.append({"chemin": Config.chemin_donnees(relatif), "legende": legende, "relatif": ""})
	return _galerie.size() - 1


func _medias(parent: VBoxContainer, e: float) -> void:
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", roundi(12 * e))
	parent.add_child(section)
	var entete := HBoxContainer.new()
	entete.add_theme_constant_override("separation", roundi(9 * e))
	section.add_child(entete)
	var titre: HBoxContainer = _titre_section(tr("En images"), e)
	titre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entete.add_child(titre)
	if _en_jeu.is_empty() and _boite.is_empty():
		var vide: Label = _texte(tr("Aucune image pour l'instant : Options › Ajouter des images… ou Chercher sur ScreenScraper."), "Discret13")
		section.add_child(vide)
		return
	var onglet: String = _onglet_medias
	if onglet == "en_jeu" and _en_jeu.is_empty():
		onglet = "boite"
	elif onglet == "boite" and _boite.is_empty():
		onglet = "en_jeu"
	if not _en_jeu.is_empty() and not _boite.is_empty():
		var pilule := PanelContainer.new()
		pilule.theme_type_variation = "Onglets"
		pilule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		entete.add_child(pilule)
		var onglets := HBoxContainer.new()
		onglets.add_theme_constant_override("separation", roundi(3 * e))
		pilule.add_child(onglets)
		for choix: Array in [["en_jeu", tr("Captures & vidéo")], ["boite", tr("Boîte & disque")]]:
			var b := Button.new()
			b.theme_type_variation = "Onglet"
			b.text = choix[1]
			b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			b.toggle_mode = true
			b.button_pressed = choix[0] == onglet
			b.focus_mode = Control.FOCUS_ALL
			b.set_meta("cle", "medias_" + choix[0])
			b.pressed.connect(_choisir_onglet_medias.bind(choix[0]))
			Affichage.focus_au_survol(b)
			onglets.add_child(b)
	_zone_medias = VBoxContainer.new()
	_zone_medias.add_theme_constant_override("separation", roundi(10 * e))
	section.add_child(_zone_medias)
	if onglet == "en_jeu":
		_remplir_en_jeu(e)
	else:
		_remplir_boite(e)


# Seul le contenu de l'onglet change : le reste de la fiche (bandeau,
# Informations, À propos) n'est pas reconstruit, et le focus reste sur l'onglet.
func _choisir_onglet_medias(onglet: String) -> void:
	_onglet_medias = onglet
	if not is_instance_valid(_zone_medias):
		_reconstruire("medias_" + onglet)
		return
	var onglets: Node = _zone_medias.get_parent().get_child(0)
	for cle: String in ["en_jeu", "boite"]:
		var b: Button = controle_pour_cle("medias_" + cle) as Button
		if b != null and onglets.is_ancestor_of(b):
			b.set_pressed_no_signal(cle == onglet)
	vider(_zone_medias)
	_video = null
	var e: float = echelle()
	_zone_medias.add_theme_constant_override("separation", roundi(10 * e))
	if onglet == "en_jeu":
		_remplir_en_jeu(e)
	else:
		_remplir_boite(e)


# Carte vidéo (1,14 part, format 4 / 2,5) et vignettes 2 × 2 (1 part) à côté,
# écarts de 10 et 8 px. En format étroit, la carte puis les vignettes dessous.
func _remplir_en_jeu(e: float) -> void:
	var autres: Array[int] = _en_jeu.slice(1, 1 + VIGNETTES_MAX)
	# Selon la largeur seulement : sur un téléphone en paysage, la carte vidéo
	# pleine largeur remplissait tout l'écran.
	var etroit: bool = _largeur_fenetre() <= 650.0
	var grande: Button = _tuile(_en_jeu[0], true, e)
	if etroit:
		_zone_medias.add_theme_constant_override("separation", roundi(7 * e))
		_zone_medias.add_child(grande)
		_garder_format(grande, grande, 16.0 / 9.0)
		if not autres.is_empty():
			var petites := GridContainer.new()
			petites.columns = 2
			petites.add_theme_constant_override("h_separation", roundi(7 * e))
			petites.add_theme_constant_override("v_separation", roundi(7 * e))
			_zone_medias.add_child(petites)
			for index: int in autres:
				var tuile: Button = _tuile(index, false, e)
				tuile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				petites.add_child(tuile)
				_garder_format(tuile, tuile, 16.0 / 9.0)
		return
	var rangee := HBoxContainer.new()
	rangee.add_theme_constant_override("separation", roundi(10 * e))
	_zone_medias.add_child(rangee)
	grande.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grande.size_flags_stretch_ratio = PARTS_VIDEO
	rangee.add_child(grande)
	# La hauteur de la rangée suit la largeur de la carte vidéo (format 4 / 2,5).
	# Sans vignettes, la carte prend toute la largeur à la même hauteur.
	if autres.is_empty():
		_garder_format(rangee, rangee, FORMAT_VIDEO * (1.0 + PARTS_VIDEO) / PARTS_VIDEO)
		return
	_garder_format(grande, rangee, FORMAT_VIDEO)
	var pile := GridContainer.new()
	pile.columns = 1 if autres.size() <= 2 else 2
	pile.add_theme_constant_override("h_separation", roundi(8 * e))
	pile.add_theme_constant_override("v_separation", roundi(8 * e))
	pile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pile.size_flags_stretch_ratio = 1.0
	rangee.add_child(pile)
	for index: int in autres:
		var tuile: Button = _tuile(index, false, e)
		tuile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tuile.size_flags_vertical = Control.SIZE_EXPAND_FILL
		pile.add_child(tuile)


# Onglet Boîte & disque : trois colonnes de cartes au format 4 / 4,5, images entières.
func _remplir_boite(e: float) -> void:
	var grille_boite := GridContainer.new()
	grille_boite.columns = 2 if _largeur_fenetre() <= 650.0 else 3
	grille_boite.add_theme_constant_override("h_separation", roundi(10 * e))
	grille_boite.add_theme_constant_override("v_separation", roundi(10 * e))
	_zone_medias.add_child(grille_boite)
	for i: int in _boite:
		var carte: Button = _tuile(i, false, e, true)
		carte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grille_boite.add_child(carte)
		_garder_format(carte, carte, FORMAT_BOITE)


## La hauteur de « cible » suit la largeur de « reference » selon « format » (largeur / hauteur).
## Elle ne dépasse pas HAUTEUR_MEDIAS_MAX de la fenêtre : sur un écran peu haut
## (téléphone en paysage), une image doit laisser voir et toucher le reste.
func _garder_format(reference: Control, cible: Control, format: float) -> void:
	reference.resized.connect(func() -> void:
		var hauteur: float = minf(roundf(reference.size.x / format), roundf(get_viewport_rect().size.y * HAUTEUR_MEDIAS_MAX))
		if absf(cible.custom_minimum_size.y - hauteur) >= 1.0:
			cible.custom_minimum_size.y = hauteur)


## Carte de média : image cadrée (ou entière pour la boîte), voile, légende et
## icône d'agrandissement ; la carte vidéo ajoute la pastille de lecture et la durée.
func _tuile(index: int, grande: bool, e: float, entiere: bool = false) -> Button:
	var p: Palette = Config.palette()
	var video: bool = index < 0
	var carte := Button.new()
	carte.theme_type_variation = "CarteMedia"
	carte.focus_mode = Control.FOCUS_ALL
	carte.custom_minimum_size = Vector2(80, 60) * e
	carte.set_meta("cle", "media_video" if video else "image_%d" % index)
	var legende: String = tr("Vidéo de gameplay") if video else String(_galerie[index]["legende"])
	carte.tooltip_text = legende

	var bordure: Color = Color(p.accent, 0.63) if grande else Color(p.texte_secondaire.lightened(0.15), 0.27)
	var cadre: PanelContainer = Affichage.cadre_arrondi(10 * e, bordure,
		Color(p.ombre_teintee, 0.7) if grande else Color.TRANSPARENT, 13 * e if grande else 0.0, Vector2(0, 8) * e)
	cadre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	carte.add_child(cadre)
	var interieur: Control = cadre.get_meta("interieur")
	var fond := ColorRect.new()
	fond.color = p.surface.lerp(p.surface_2, 0.15)
	interieur.add_child(fond)

	var duree: Label = null
	if video:
		duree = _contenu_video(interieur, e)
	else:
		var image := TextureRect.new()
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if entiere else TextureRect.STRETCH_KEEP_ASPECT_COVERED
		image.material = null if entiere else _materiau(1.12, 1.12)
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if entiere:
			# Jaquette, dos, disque : en entier, à 8 px du bord.
			var retrait := MarginContainer.new()
			for cote: String in ["left", "right", "top", "bottom"]:
				retrait.add_theme_constant_override("margin_" + cote, roundi(8 * e))
			retrait.add_child(image)
			interieur.add_child(retrait)
		else:
			interieur.add_child(image)
		Scraper.texture_fichier(_galerie[index]["chemin"], 1280, func(tex: Texture2D) -> void:
			if tex != null and is_instance_valid(image):
				image.texture = tex)

	# Voile du bas, sous la légende.
	if grande:
		interieur.add_child(Affichage.rect_degrade(PackedColorArray([Color(p.fond.darkened(0.3), 0.95), Color(p.surface, 0.21), Color(p.fond, 0.1)]),
			PackedFloat32Array([0.0, 0.65, 1.0]), 0.0))
	else:
		interieur.add_child(Affichage.rect_degrade(PackedColorArray([Color(p.fond.darkened(0.25), 0.96), Color(p.fond.darkened(0.25), 0.29), Color(p.fond, 0.0)]),
			PackedFloat32Array([0.01, 0.53, 0.79]), 0.0))

	if video:
		var centre := CenterContainer.new()
		centre.add_child(_bouton_lecture(e))
		Affichage.poser_dessus(cadre, centre)

	# Légende : 11 px à 7 / 8 px du bord (14 px à 13 / 15 px pour la grande carte).
	var marge := MarginContainer.new()
	marge.add_theme_constant_override("margin_left", roundi((15 if grande else 8) * e) + 1)
	marge.add_theme_constant_override("margin_right", roundi((10 if grande else 8) * e) + 1)
	marge.add_theme_constant_override("margin_bottom", roundi((13 if grande else 7) * e) + 1)
	Affichage.poser_dessus(cadre, marge)
	var ligne := HBoxContainer.new()
	ligne.size_flags_vertical = Control.SIZE_SHRINK_END
	ligne.add_theme_constant_override("separation", roundi(5 * e))
	marge.add_child(ligne)
	var nom: Label = _texte(legende, "")
	nom.autowrap_mode = TextServer.AUTOWRAP_OFF
	nom.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nom.add_theme_font_override("font", FabriqueTheme.police(650))
	nom.add_theme_font_size_override("font_size", roundi((14 if grande else 11) * e))
	nom.add_theme_color_override("font_color", p.texte_sur_image)
	ligne.add_child(nom)
	if duree != null:
		ligne.add_child(duree.get_parent())
	if not video:
		ligne.add_child(_icone("res://icones/plein_ecran.svg", 14 * e, p.texte_sur_image))

	Affichage.ignorer_souris(cadre)
	Affichage.animer_focus(carte, 1.02)
	if video:
		carte.pressed.connect(_regarder_video)
	else:
		carte.pressed.connect(_ouvrir_image.bind(index))
	return carte


# Pastille de lecture : 54 px, dégradé cuivré, anneau translucide de 7 px.
func _bouton_lecture(e: float) -> Control:
	var p: Palette = Config.palette()
	var anneau := PanelContainer.new()
	var halo := StyleBoxFlat.new()
	halo.bg_color = Color(p.accent_doux(), 0.15)
	halo.set_corner_radius_all(99)
	halo.set_content_margin_all(7 * e)
	halo.shadow_color = Color(p.accent.darkened(0.05), 0.45)
	halo.shadow_size = roundi(13 * e)
	halo.anti_aliasing = true
	anneau.add_theme_stylebox_override("panel", halo)
	var rond: PanelContainer = Affichage.cadre_arrondi(27 * e, p.accent_doux().lightened(0.25))
	rond.custom_minimum_size = Vector2(54, 54) * e
	anneau.add_child(rond)
	var interieur: Control = rond.get_meta("interieur")
	interieur.add_child(Affichage.rect_degrade(PackedColorArray([p.accent_doux().lightened(0.2), p.accent.lerp(p.accent_chaud, 0.25)]),
		PackedFloat32Array([0.0, 1.0]), 135.0))
	var centre := CenterContainer.new()
	interieur.add_child(centre)
	var triangle: TextureRect = _icone("res://icones/jouer.svg", 19 * e, p.texte_sur_accent)
	centre.add_child(triangle)
	Affichage.ignorer_souris(anneau)
	return anneau


# La carte vidéo montre une image tirée du clip ; la lecture (avec le son) se
# lance à la demande, dans le lecteur intégré en grand.
# Renvoie l'étiquette de durée (dans sa pastille), remplie une fois le clip ouvert.
func _contenu_video(interieur: Control, e: float) -> Label:
	var p: Palette = Config.palette()
	var chemin: String = Config.chemin_donnees(String(_fiche["medias"].get("video", "")))
	var pastille := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = p.fond.lerp(p.surface, 0.3).darkened(0.1)
	style.set_border_width_all(1)
	style.border_color = Color(p.accent_doux(), 0.4)
	style.set_corner_radius_all(roundi(4 * e))
	style.content_margin_left = 6 * e
	style.content_margin_right = 6 * e
	style.content_margin_top = 2 * e
	style.content_margin_bottom = 2 * e
	pastille.add_theme_stylebox_override("panel", style)
	pastille.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pastille.hide()
	var duree: Label = _texte("", "")
	duree.autowrap_mode = TextServer.AUTOWRAP_OFF
	duree.add_theme_font_override("font", FabriqueTheme.police(600, false, roundi(0.3 * e)))
	duree.add_theme_font_size_override("font_size", roundi(10 * e))
	duree.add_theme_color_override("font_color", p.texte_sur_image)
	pastille.add_child(duree)

	# Affiche de repli (capture), visible tant que l'image du clip n'est pas prête.
	var affiche := TextureRect.new()
	affiche.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	affiche.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	affiche.material = _materiau(1.12, 1.3)
	interieur.add_child(affiche)
	var capture: String = String(_fiche["medias"].get("capture", ""))
	if not capture.is_empty():
		Scraper.texture(capture, func(tex: Texture2D) -> void:
			if tex != null and is_instance_valid(affiche):
				affiche.texture = tex)
	if not FileAccess.file_exists(chemin) or chemin.get_extension().to_lower() != "ogv":
		# Pas lisible ici : l'appui ouvre le lecteur du système.
		return duree

	var cadre := AspectRatioContainer.new()
	cadre.stretch_mode = AspectRatioContainer.STRETCH_COVER
	cadre.ratio = 4.0 / 3.0
	cadre.modulate.a = 0.0
	interieur.add_child(cadre)
	_video = VideoStreamPlayer.new()
	_video.expand = true
	_video.material = _materiau(1.12, 1.3)
	var flux := VideoStreamTheora.new()
	flux.file = chemin
	_video.stream = flux
	_video.volume_db = -80.0
	cadre.add_child(_video)
	# Lecture muette lancée une fois la carte dans la page, le temps d'obtenir une image.
	_video.autoplay = true
	_figer_miniature.call_deferred(cadre, duree)
	return duree


# Laisse défiler le clip (invisible, sans le son) un court instant pour
# dépasser l'écran noir du début, puis fige l'image et la montre.
func _figer_miniature(cadre: AspectRatioContainer, duree: Label) -> void:
	var images_vues: int = 0
	for i: int in 240:
		await get_tree().process_frame
		if not is_instance_valid(_video) or not is_instance_valid(cadre):
			return
		var texture: Texture2D = _video.get_video_texture()
		if texture == null or texture.get_height() <= 0:
			continue
		if images_vues == 0:
			cadre.ratio = float(texture.get_width()) / texture.get_height()
			var secondes: int = roundi(_video.get_stream_length())
			if secondes > 0:
				duree.text = "%d:%02d" % [secondes / 60, secondes % 60]
				(duree.get_parent() as Control).show()
		images_vues += 1
		if images_vues >= 75:
			break
	if is_instance_valid(_video):
		_video.paused = true
		create_tween().tween_property(cadre, "modulate:a", 1.0, 0.25)


# La miniature reste figée : rien à reprendre après le menu ou la visionneuse.
func _pauser_video(_pause: bool) -> void:
	if is_instance_valid(_video) and _video.is_playing():
		_video.paused = true


# --- Visionneuse ---

func _creer_visionneuse() -> void:
	var e: float = echelle()
	_visionneuse = Control.new()
	_visionneuse.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_visionneuse.hide()
	add_child(_visionneuse)
	var fond := ColorRect.new()
	fond.color = Color(Config.palette().ombre, 0.94)
	fond.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_visionneuse.add_child(fond)

	var marge := MarginContainer.new()
	marge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for cote: String in ["left", "top", "right", "bottom"]:
		marge.add_theme_constant_override("margin_" + cote, roundi(28 * e))
	_visionneuse.add_child(marge)
	var rangee := HBoxContainer.new()
	rangee.add_theme_constant_override("separation", roundi(24 * e))
	marge.add_child(rangee)

	var centre := VBoxContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.add_theme_constant_override("separation", roundi(12 * e))
	rangee.add_child(centre)
	_vue = TextureRect.new()
	_vue.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vue.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_vue.size_flags_vertical = Control.SIZE_EXPAND_FILL
	centre.add_child(_vue)
	_lecteur = VideoStreamPlayer.new()
	_lecteur.add_to_group("video_sonore")
	_lecteur.expand = true
	_lecteur.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lecteur.hide()
	centre.add_child(_lecteur)
	_legende = _texte("", "TexteSecondaire")
	_legende.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	centre.add_child(_legende)

	# Boutons en colonne : gauche / droite restent libres pour changer d'image.
	var boutons := VBoxContainer.new()
	boutons.add_theme_constant_override("separation", roundi(12 * e))
	boutons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rangee.add_child(boutons)
	_bouton_fermer = bouton(tr("Fermer"), "vue_fermer", "fermer", _fermer_visionneuse)
	boutons.add_child(_bouton_fermer)
	boutons.add_child(bouton(tr("Précédente"), "vue_precedente", "retour", _image_voisine.bind(-1)))
	boutons.add_child(bouton(tr("Suivante"), "vue_suivante", "jouer", _image_voisine.bind(1)))
	_bouton_retirer = bouton(tr("Retirer cette image"), "vue_retirer", "fermer", _retirer_image_vue)
	boutons.add_child(_bouton_retirer)


func _input(event: InputEvent) -> void:
	if _visionneuse == null or not _visionneuse.visible or _lecteur.visible:
		return
	if event.is_action_pressed("ui_left"):
		_image_voisine(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_right"):
		_image_voisine(1)
		get_viewport().set_input_as_handled()


func _ouvrir_image(i: int) -> void:
	_lecteur.stop()
	_lecteur.hide()
	_vue.show()
	_pauser_video(true)
	_defilement.hide()
	_visionneuse.show()
	_afficher_image(i)
	_bouton_fermer.grab_focus()


func _afficher_image(i: int) -> void:
	_index_vue = posmod(i, _galerie.size())
	var element: Dictionary = _galerie[_index_vue]
	_legende.text = "%d / %d · %s" % [_index_vue + 1, _galerie.size(), element["legende"]]
	_bouton_retirer.visible = not String(element["relatif"]).is_empty()
	_vue.texture = null
	var index: int = _index_vue
	Scraper.texture_fichier(element["chemin"], 2160, func(tex: Texture2D) -> void:
		if is_instance_valid(_vue) and index == _index_vue:
			_vue.texture = tex
	)


func _image_voisine(sens: int) -> void:
	if not _galerie.is_empty() and not _lecteur.visible:
		_afficher_image(_index_vue + sens)


func _retirer_image_vue() -> void:
	var relatif: String = _galerie[_index_vue]["relatif"]
	_fermer_visionneuse()
	Scraper.retirer_image(_fiche["id"], relatif)


func _fermer_visionneuse() -> void:
	var video: bool = _lecteur.visible
	_lecteur.stop()
	_lecteur.hide()
	_visionneuse.hide()
	_defilement.show()
	_pauser_video(false)
	focaliser.call_deferred("media_video" if video else "image_%d" % _index_vue)


# Godot ne lit nativement que l'Ogg Theora (.ogv) ; les autres formats
# s'ouvrent dans le lecteur vidéo du système.
func _regarder_video() -> void:
	var chemin: String = Config.chemin_donnees(String(_fiche["medias"].get("video", "")))
	if not FileAccess.file_exists(chemin):
		_message.text = tr("Vidéo introuvable : %s") % chemin
		return
	if chemin.get_extension().to_lower() != "ogv":
		OS.shell_open(chemin)
		_message.text = tr("La vidéo s'ouvre dans votre lecteur habituel (la lecture dans AegisFE accepte le format .ogv).")
		return
	var flux := VideoStreamTheora.new()
	flux.file = chemin
	_lecteur.stream = flux
	_vue.hide()
	_lecteur.show()
	_bouton_retirer.hide()
	_legende.text = _fiche["titre"]
	_defilement.hide()
	_visionneuse.show()
	_lecteur.play()
	_bouton_fermer.grab_focus()


# --- Succès RetroAchievements ---
# Progression du compte sur ce jeu : compteur, points, barre, et les badges
# (obtenus en couleur, les autres grisés). Seulement pour les profils autorisés.

const BADGES_MAX: int = 48


func _succes_ra(parent: VBoxContainer, e: float) -> void:
	_ra_zone = null
	var ps3: bool = _trophees_ps3_possibles()
	if not ps3 and not Succes.disponible(_fiche):
		return
	var p: Palette = Config.palette()
	var cadre := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(p.surface.lerp(p.surface_2, 0.25), 0.6)
	style.set_border_width_all(1)
	style.border_color = Color(p.texte_secondaire.lightened(0.1), 0.17)
	style.set_corner_radius_all(roundi(9 * e))
	style.set_content_margin_all(15 * e)
	cadre.add_theme_stylebox_override("panel", style)
	parent.add_child(cadre)
	_ra_zone = VBoxContainer.new()
	_ra_zone.add_theme_constant_override("separation", roundi(8 * e))
	cadre.add_child(_ra_zone)
	_remplir_succes_ra()
	if _ra_demande:
		return
	_ra_demande = true
	if ps3:
		_demander_trophees_ps3()
	else:
		Succes.demander(_fiche)


# Trophées PS3 : lus dans les dossiers de RPCS3, sans compte. Même règle que
# les succès : seulement pour les profils autorisés.
func _trophees_ps3_possibles() -> bool:
	if _fiche.is_empty() or Config.mode_demo or Lanceur.systeme() != "windows":
		return false
	if Bibliotheque.console_de(_fiche["id"]) != "ps3" or not Profils.succes(Profils.id_actif()):
		return false
	return Lanceur.profils("ps3").has("rpcs3")


func _demander_trophees_ps3() -> void:
	var id: String = _fiche["id"]
	var chemin: String = String(_fiche.get("chemin", ""))
	var exe: String = Lanceur.trouver_executable("ps3", "rpcs3")
	if exe.is_empty():
		_sur_progression_ra(id, {}, tr("RPCS3 introuvable : indiquez son exécutable dans Paramètres › Émulateurs."))
		return
	# L'ISO est lue sur le disque : hors du fil principal.
	WorkerThreadPool.add_task(func() -> void:
		var ensembles: Array[Dictionary] = TropheesPs3.progression(chemin, exe)
		_sur_progression_ra.call_deferred(id, {"ps3": true, "ensembles": ensembles}, ""), false, "Trophées PS3")


func _sur_progression_ra(id: String, resultat: Dictionary, erreur: String) -> void:
	if _fiche.is_empty() or id != _fiche["id"]:
		return
	_ra_resultat = resultat
	_ra_erreur = erreur
	_remplir_succes_ra()


func _remplir_succes_ra() -> void:
	if _ra_zone == null or not is_instance_valid(_ra_zone):
		return
	vider(_ra_zone)
	var e: float = echelle()
	var ps3: bool = _trophees_ps3_possibles()
	_ra_zone.add_child(_titre_section(tr("Trophées PlayStation 3") if ps3 else tr("Succès RetroAchievements"), e, 16.0, false))
	if not _ra_erreur.is_empty():
		_ra_zone.add_child(_texte(_ra_erreur, "Texte13"))
		return
	if _ra_resultat.is_empty():
		_ra_zone.add_child(_texte(tr("Chargement des trophées…") if ps3 else tr("Chargement des succès…"), "Texte13"))
		return
	if not ps3:
		_dessiner_progression(_ra_resultat, "", false, e)
		return
	var ensembles: Array = _ra_resultat.get("ensembles", [])
	if ensembles.is_empty():
		_ra_zone.add_child(_texte(tr("Aucun trophée encore : RPCS3 crée la liste au premier lancement du jeu."), "Texte13"))
		return
	for ensemble: Dictionary in ensembles:
		# Compilation (ex. trilogie) : un ensemble par jeu, chacun titré.
		_dessiner_progression(ensemble, String(ensemble["titre"]) if ensembles.size() > 1 else "", true, e)


func _dessiner_progression(r: Dictionary, sous_titre: String, ps3: bool, e: float) -> void:
	var p: Palette = Config.palette()
	if not sous_titre.is_empty():
		_ra_zone.add_child(_texte(sous_titre, "Gras"))
	var total: int = int(r["total"])
	if total == 0:
		_ra_zone.add_child(_texte(tr("Aucun succès pour ce jeu sur RetroAchievements."), "Texte13"))
		return
	var obtenus: int = int(r["obtenus"])
	var resume: String = tr("%d trophées sur %d · %d points sur %d") if ps3 else tr("%d succès sur %d · %d points sur %d")
	_ra_zone.add_child(_texte(resume % [obtenus, total, int(r["points_obtenus"]), int(r["points_total"])], "Texte13"))
	var barre := ProgressBar.new()
	barre.show_percentage = false
	barre.max_value = total
	barre.value = obtenus
	barre.custom_minimum_size.y = 6 * e
	var fond := StyleBoxFlat.new()
	fond.bg_color = p.surface_2
	fond.set_corner_radius_all(roundi(3 * e))
	var plein := StyleBoxFlat.new()
	plein.bg_color = p.accent
	plein.set_corner_radius_all(roundi(3 * e))
	barre.add_theme_stylebox_override("background", fond)
	barre.add_theme_stylebox_override("fill", plein)
	_ra_zone.add_child(barre)
	var liste: Array = r["succes"]
	if obtenus > 0:
		var dernier: Dictionary = liste[0]
		_ra_zone.add_child(_texte((tr("Dernier trophée : %s — %s") if ps3 else tr("Dernier succès : %s — %s")) % [dernier["titre"], dernier["description"]], "Texte13"))
	# Badges : survol (souris) pour le détail ; les grisés restent à obtenir.
	var badges := HFlowContainer.new()
	badges.add_theme_constant_override("h_separation", roundi(6 * e))
	badges.add_theme_constant_override("v_separation", roundi(6 * e))
	_ra_zone.add_child(badges)
	for a: Dictionary in liste.slice(0, BADGES_MAX):
		var image := TextureRect.new()
		image.custom_minimum_size = Vector2(44, 44) * e
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.tooltip_text = "%s (%d)\n%s" % [a["titre"], int(a["points"]), a["description"]]
		image.mouse_filter = Control.MOUSE_FILTER_PASS
		if not a["obtenu"]:
			image.modulate = Color(0.45, 0.45, 0.45, 0.55)
		badges.add_child(image)
		var afficher: Callable = func(tex: Texture2D) -> void:
			if is_instance_valid(image):
				image.texture = tex
		# Trophée caché non gagné : un « ? » plutôt que son image, qui en dirait trop.
		if ps3 and a["cache"] and not a["obtenu"]:
			image.texture = load("res://icones/trophee_cache.svg")
			continue
		if ps3:
			Scraper.texture_fichier(String(a["badge"]), 96, afficher)
		else:
			Succes.badge(String(a["badge"]), afficher)
	if liste.size() > BADGES_MAX:
		_ra_zone.add_child(_texte(tr("… et %d autres.") % (liste.size() - BADGES_MAX), "Texte13"))


# --- Mon avis ---
# Note sur 5 et petit mot, propres au profil actif (chacun garde le sien).

func _cadre_section(parent: VBoxContainer, e: float) -> VBoxContainer:
	var p: Palette = Config.palette()
	var cadre := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(p.surface.lerp(p.surface_2, 0.25), 0.6)
	style.set_border_width_all(1)
	style.border_color = Color(p.texte_secondaire.lightened(0.1), 0.17)
	style.set_corner_radius_all(roundi(9 * e))
	style.set_content_margin_all(15 * e)
	style.anti_aliasing = true
	cadre.add_theme_stylebox_override("panel", style)
	parent.add_child(cadre)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", roundi(8 * e))
	cadre.add_child(colonne)
	return colonne


func _mon_avis(parent: VBoxContainer, e: float) -> void:
	if Config.mode_demo:
		return
	var colonne: VBoxContainer = _cadre_section(parent, e)
	colonne.add_child(_titre_section(tr("Mon avis"), e, 16.0, false))
	var note: int = int(_fiche.get("note", 0))
	var etoiles := HBoxContainer.new()
	etoiles.add_theme_constant_override("separation", roundi(6 * e))
	colonne.add_child(etoiles)
	for n: int in range(1, 6):
		var b: Button = bouton("", "note_%d" % n, "favori_plein" if n <= note else "favoris", func() -> void:
			# Appuyer sur la note actuelle l'efface.
			var nouvelle: int = 0 if n == int(_fiche.get("note", 0)) else n
			Bibliotheque.definir_avis(_fiche["id"], nouvelle, String(_fiche.get("avis", "")))
			_reconstruire("note_%d" % n))
		b.theme_type_variation = "BoutonDouxIcone"
		b.tooltip_text = tr("%d sur 5") % n
		b.custom_minimum_size = Vector2(44, 44) * e
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if n <= note:
			b.add_theme_color_override("icon_normal_color", Config.palette().accent)
			b.add_theme_color_override("icon_focus_color", Config.palette().accent)
			b.add_theme_color_override("icon_hover_color", Config.palette().accent)
		etoiles.add_child(b)
	var mot := LineEdit.new()
	mot.placeholder_text = tr("Un petit mot sur ce jeu (Entrée pour enregistrer)")
	mot.text = String(_fiche.get("avis", ""))
	mot.max_length = Bibliotheque.AVIS_MAX
	mot.set_meta("cle", "avis")
	mot.custom_minimum_size.y = 44 * e
	mot.text_submitted.connect(func(t: String) -> void:
		Bibliotheque.definir_avis(_fiche["id"], int(_fiche.get("note", 0)), t)
		_message.text = tr("Avis enregistré."))
	mot.focus_exited.connect(func() -> void:
		if mot.text.strip_edges() != String(_fiche.get("avis", "")):
			Bibliotheque.definir_avis(_fiche["id"], int(_fiche.get("note", 0)), mot.text))
	colonne.add_child(mot)


# --- Défis en famille : meilleur score ou meilleur temps de chaque profil ---

func _defis_famille(parent: VBoxContainer, e: float) -> void:
	if Config.mode_demo or not Profils.gere() or Profils.nombre() < 2:
		return
	var id_jeu: String = _fiche["id"]
	var type: String = Defis.type_du_jeu(id_jeu)
	var colonne: VBoxContainer = _cadre_section(parent, e)
	colonne.add_child(_titre_section(tr("Défi en famille"), e, 16.0, false))
	# Score ou temps : choisi une fois par jeu.
	var types := HBoxContainer.new()
	types.add_theme_constant_override("separation", roundi(8 * e))
	colonne.add_child(types)
	for t: Array in [["score", tr("Meilleur score")], ["temps", tr("Meilleur temps")]]:
		var choix: String = t[0]
		var puce := Button.new()
		puce.theme_type_variation = "Puce"
		puce.text = String(t[1])
		puce.toggle_mode = true
		puce.button_pressed = choix == type
		puce.set_meta("cle", "defi_type_" + choix)
		puce.custom_minimum_size.y = 40 * e
		puce.pressed.connect(func() -> void:
			if choix != Defis.type_du_jeu(id_jeu) and not Defis.classement(id_jeu).is_empty():
				_message.text = tr("Les records précédents sont effacés : ils ne se comparent pas.")
			Defis.definir_type(id_jeu, choix)
			_reconstruire("defi_type_" + choix))
		types.add_child(puce)

	var classement: Array[Dictionary] = Defis.classement(id_jeu)
	if classement.is_empty():
		colonne.add_child(_texte(tr("Aucun record pour l'instant : à vous de lancer le défi !"), "TexteSecondaire"))
	for i: int in classement.size():
		var r: Dictionary = classement[i]
		var profil: Dictionary = Profils.obtenir(String(r["profil"]))
		var nom: String = String(profil.get("nom", tr("Profil supprimé")))
		var ligne: Label = _texte("%s  %s — %s" % ["%d." % (i + 1), nom, Defis.formater(type, int(r["valeur"]))],
			"TexteSecondaire" if i > 0 else "TexteAccent")
		ligne.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		colonne.add_child(ligne)

	# Saisie du record du profil actif.
	var saisie := LineEdit.new()
	saisie.placeholder_text = tr("Mon temps (ex. 3:07), puis Entrée") if type == "temps" else tr("Mon score, puis Entrée")
	saisie.set_meta("cle", "defi_saisie")
	saisie.custom_minimum_size.y = 44 * e
	saisie.text_submitted.connect(func(texte: String) -> void:
		var valeur: int = Defis.lire(type, texte)
		if valeur <= 0:
			_message.text = tr("Valeur non reconnue : un nombre pour un score, minutes:secondes pour un temps.")
			return
		if Defis.noter(id_jeu, Profils.id_actif(), valeur):
			_message.text = tr("Nouveau record pour %s !") % String(Profils.actif().get("nom", ""))
			_reconstruire("defi_saisie")
		else:
			_message.text = tr("Votre record actuel est meilleur : il est conservé."))
	colonne.add_child(saisie)


func _texte_coop() -> String:
	var choix: Variant = _fiche.get("coop")
	if choix is bool:
		return tr("Oui") if choix else tr("Non")
	match Coop.etat(_fiche):
		Coop.PROBABLE:
			return tr("Probablement (automatique)")
	return tr("Non (automatique)")


# Automatique -> Oui -> Non -> Automatique.
func _coop_suivant() -> void:
	var choix: Variant = _fiche.get("coop")
	var suivant: Variant = true if not choix is bool else (false if choix else null)
	Bibliotheque.definir_coop(_fiche["id"], suivant)
	_reconstruire("coop")
