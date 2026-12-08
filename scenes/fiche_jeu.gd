extends Page
## Fiche d'un jeu, en affiche de cinéma. En haut, un bandeau panoramique tiré
## du visuel du jeu : plateforme, titre, sous-titre, année · genre · studio,
## Jouer / Favoris / Options, et la jaquette en objet de collection à droite.
## Dessous, « En images » (Captures & vidéo / Boîte & disque) puis « À propos »,
## et le panneau Informations (le statut s'y change). Les réglages plus rares
## (émulateur, exécutable, médias, ScreenScraper, description) sont dans Options.
# Paramètres : {"id": identifiant du jeu}.

## Hauteur du bandeau sur grand écran (la jaquette en prend les deux tiers).
const HAUTEUR_BANDEAU: float = 520.0
const LARGEUR_INFOS: float = 420.0
## Hauteur de la grande carte « Captures & vidéo ».
const HAUTEUR_MEDIAS: float = 400.0
const HAUTEUR_VIGNETTE: float = 190.0
const STATUTS: Array[String] = ["jamais", "en-cours", "termine"]
const FILTRES_IMAGES: PackedStringArray = ["*.png, *.jpg, *.jpeg, *.webp, *.bmp ; Images"]
const FILTRES_VIDEOS: PackedStringArray = ["*.ogv, *.mp4, *.mkv, *.webm, *.avi, *.mov ; Vidéos"]

## Onglet des médias, gardé d'une fiche à l'autre.
static var _onglet_medias: String = "en_jeu"

var _fiche: Dictionary = {}
var _console: String = ""
var _colonne: VBoxContainer
var _defilement: Control
var _jaquette: PanelContainer
var _bouton_jouer: Button
var _bouton_favori: Button
var _bouton_statut: Button
var _valeur_statut: Label
var _message: Label
var _valeur_emulateur: Label
var _actions_haut: Control
var _zone_medias: VBoxContainer
var _edition: TextEdit
## Toutes les images, dans l'ordre de la visionneuse : {chemin, legende, relatif}.
var _galerie: Array[Dictionary] = []
## Onglet « En jeu » : index dans _galerie, ou -1 pour la vidéo.
var _en_jeu: Array[int] = []
## Onglet « Jaquette & disque » : index dans _galerie.
var _boite: Array[int] = []
## Jeux proposés par ScreenScraper pour le choix manuel : [{gameid, titre, annee}].
var _choix_ss: Array = []

var _hauteur_jaquette: float = 0.0

# Clip de la carte vidéo, figé sur une image (miniature).
var _video: VideoStreamPlayer

# Menu Options (par-dessus la page).
var _options: Control
var _contenu_options: VBoxContainer
var _bouton_coeur: Button

# Visionneuse plein écran (images et vidéo).
var _visionneuse: Control
var _vue: TextureRect
var _lecteur: VideoStreamPlayer
var _legende: Label
var _bouton_fermer: Button
var _bouton_retirer: Button
var _index_vue: int = 0


func titre_page() -> String:
	return _fiche.get("titre", "")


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
	_construire()
	_creer_options()
	_creer_visionneuse()
	get_viewport().gui_focus_changed.connect(_sur_focus)


# Le défilement ne suit le focus que jusqu'aux boutons : sur eux, on remonte tout
# en haut pour revoir le bandeau en entier.
func _sur_focus(focus: Control) -> void:
	if is_instance_valid(_actions_haut) and _actions_haut.is_ancestor_of(focus):
		_remonter.call_deferred()


func _remonter() -> void:
	var defilement: ScrollContainer = _defilement as ScrollContainer
	if defilement != null and defilement.scroll_vertical > 0:
		create_tween().tween_property(defilement, "scroll_vertical", 0, 0.18)


func _construire() -> void:
	vider(_colonne)
	_edition = null
	_video = null
	var e: float = echelle()
	_construire_galerie()
	_bandeau(e)
	# Grand écran : « En images » et « À propos » à gauche, Informations à droite.
	# Petit écran : tout s'empile (bandeau, vidéo, galerie, informations, à propos).
	var large: bool = Config.format_effectif() == "bureau"
	var corps: BoxContainer = HBoxContainer.new() if large else VBoxContainer.new()
	corps.add_theme_constant_override("separation", roundi(36 * e))
	_colonne.add_child(corps)
	var gauche := VBoxContainer.new()
	gauche.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gauche.add_theme_constant_override("separation", roundi(22 * e))
	corps.add_child(gauche)
	_medias(gauche, e)
	if large:
		_a_propos(gauche, e)
		_informations(corps, e, true)
	else:
		_informations(corps, e, false)
		var bas := VBoxContainer.new()
		bas.add_theme_constant_override("separation", roundi(14 * e))
		corps.add_child(bas)
		_a_propos(bas, e)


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


## Titre de section de la fiche, dans la police condensée des titres de jeu.
func _titre_bloc(texte: String, e: float, taille: float = 34.0) -> Label:
	var l: Label = _texte(texte, "")
	var px: int = roundi(taille * e)
	l.add_theme_font_override("font", FabriqueTheme.police_condensee(750, px))
	l.add_theme_font_size_override("font_size", px)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l


func _degrade(couleurs: PackedColorArray, positions: PackedFloat32Array, vers: Vector2) -> TextureRect:
	var degrade := Gradient.new()
	degrade.offsets = positions
	degrade.colors = couleurs
	var texture := GradientTexture2D.new()
	texture.gradient = degrade
	texture.fill_from = Vector2.ZERO
	texture.fill_to = vers
	texture.width = 256 if vers.x > 0 else 4
	texture.height = 256 if vers.y > 0 else 4
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


# --- Bandeau panoramique : illustration, titre, actions, jaquette de collection ---

func _bandeau(e: float) -> void:
	var p: Palette = Config.palette()
	var large: bool = Config.format_effectif() == "bureau"
	var cadre := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = p.surface
	style.set_corner_radius_all(roundi(18 * e))
	style.anti_aliasing = true
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = roundi(18 * e)
	style.shadow_offset = Vector2(0, 8 * e)
	cadre.add_theme_stylebox_override("panel", style)
	cadre.custom_minimum_size.y = (HAUTEUR_BANDEAU if large else 0.0) * e
	_colonne.add_child(cadre)

	# L'illustration et ses voiles restent dans les coins arrondis.
	var scene := Control.new()
	scene.clip_contents = true
	scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cadre.add_child(scene)
	var image := TextureRect.new()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_SCALE
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene.add_child(image)
	scene.resized.connect(_cadrer_illustration.bind(scene, image))
	_charger_illustration(scene, image)
	# Dégradés localisés : à gauche sous le texte, en bas sous les boutons ;
	# le reste de l'illustration garde sa lumière.
	var gauche: TextureRect = _degrade(PackedColorArray([Color(p.fond, 0.96), Color(p.fond, 0.78), Color(p.fond, 0.0)]),
		PackedFloat32Array([0.0, 0.32, 0.66]), Vector2(1, 0))
	gauche.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scene.add_child(gauche)
	var bas: TextureRect = _degrade(PackedColorArray([Color(p.fond, 0.0), Color(p.fond, 0.82)]),
		PackedFloat32Array([0.58, 1.0]), Vector2(0, 1))
	bas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scene.add_child(bas)
	# Liseré fin par-dessus l'image.
	var contour := Panel.new()
	var trace := StyleBoxFlat.new()
	trace.draw_center = false
	trace.border_color = Color(p.texte, 0.1)
	trace.set_border_width_all(1)
	trace.set_corner_radius_all(roundi(18 * e))
	trace.anti_aliasing = true
	contour.add_theme_stylebox_override("panel", trace)
	contour.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cadre.add_child(contour)
	cadre.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW

	var marge := MarginContainer.new()
	marge.add_theme_constant_override("margin_left", roundi(56 * e))
	marge.add_theme_constant_override("margin_right", roundi(64 * e))
	marge.add_theme_constant_override("margin_top", roundi(44 * e))
	marge.add_theme_constant_override("margin_bottom", roundi(48 * e))
	cadre.add_child(marge)
	var corps := HBoxContainer.new()
	corps.add_theme_constant_override("separation", roundi(40 * e))
	marge.add_child(corps)

	var infos := VBoxContainer.new()
	infos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	infos.size_flags_vertical = Control.SIZE_SHRINK_END
	infos.add_theme_constant_override("separation", roundi(8 * e))
	corps.add_child(infos)

	# Plateforme : un filet cuivré puis son nom.
	var surtitre := HBoxContainer.new()
	surtitre.add_theme_constant_override("separation", roundi(12 * e))
	infos.add_child(surtitre)
	var filet := ColorRect.new()
	filet.color = p.accent
	filet.custom_minimum_size = Vector2(28, 2) * e
	filet.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	surtitre.add_child(filet)
	var nom_console: Label = _texte(Plateformes.nom(_console).to_upper(), "Surtitre")
	nom_console.autowrap_mode = TextServer.AUTOWRAP_OFF
	nom_console.add_theme_color_override("font_color", Color(p.texte, 0.82))
	_ombre(nom_console)
	surtitre.add_child(nom_console)

	var parties: PackedStringArray = _decouper_titre(String(_fiche["titre"]))
	var titre: Label = _texte(parties[0], "")
	var taille_titre: int = roundi((100 if large else 66) * e)
	titre.add_theme_font_override("font", FabriqueTheme.police_condensee(850, taille_titre))
	titre.add_theme_font_size_override("font_size", taille_titre)
	titre.add_theme_constant_override("line_spacing", roundi(-14 * e))
	titre.add_theme_color_override("font_color", p.texte)
	_ombre(titre)
	infos.add_child(titre)
	if parties.size() > 1:
		var sous_titre: Label = _texte(parties[1], "")
		var taille_sous_titre: int = roundi((42 if large else 30) * e)
		sous_titre.add_theme_font_override("font", FabriqueTheme.police_condensee(550, taille_sous_titre))
		sous_titre.add_theme_font_size_override("font_size", taille_sous_titre)
		sous_titre.add_theme_color_override("font_color", Color(p.texte, 0.9))
		_ombre(sous_titre)
		infos.add_child(sous_titre)

	var details: PackedStringArray = []
	for valeur: String in [Affichage.annee(_fiche["annee"]), String(_fiche["genre"]), String(_fiche["studio"])]:
		if not valeur.strip_edges().is_empty() and valeur != "—":
			details.append(valeur)
	if not details.is_empty():
		var ligne: Label = _texte("  ·  ".join(details), "")
		ligne.add_theme_color_override("font_color", Color(p.texte, 0.84))
		_ombre(ligne)
		infos.add_child(ligne)

	var espace := Control.new()
	espace.custom_minimum_size.y = 14 * e
	infos.add_child(espace)
	_actions_haut = _actions(e)
	infos.add_child(_actions_haut)
	_message = _texte("", "TexteAccent")
	infos.add_child(_message)
	_afficher_choix_ss(infos, e)
	_verifier_emulateur()

	# Jaquette, objet de collection : légèrement inclinée, liseré fin, ombre douce.
	var hauteur: float = (HAUTEUR_BANDEAU * 0.66 if large else 210.0) * e
	var ratio: float = Bibliotheque.ratio_jaquette(_fiche)
	var vitrine := PanelContainer.new()
	var cadre_jaquette := StyleBoxFlat.new()
	cadre_jaquette.bg_color = Color(0, 0, 0, 0)
	cadre_jaquette.border_color = Color(p.texte, 0.22)
	cadre_jaquette.set_border_width_all(1)
	cadre_jaquette.set_corner_radius_all(roundi(10 * e))
	cadre_jaquette.shadow_color = Color(0, 0, 0, 0.6)
	cadre_jaquette.shadow_size = roundi(30 * e)
	cadre_jaquette.shadow_offset = Vector2(6, 16) * e
	cadre_jaquette.anti_aliasing = true
	vitrine.add_theme_stylebox_override("panel", cadre_jaquette)
	# Les conteneurs annulent la rotation de leurs enfants : la vitrine est posée
	# dans un simple support qui prend sa taille.
	var support := Control.new()
	support.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	support.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitrine.rotation_degrees = 3.0
	vitrine.resized.connect(func() -> void:
		vitrine.pivot_offset = vitrine.size / 2.0
		support.custom_minimum_size = vitrine.size)
	vitrine.minimum_size_changed.connect(func() -> void: vitrine.size = vitrine.get_combined_minimum_size())
	_hauteur_jaquette = hauteur
	_jaquette = Affichage.jaquette(_fiche, _console, Vector2(hauteur * ratio, hauteur), e, _ajuster_jaquette)
	vitrine.add_child(_jaquette)
	support.add_child(vitrine)
	corps.add_child(support)


## « Brothers in Arms : Road to Hill 30 » -> titre et sous-titre.
func _decouper_titre(titre: String) -> PackedStringArray:
	for separateur: String in [" : ", ": ", " - ", " – "]:
		var i: int = titre.find(separateur)
		if i > 0 and i + separateur.length() < titre.length():
			return PackedStringArray([titre.left(i).strip_edges(), titre.substr(i + separateur.length()).strip_edges()])
	return PackedStringArray([titre])


# Illustration (fanart), sinon capture, sinon écran titre ; sans visuel, un
# dégradé discret aux couleurs de la plateforme.
func _charger_illustration(scene: Control, image: TextureRect) -> void:
	var medias: Dictionary = _fiche["medias"]
	for cle: String in ["fanart", "capture", "titre_ecran"]:
		var relatif: String = String(medias.get(cle, ""))
		if relatif.is_empty() or not FileAccess.file_exists(Config.chemin_donnees(relatif)):
			continue
		Scraper.texture(relatif, func(tex: Texture2D) -> void:
			if is_instance_valid(image) and tex != null:
				image.texture = tex
				_cadrer_illustration(scene, image))
		return
	var couleur: Color = Plateformes.couleur(_console)
	var degrade := Gradient.new()
	degrade.colors = PackedColorArray([couleur.darkened(0.55), Color(couleur.darkened(0.7), 0.0)])
	var halo := GradientTexture2D.new()
	halo.gradient = degrade
	halo.fill = GradientTexture2D.FILL_RADIAL
	halo.fill_from = Vector2(0.8, 0.35)
	halo.fill_to = Vector2(0.15, 1.1)
	image.texture = halo
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# Cadrage « couverture » calé à droite : le sujet, souvent au centre-droit de
# l'illustration, reste visible à côté du titre au lieu de passer dessous.
func _cadrer_illustration(scene: Control, image: TextureRect) -> void:
	if not is_instance_valid(image) or image.texture == null or image.texture is GradientTexture2D:
		return
	var zone: Vector2 = scene.size
	var source: Vector2 = image.texture.get_size()
	if zone.x <= 0 or source.x <= 0 or source.y <= 0:
		return
	var echelle_image: float = maxf(zone.x / source.x, zone.y / source.y)
	var taille: Vector2 = source * echelle_image
	image.size = taille
	# Calé à droite, un peu au-dessus du centre (les visages sont rarement en bas).
	image.position = Vector2(zone.x - taille.x, (zone.y - taille.y) * 0.35)


# Le texte reste lisible quelle que soit l'illustration derrière.
func _ombre(label: Label) -> void:
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", roundi(2 * echelle()))
	label.add_theme_constant_override("shadow_outline_size", roundi(12 * echelle()))


# La jaquette garde sa hauteur et prend la largeur de l'image.
func _ajuster_jaquette(ratio: float) -> void:
	if is_instance_valid(_jaquette):
		_jaquette.custom_minimum_size.x = _hauteur_jaquette * ratio


func _actions(e: float) -> Control:
	var ligne: HFlowContainer = _rangee(e)
	# Jouer domine : plus grand, seul bouton cuivré du bandeau.
	_bouton_jouer = bouton(tr("Jouer"), "jouer", "jouer", _jouer)
	_bouton_jouer.theme_type_variation = "BoutonAccent"
	_bouton_jouer.custom_minimum_size = Vector2(210, 62) * e
	_bouton_jouer.add_theme_font_size_override("font_size", roundi(22 * e))
	ligne.add_child(_bouton_jouer)
	_bouton_favori = bouton(tr("Favoris"), "favori", "favoris", _basculer_favori)
	_bouton_favori.custom_minimum_size.y = 62 * e
	ligne.add_child(_bouton_favori)
	_actualiser_favori()
	var options: Button = bouton("", "options", "plus_options", _ouvrir_options)
	options.tooltip_text = tr("Options")
	options.custom_minimum_size = Vector2(62, 62) * e
	options.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ligne.add_child(options)
	# Au toucher, pas de touche Retour : un bouton la remplace.
	if Config.format_effectif() == "tactile":
		ligne.add_child(bouton(tr("Retour"), "retour", "retour", demander.bind("retour", {})))
	return ligne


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


## Nom seul, pour la case Émulateur (« par défaut » ne tiendrait pas).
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
	elif Lanceur.trouver_executable(_console, profil).is_empty():
		_message.text = tr("%s est introuvable : indiquez son exécutable dans Options.") % Lanceur.nom_profil(_console, profil)
	else:
		_message.text = ""


# --- Informations : panneau secondaire compact ---
# L'essentiel d'un coup d'œil (statut, temps de jeu, console, émulateur) en
# quatre cases, le reste en lignes plus discrètes.

func _informations(parent: BoxContainer, e: float, large: bool) -> void:
	var p: Palette = Config.palette()
	var cadre := PanelContainer.new()
	cadre.theme_type_variation = "Encadre"
	cadre.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if large:
		cadre.custom_minimum_size.x = LARGEUR_INFOS * e
	parent.add_child(cadre)
	var liste := VBoxContainer.new()
	liste.add_theme_constant_override("separation", roundi(12 * e))
	cadre.add_child(liste)
	var titre: Label = _titre_bloc(tr("Informations"), e, 28.0)
	liste.add_child(titre)

	var cases := GridContainer.new()
	cases.columns = 2
	cases.add_theme_constant_override("h_separation", roundi(10 * e))
	cases.add_theme_constant_override("v_separation", roundi(10 * e))
	liste.add_child(cases)
	# Le statut se change ici, d'un appui : Jamais lancé -> En cours -> Terminé.
	_bouton_statut = Button.new()
	_bouton_statut.theme_type_variation = "Carte"
	_bouton_statut.focus_mode = Control.FOCUS_ALL
	_bouton_statut.tooltip_text = tr("Changer le statut")
	_bouton_statut.set_meta("cle", "statut")
	_bouton_statut.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bouton_statut.pressed.connect(_statut_suivant)
	Affichage.focus_au_survol(_bouton_statut)
	var contenu_statut: VBoxContainer = _case(tr("Statut"), "", e)
	contenu_statut.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(12 * e))
	_valeur_statut = contenu_statut.get_child(1)
	_bouton_statut.add_child(contenu_statut)
	_bouton_statut.custom_minimum_size.y = 74 * e
	Affichage.ignorer_souris(contenu_statut)
	cases.add_child(_bouton_statut)
	_actualiser_statut()
	cases.add_child(_case_fixe(tr("Temps de jeu"), Affichage.duree(_fiche["temps_jeu_s"]), e))
	cases.add_child(_case_fixe(tr("Console"), Plateformes.nom(_console), e))
	var emulateur: PanelContainer = _case_fixe(tr("Émulateur"), _nom_emulateur_case(), e)
	_valeur_emulateur = emulateur.get_child(0).get_child(1)
	cases.add_child(emulateur)

	var lignes := VBoxContainer.new()
	lignes.add_theme_constant_override("separation", roundi(2 * e))
	liste.add_child(lignes)
	for paire: Array in [
		[tr("Dernière session"), Affichage.date(_fiche["derniere_session"])],
		[tr("Sortie"), Affichage.annee(_fiche["annee"])],
		[tr("Genre"), String(_fiche["genre"])],
		[tr("Développeur"), String(_fiche["studio"])],
		[tr("Joueurs"), Affichage.joueurs(_fiche["joueurs"])],
		[tr("Fichier"), String(_fiche["fichier"])],
	]:
		lignes.add_child(_separateur(p))
		var ligne: HBoxContainer = _ligne_info(paire[0], paire[1], e)
		var marge := MarginContainer.new()
		marge.add_theme_constant_override("margin_top", roundi(7 * e))
		marge.add_theme_constant_override("margin_bottom", roundi(7 * e))
		marge.add_child(ligne)
		lignes.add_child(marge)
		if paire[0] == tr("Fichier"):
			(ligne.get_child(1) as Label).autowrap_mode = TextServer.AUTOWRAP_ARBITRARY


## Case « libellé / valeur » : petit libellé en capitales, valeur bien lisible.
func _case(libelle: String, valeur: String, e: float) -> VBoxContainer:
	var boite := VBoxContainer.new()
	boite.add_theme_constant_override("separation", roundi(2 * e))
	var haut: Label = _texte(libelle.to_upper(), "TexteSecondaire")
	haut.autowrap_mode = TextServer.AUTOWRAP_OFF
	haut.add_theme_font_size_override("font_size", roundi(12 * e))
	boite.add_child(haut)
	var bas: Label = _texte(valeur if not valeur.strip_edges().is_empty() else "—", "")
	bas.autowrap_mode = TextServer.AUTOWRAP_OFF
	bas.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bas.add_theme_font_override("font", FabriqueTheme.police(600))
	bas.add_theme_font_size_override("font_size", roundi(19 * e))
	boite.add_child(bas)
	return boite


func _case_fixe(libelle: String, valeur: String, e: float) -> PanelContainer:
	var panneau := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Config.palette().surface_2
	style.set_corner_radius_all(roundi(12 * e))
	style.set_content_margin_all(roundi(12 * e))
	panneau.add_theme_stylebox_override("panel", style)
	panneau.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panneau.custom_minimum_size.y = 74 * e
	panneau.add_child(_case(libelle, valeur, e))
	return panneau


## « libellé ........ valeur » ; une valeur vide s'affiche « — ».
func _ligne_info(libelle: String, valeur: String, e: float) -> HBoxContainer:
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(18 * e))
	var gauche: Label = _texte(libelle, "TexteSecondaire")
	gauche.autowrap_mode = TextServer.AUTOWRAP_OFF
	gauche.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	gauche.add_theme_font_size_override("font_size", roundi(15 * e))
	ligne.add_child(gauche)
	var droite: Label = _texte(valeur if not valeur.strip_edges().is_empty() else "—", "")
	droite.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	droite.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	droite.add_theme_font_size_override("font_size", roundi(15 * e))
	ligne.add_child(droite)
	return ligne


func _separateur(p: Palette) -> ColorRect:
	var filet := ColorRect.new()
	filet.color = p.bordure
	filet.custom_minimum_size.y = 1
	filet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return filet


# --- À propos (description) ---

func _a_propos(parent: VBoxContainer, e: float) -> void:
	parent.add_child(_titre_bloc(tr("À propos"), e))
	var resume: String = String(_fiche["resume"])
	var texte: Label = _texte(resume if not resume.is_empty() else tr("Aucune description pour l'instant. Options › Modifier la description pour en écrire une."),
		"" if not resume.is_empty() else "TexteSecondaire")
	texte.custom_minimum_size = Vector2(320, 0) * e
	texte.add_theme_color_override("font_color", Color(Config.palette().texte, 0.85))
	texte.set_meta("cle", "description_texte_lu")
	parent.add_child(texte)


func _modifier_description() -> void:
	var e: float = echelle()
	var texte: Control = _chercher_cle(_colonne, "description_texte_lu")
	if texte == null:
		return
	var parent: Node = texte.get_parent()
	var rang: int = texte.get_index()
	texte.hide()
	_edition = TextEdit.new()
	_edition.text = String(_fiche["resume"])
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
	_remplir_options()
	_pauser_video(true)
	_defilement.hide()
	_options.show()
	focaliser.call_deferred("opt_coeur" if _bouton_coeur != null else "opt_jaquette")


func _fermer_options(cle_focus: String) -> void:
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

	_bouton_coeur = null
	if not Lanceur.profils(_console).is_empty():
		var lancement: HFlowContainer = _groupe_options(tr("Lancement"), e)
		_bouton_coeur = bouton(_nom_emulateur(), "opt_coeur", "consoles", _coeur_suivant)
		_bouton_coeur.disabled = Lanceur.profils(_console).size() <= 1
		lancement.add_child(_bouton_coeur)
		lancement.add_child(bouton(tr("Choisir l'exécutable…"), "opt_executable", "dossier", _apres_options.bind(_choisir_executable)))

	var medias: HFlowContainer = _groupe_options(tr("Jaquette et médias"), e)
	var a_jaquette: bool = not String(_fiche["medias"].get("jaquette", "")).is_empty()
	medias.add_child(bouton(tr("Changer la jaquette…") if a_jaquette else tr("Ajouter une jaquette…"), "opt_jaquette", "dossier", _apres_options.bind(_choisir_jaquette)))
	medias.add_child(bouton(tr("Ajouter des images…"), "opt_images", "dossier", _apres_options.bind(_choisir_images)))
	if String(_fiche["medias"].get("video", "")).is_empty():
		medias.add_child(bouton(tr("Ajouter une vidéo…"), "opt_video", "dossier", _apres_options.bind(_choisir_video)))
	else:
		medias.add_child(bouton(tr("Remplacer la vidéo…"), "opt_video", "dossier", _apres_options.bind(_choisir_video)))
		medias.add_child(bouton(tr("Retirer la vidéo"), "opt_retirer_video", "fermer", _apres_options.bind(Scraper.retirer_video.bind(_fiche["id"]))))

	var infos: HFlowContainer = _groupe_options(tr("Informations"), e)
	infos.add_child(bouton(tr("Modifier la description"), "opt_description", "", _apres_options.bind(_modifier_description, "description_texte")))
	infos.add_child(bouton(tr("Chercher sur ScreenScraper"), "opt_ss", "rechercher", _apres_options.bind(_identifier_ss)))
	infos.add_child(bouton(tr("Choisir dans une liste…"), "opt_ss_liste", "liste", _apres_options.bind(_rechercher_ss)))

	var fin := HBoxContainer.new()
	fin.add_child(bouton(tr("Fermer"), "opt_fermer", "fermer", _fermer_options.bind("options")))
	_contenu_options.add_child(fin)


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

func _identifier_ss() -> void:
	_choix_ss.clear()
	var erreur: String = Scraper.ss_identifier(_fiche["id"])
	_message.text = erreur if not erreur.is_empty() else tr("Recherche sur ScreenScraper…")


func _rechercher_ss() -> void:
	var erreur: String = Scraper.ss_rechercher(_fiche["id"], _fiche["titre"])
	_message.text = erreur if not erreur.is_empty() else tr("Recherche de « %s »…") % _fiche["titre"]


func _sur_ss_traite(id: String, erreur: String) -> void:
	if id != _fiche.get("id", ""):
		return
	_reconstruire(_cle_focus_actuelle())
	if erreur.is_empty():
		_message.text = tr("Infos et médias récupérés sur ScreenScraper.")
	elif bool(_fiche.get("ss_introuvable", false)):
		# Pas reconnu par son fichier : on propose les jeux au titre proche.
		_message.text = erreur
		Scraper.ss_rechercher(id, _fiche["titre"])
	else:
		_message.text = erreur


func _sur_ss_recherche(id: String, resultats: Array, erreur: String) -> void:
	if id != _fiche.get("id", ""):
		return
	_choix_ss = resultats
	var texte: String = erreur
	if erreur.is_empty():
		texte = tr("Choisissez le bon jeu :") if not resultats.is_empty() else tr("Aucun jeu trouvé pour « %s ».") % _fiche["titre"]
	_reconstruire(_cle_focus_actuelle() if resultats.is_empty() else "ss_choix_0")
	_message.text = texte


# Propositions de ScreenScraper, juste sous le message, dans l'en-tête.
func _afficher_choix_ss(parent: Control, e: float) -> void:
	if _choix_ss.is_empty():
		return
	var ligne: HFlowContainer = _rangee(e)
	parent.add_child(ligne)
	for i: int in mini(_choix_ss.size(), 12):
		var choix: Dictionary = _choix_ss[i]
		var texte: String = String(choix["titre"]) + ("" if choix["annee"] == null else " (%d)" % int(choix["annee"]))
		ligne.add_child(bouton(texte, "ss_choix_%d" % i, "", _choisir_ss.bind(int(choix["gameid"]))))
	ligne.add_child(bouton(tr("Annuler"), "ss_choix_annuler", "fermer", func() -> void:
		_choix_ss.clear()
		_reconstruire("options")))


func _choisir_ss(gameid: int) -> void:
	_choix_ss.clear()
	var erreur: String = Scraper.ss_identifier(_fiche["id"], gameid)
	_reconstruire("options")
	_message.text = erreur if not erreur.is_empty() else tr("Récupération des infos…")


# --- En images : onglets « Captures & vidéo » et « Boîte & disque » ---

func _construire_galerie() -> void:
	_galerie.clear()
	_en_jeu.clear()
	_boite.clear()
	var medias: Dictionary = _fiche["medias"]
	if not String(medias.get("video", "")).is_empty():
		_en_jeu.append(-1)
	for paire: Array in [["capture", tr("Capture d'écran")], ["titre_ecran", tr("Écran titre")], ["fanart", tr("Illustration")]]:
		var i: int = _ajouter_media(paire[0], paire[1])
		if i >= 0:
			_en_jeu.append(i)
	# Boîte : faces de l'Artbox (jaquette, dos, tranche, disque, manuel), logo, images ajoutées.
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
	for relatif: Variant in medias.get("images", []):
		_boite.append(_galerie.size())
		_galerie.append({"chemin": Config.chemin_donnees(String(relatif)), "legende": tr("Image ajoutée"), "relatif": String(relatif)})


## Ajoute un média du jeu à la galerie s'il existe ; renvoie son index, sinon -1.
func _ajouter_media(cle: String, legende: String) -> int:
	var relatif: String = String(_fiche["medias"].get(cle, ""))
	if relatif.is_empty() or not FileAccess.file_exists(Config.chemin_donnees(relatif)):
		return -1
	_galerie.append({"chemin": Config.chemin_donnees(relatif), "legende": legende, "relatif": ""})
	return _galerie.size() - 1


func _medias(parent: VBoxContainer, e: float) -> void:
	var entete := HBoxContainer.new()
	entete.add_theme_constant_override("separation", roundi(10 * e))
	parent.add_child(entete)
	var titre: Label = _titre_bloc(tr("En images"), e)
	titre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entete.add_child(titre)
	if _en_jeu.is_empty() and _boite.is_empty():
		parent.add_child(_texte(tr("Aucune image pour l'instant : Options › Ajouter des images… ou Chercher sur ScreenScraper."), "TexteSecondaire"))
		return
	var onglet: String = _onglet_medias
	if onglet == "en_jeu" and _en_jeu.is_empty():
		onglet = "boite"
	elif onglet == "boite" and _boite.is_empty():
		onglet = "en_jeu"
	if not _en_jeu.is_empty() and not _boite.is_empty():
		for choix: Array in [["en_jeu", tr("Captures & vidéo")], ["boite", tr("Boîte & disque")]]:
			var puce := Button.new()
			puce.theme_type_variation = "Puce"
			puce.text = choix[1]
			puce.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			puce.toggle_mode = true
			puce.button_pressed = choix[0] == onglet
			puce.focus_mode = Control.FOCUS_ALL
			puce.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			puce.set_meta("cle", "medias_" + choix[0])
			puce.pressed.connect(_choisir_onglet_medias.bind(choix[0]))
			Affichage.focus_au_survol(puce)
			entete.add_child(puce)
	_zone_medias = VBoxContainer.new()
	_zone_medias.add_theme_constant_override("separation", roundi(16 * e))
	parent.add_child(_zone_medias)
	if onglet == "en_jeu":
		_remplir_en_jeu(e)
	else:
		var cartes: Array[Control] = []
		for i: int in _boite:
			cartes.append(_vignette(i))
		grille(_zone_medias, cartes)


func _choisir_onglet_medias(onglet: String) -> void:
	_onglet_medias = onglet
	_reconstruire("medias_" + onglet)


# Grande carte à gauche (la vidéo s'il y en a une), les captures à côté en grille.
# Petit écran : la grande carte, puis les captures deux par deux.
func _remplir_en_jeu(e: float) -> void:
	var ecart: int = roundi(14 * e)
	var autres: Array[int] = _en_jeu.slice(1)
	if Config.format_effectif() != "bureau":
		var grande: Button = _tuile(_en_jeu[0], HAUTEUR_MEDIAS * 0.6 * e)
		grande.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_zone_medias.add_child(grande)
		if not autres.is_empty():
			var petites := GridContainer.new()
			petites.columns = 2
			petites.add_theme_constant_override("h_separation", ecart)
			petites.add_theme_constant_override("v_separation", ecart)
			_zone_medias.add_child(petites)
			for index: int in autres:
				var tuile: Button = _tuile(index, 170 * e)
				tuile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				petites.add_child(tuile)
		return
	var h: float = HAUTEUR_MEDIAS * e
	var rangee := HBoxContainer.new()
	rangee.add_theme_constant_override("separation", ecart)
	_zone_medias.add_child(rangee)
	var grande_carte: Button = _tuile(_en_jeu[0], h)
	grande_carte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grande_carte.size_flags_stretch_ratio = 1.9
	rangee.add_child(grande_carte)
	if autres.is_empty():
		return
	# 1 ou 2 captures : une colonne ; 3 ou plus : deux colonnes.
	var colonnes: int = 1 if autres.size() <= 2 else 2
	var lignes: int = ceili(float(autres.size()) / colonnes)
	var grille_captures := GridContainer.new()
	grille_captures.columns = colonnes
	grille_captures.add_theme_constant_override("h_separation", ecart)
	grille_captures.add_theme_constant_override("v_separation", ecart)
	grille_captures.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grille_captures.size_flags_stretch_ratio = 1.0 if colonnes == 1 else 1.4
	rangee.add_child(grille_captures)
	var hauteur_case: float = (h - ecart * (lignes - 1)) / lignes
	for index: int in autres:
		var tuile: Button = _tuile(index, hauteur_case)
		tuile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grille_captures.add_child(tuile)


func _tuile(index: int, hauteur: float) -> Button:
	var e: float = echelle()
	var p: Palette = Config.palette()
	var video: bool = index < 0
	var carte := Button.new()
	carte.theme_type_variation = "Carte"
	carte.focus_mode = Control.FOCUS_ALL
	carte.custom_minimum_size = Vector2(160 * e, hauteur)
	carte.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	carte.set_meta("cle", "media_video" if video else "image_%d" % index)
	var legende: String = tr("Vidéo") if video else String(_galerie[index]["legende"])
	carte.tooltip_text = legende

	var duree: Label = null
	if video:
		duree = _contenu_video(carte)
	else:
		var image := TextureRect.new()
		image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		carte.add_child(image)
		Scraper.texture_fichier(_galerie[index]["chemin"], 1280, func(tex: Texture2D) -> void:
			if tex != null and is_instance_valid(image):
				image.texture = tex)

	var voile: TextureRect = _degrade(PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.72)]), PackedFloat32Array([0.5, 1.0]), Vector2(0, 1))
	voile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	carte.add_child(voile)

	if video:
		# Pastille « lecture » : un appui ouvre la vidéo en grand, avec le son.
		var centre := CenterContainer.new()
		centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		carte.add_child(centre)
		var rond := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Color(p.accent, 0.92)
		style.set_corner_radius_all(roundi(48 * e))
		style.set_content_margin_all(roundi(24 * e))
		style.anti_aliasing = true
		rond.add_theme_stylebox_override("panel", style)
		centre.add_child(rond)
		var lecture := TextureRect.new()
		lecture.texture = load("res://icones/jouer.svg")
		lecture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lecture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lecture.custom_minimum_size = Vector2(30, 30) * e
		lecture.modulate = p.texte_sur_accent
		rond.add_child(lecture)

	var marge := MarginContainer.new()
	marge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for cote: String in ["left", "right", "top", "bottom"]:
		marge.add_theme_constant_override("margin_" + cote, roundi(18 * e))
	carte.add_child(marge)
	var bas := VBoxContainer.new()
	bas.alignment = BoxContainer.ALIGNMENT_END
	marge.add_child(bas)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(12 * e))
	bas.add_child(ligne)
	var nom: Label = _texte(legende, "Gras")
	nom.autowrap_mode = TextServer.AUTOWRAP_OFF
	nom.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nom.add_theme_color_override("font_color", Color.WHITE)
	_ombre(nom)
	ligne.add_child(nom)
	if duree != null:
		ligne.add_child(duree.get_parent())
	var plein := TextureRect.new()
	plein.texture = load("res://icones/plein_ecran.svg")
	plein.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plein.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	plein.custom_minimum_size = Vector2(24, 24) * e
	plein.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ligne.add_child(plein)

	Affichage.ignorer_souris(carte)
	carte.mouse_filter = Control.MOUSE_FILTER_STOP
	Affichage.animer_focus(carte, 1.02)
	if video:
		carte.pressed.connect(_regarder_video)
	else:
		carte.pressed.connect(_ouvrir_image.bind(index))
	return carte


# Vidéo lue en boucle et sans le son dans la tuile, comme une vitrine de musée.
# Renvoie l'étiquette de durée (dans sa pastille), remplie une fois la vidéo ouverte.
# La carte vidéo montre une image tirée du clip ; la lecture (avec le son) se
# lance à la demande, dans le lecteur intégré en grand.
# Renvoie l'étiquette de durée (dans sa pastille), remplie une fois le clip ouvert.
func _contenu_video(carte: Button) -> Label:
	var e: float = echelle()
	var chemin: String = Config.chemin_donnees(String(_fiche["medias"].get("video", "")))
	var pastille := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.6)
	style.set_corner_radius_all(roundi(6 * e))
	style.content_margin_left = roundi(8 * e)
	style.content_margin_right = roundi(8 * e)
	style.content_margin_top = roundi(3 * e)
	style.content_margin_bottom = roundi(3 * e)
	pastille.add_theme_stylebox_override("panel", style)
	pastille.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pastille.hide()
	var duree: Label = _texte("", "")
	duree.autowrap_mode = TextServer.AUTOWRAP_OFF
	duree.add_theme_font_size_override("font_size", roundi(15 * e))
	duree.add_theme_color_override("font_color", Color.WHITE)
	pastille.add_child(duree)

	# Affiche de repli (capture), visible tant que l'image du clip n'est pas prête.
	var affiche := TextureRect.new()
	affiche.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	affiche.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	affiche.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	carte.add_child(affiche)
	var capture: String = String(_fiche["medias"].get("capture", ""))
	if not capture.is_empty():
		Scraper.texture(capture, func(tex: Texture2D) -> void:
			if tex != null and is_instance_valid(affiche):
				affiche.texture = tex)
	if not FileAccess.file_exists(chemin) or chemin.get_extension().to_lower() != "ogv":
		# Pas lisible ici : l'appui ouvre le lecteur du système.
		affiche.modulate = Color(1, 1, 1, 0.55)
		return duree

	var cadre := AspectRatioContainer.new()
	cadre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cadre.stretch_mode = AspectRatioContainer.STRETCH_COVER
	cadre.ratio = 4.0 / 3.0
	cadre.modulate.a = 0.0
	carte.add_child(cadre)
	_video = VideoStreamPlayer.new()
	_video.expand = true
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


func _vignette(i: int) -> Control:
	var e: float = echelle()
	var carte := Button.new()
	carte.theme_type_variation = "Carte"
	carte.focus_mode = Control.FOCUS_ALL
	carte.set_meta("cle", "image_%d" % i)
	carte.tooltip_text = _galerie[i]["legende"]
	carte.custom_minimum_size = Vector2(HAUTEUR_VIGNETTE * 0.75 + 16, HAUTEUR_VIGNETTE + 48) * e
	var colonne := VBoxContainer.new()
	colonne.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(8 * e))
	colonne.add_theme_constant_override("separation", roundi(6 * e))
	carte.add_child(colonne)
	var image := TextureRect.new()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2(0, HAUTEUR_VIGNETTE * e)
	colonne.add_child(image)
	var legende: Label = _texte(_galerie[i]["legende"], "TexteSecondaire")
	legende.autowrap_mode = TextServer.AUTOWRAP_OFF
	legende.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	legende.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	colonne.add_child(legende)
	Scraper.texture_fichier(_galerie[i]["chemin"], roundi(HAUTEUR_VIGNETTE * 2), func(tex: Texture2D) -> void:
		if tex == null or not is_instance_valid(carte):
			return
		image.texture = tex
		# La vignette prend la forme de l'image.
		carte.custom_minimum_size.x = maxf(HAUTEUR_VIGNETTE * e * tex.get_width() / tex.get_height(), 110 * e) + 16 * e
	)
	Affichage.ignorer_souris(colonne)
	Affichage.animer_focus(carte)
	Affichage.focus_au_survol(carte)
	carte.pressed.connect(_ouvrir_image.bind(i))
	return carte


# --- Visionneuse ---

func _creer_visionneuse() -> void:
	var e: float = echelle()
	_visionneuse = Control.new()
	_visionneuse.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_visionneuse.hide()
	add_child(_visionneuse)
	var fond := ColorRect.new()
	fond.color = Color(0, 0, 0, 0.94)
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
