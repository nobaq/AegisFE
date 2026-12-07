extends Page
## Fiche d'un jeu. En tête : jaquette, titre, infos et les actions de tous les
## jours (Jouer, Favori, Statut, Options, Retour). Dessous : description,
## galerie d'images puis vidéo. Les réglages plus rares (émulateur, exécutable,
## médias, ScreenScraper, description) sont regroupés dans le menu Options.
# Paramètres : {"id": identifiant du jeu}.

const HAUTEUR_JAQUETTE: float = 300.0
## Hauteur libre en haut de page, où l'illustration se voit sans rien devant.
const HAUTEUR_VITRINE: float = 230.0
const LARGEUR_DETAILS: float = 430.0
const HAUTEUR_VIGNETTE: float = 190.0
const HAUTEUR_VIDEO: float = 380.0
const STATUTS: Array[String] = ["jamais", "en-cours", "termine"]
const FILTRES_IMAGES: PackedStringArray = ["*.png, *.jpg, *.jpeg, *.webp, *.bmp ; Images"]
const FILTRES_VIDEOS: PackedStringArray = ["*.ogv, *.mp4, *.mkv, *.webm, *.avi, *.mov ; Vidéos"]

var _fiche: Dictionary = {}
var _console: String = ""
var _colonne: VBoxContainer
var _defilement: Control
var _jaquette: PanelContainer
var _bouton_jouer: Button
var _bouton_favori: Button
var _bouton_statut: Button
var _message: Label
var _valeur_emulateur: Label
var _actions_haut: Control
## Colonne de droite : description, images, vidéo.
var _contenu: VBoxContainer
# Grand fond illustré (fanart, sinon capture, sinon jaquette), fondu dans la page.
var _fond: Control
var _image_fond: TextureRect
var _voile_fond: TextureRect
var _edition: TextEdit
var _galerie: Array[Dictionary] = []
## Jeux proposés par ScreenScraper pour le choix manuel : [{gameid, titre, annee}].
var _choix_ss: Array = []

# Vidéo sous la galerie.
var _video: VideoStreamPlayer
var _cadre_video: AspectRatioContainer
var _bouton_pause: Button
var _bouton_son: Button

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
	_creer_fond()
	_construire()
	_creer_options()
	_creer_visionneuse()
	get_viewport().gui_focus_changed.connect(_sur_focus)


# Le défilement ne suit le focus que jusqu'aux boutons : sur eux, on remonte tout
# en haut pour revoir l'illustration et le titre.
func _sur_focus(focus: Control) -> void:
	if is_instance_valid(_actions_haut) and _actions_haut.is_ancestor_of(focus):
		_remonter.call_deferred()


func _remonter() -> void:
	var defilement: ScrollContainer = _defilement as ScrollContainer
	if defilement != null and defilement.scroll_vertical > 0:
		create_tween().tween_property(defilement, "scroll_vertical", 0, 0.18)


# --- Grand fond illustré ---

func _creer_fond() -> void:
	var p: Palette = Config.palette()
	_fond = Control.new()
	_fond.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fond.clip_contents = true
	_fond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fond)
	move_child(_fond, 0)
	_image_fond = TextureRect.new()
	_image_fond.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image_fond.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_image_fond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fond.add_child(_image_fond)
	# Voile : l'image se fond peu à peu dans la couleur de la page.
	var degrade := Gradient.new()
	degrade.offsets = PackedFloat32Array([0.0, 0.4, 0.75, 1.0])
	degrade.colors = PackedColorArray([Color(p.fond, 0.1), Color(p.fond, 0.45), Color(p.fond, 0.88), Color(p.fond, 1.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = degrade
	texture.fill_from = Vector2(0, 0)
	texture.fill_to = Vector2(0, 1)
	texture.width = 4
	texture.height = 256
	_voile_fond = TextureRect.new()
	_voile_fond.texture = texture
	_voile_fond.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_voile_fond.stretch_mode = TextureRect.STRETCH_SCALE
	_voile_fond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fond.add_child(_voile_fond)
	_fond.resized.connect(_placer_fond)
	# Léger effet de profondeur : l'illustration défile moins vite que la page.
	(_defilement as ScrollContainer).get_v_scroll_bar().value_changed.connect(func(valeur: float) -> void:
		_image_fond.position.y = -valeur * 0.35
		_voile_fond.position.y = -valeur * 0.35)


func _placer_fond() -> void:
	var hauteur: float = maxf(_fond.size.y * 0.92, 640 * echelle())
	_image_fond.size = Vector2(_fond.size.x, hauteur)
	_voile_fond.size = Vector2(_fond.size.x, hauteur + 2)


# Illustration (fanart), sinon capture d'écran, sinon jaquette (plus discrète).
func _charger_fond() -> void:
	var medias: Dictionary = _fiche["medias"]
	for cle: String in ["fanart", "capture", "jaquette"]:
		var relatif: String = String(medias.get(cle, ""))
		if relatif.is_empty() or not FileAccess.file_exists(Config.chemin_donnees(relatif)):
			continue
		var opacite: float = 0.35 if cle == "jaquette" else 1.0
		Scraper.texture(relatif, func(tex: Texture2D) -> void:
			if is_instance_valid(_image_fond) and tex != null:
				_image_fond.texture = tex
				_image_fond.modulate.a = opacite)
		return
	# Rien à montrer : un halo à la couleur de la console.
	var degrade := Gradient.new()
	degrade.colors = PackedColorArray([Plateformes.couleur(_console).darkened(0.45), Color(Plateformes.couleur(_console), 0.0)])
	var halo := GradientTexture2D.new()
	halo.gradient = degrade
	halo.fill = GradientTexture2D.FILL_RADIAL
	halo.fill_from = Vector2(0.3, 0.0)
	halo.fill_to = Vector2(1.0, 1.0)
	_image_fond.texture = halo
	_image_fond.modulate.a = 1.0


func _construire() -> void:
	vider(_colonne)
	_edition = null
	var e: float = echelle()
	_charger_fond()
	_en_tete(e)
	# Dessous : Détails à gauche, Description, images et vidéo à droite
	# (l'une sous l'autre sur les écrans étroits).
	var large: bool = Config.format_effectif() == "bureau"
	var corps: BoxContainer = HBoxContainer.new() if large else VBoxContainer.new()
	corps.add_theme_constant_override("separation", roundi((56 if large else 30) * e))
	_colonne.add_child(corps)
	var gauche := VBoxContainer.new()
	gauche.add_theme_constant_override("separation", roundi(14 * e))
	gauche.custom_minimum_size.x = (LARGEUR_DETAILS * e) if large else 0.0
	corps.add_child(gauche)
	_details(gauche, e)
	_contenu = VBoxContainer.new()
	_contenu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contenu.add_theme_constant_override("separation", roundi(22 * e))
	corps.add_child(_contenu)
	_description(e)
	_construire_galerie()
	_lecteur_integre(e)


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


# --- En-tête : sur le grand fond illustré, jaquette, titre et actions ---

func _en_tete(e: float) -> void:
	# L'illustration du jeu occupe le haut de la page ; le titre se pose dessus, plus bas.
	var vide := Control.new()
	vide.custom_minimum_size.y = HAUTEUR_VITRINE * e
	_colonne.add_child(vide)

	var corps := HBoxContainer.new()
	corps.add_theme_constant_override("separation", roundi(36 * e))
	_colonne.add_child(corps)

	var ratio: float = Bibliotheque.ratio_jaquette(_fiche)
	_jaquette = Affichage.jaquette(_fiche, _console, Vector2(HAUTEUR_JAQUETTE * ratio, HAUTEUR_JAQUETTE) * e, e, _ajuster_jaquette)
	_jaquette.size_flags_vertical = Control.SIZE_SHRINK_END
	corps.add_child(_jaquette)

	var infos := VBoxContainer.new()
	infos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	infos.size_flags_vertical = Control.SIZE_SHRINK_END
	infos.add_theme_constant_override("separation", roundi(12 * e))
	corps.add_child(infos)

	var nom_console: Label = _texte(Plateformes.nom(_console).to_upper(), "Surtitre")
	nom_console.add_theme_color_override("font_color", Plateformes.couleur(_console).lightened(0.3))
	infos.add_child(nom_console)
	var titre: Label = _texte(_fiche["titre"], "Titre")
	titre.add_theme_font_size_override("font_size", roundi(60 * e))
	_ombre(titre)
	infos.add_child(titre)

	_actions_haut = _actions(e)
	infos.add_child(_actions_haut)
	_message = _texte("", "TexteAccent")
	infos.add_child(_message)
	_afficher_choix_ss(infos, e)
	_verifier_emulateur()


# Le texte reste lisible quelle que soit l'illustration derrière.
func _ombre(label: Label) -> void:
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", roundi(2 * echelle()))
	label.add_theme_constant_override("shadow_outline_size", roundi(10 * echelle()))


# --- Détails (colonne de gauche) ---

func _details(parent: VBoxContainer, e: float) -> void:
	titre_section(parent, tr("Détails"))
	var grille := GridContainer.new()
	grille.columns = 2
	grille.add_theme_constant_override("h_separation", roundi(22 * e))
	grille.add_theme_constant_override("v_separation", roundi(10 * e))
	parent.add_child(grille)
	_detail(grille, tr("Temps de jeu"), Affichage.duree(_fiche["temps_jeu_s"]))
	_detail(grille, tr("Dernière session"), Affichage.date(_fiche["derniere_session"]))
	_detail(grille, tr("Console"), Plateformes.nom(_console))
	_detail(grille, tr("Sortie"), Affichage.annee(_fiche["annee"]))
	_detail(grille, tr("Genre"), String(_fiche["genre"]))
	_detail(grille, tr("Studio"), String(_fiche["studio"]))
	_detail(grille, tr("Joueurs"), Affichage.joueurs(_fiche["joueurs"]))
	_valeur_emulateur = _detail(grille, tr("Émulateur"), _nom_emulateur_court())
	var fichier: Label = _detail(grille, tr("Fichier"), String(_fiche["fichier"]))
	fichier.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY


## Ajoute une ligne « libellé  valeur » ; une valeur vide s'affiche « — ».
func _detail(grille: GridContainer, libelle: String, valeur: String) -> Label:
	var gauche: Label = _texte(libelle, "TexteSecondaire")
	gauche.autowrap_mode = TextServer.AUTOWRAP_OFF
	gauche.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	grille.add_child(gauche)
	var droite: Label = _texte(valeur if not valeur.strip_edges().is_empty() else "—", "")
	droite.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grille.add_child(droite)
	return droite


func _nom_emulateur_court() -> String:
	if Lanceur.profils(_console).is_empty():
		return tr("Aucun émulateur prévu")
	var nom: String = Lanceur.nom_profil(_console, Lanceur.profil_du_jeu(_fiche))
	return tr("%s (par défaut)") % nom if _fiche["coeur"] == null else nom


# La jaquette garde sa hauteur et prend la largeur de l'image.
func _ajuster_jaquette(ratio: float) -> void:
	if is_instance_valid(_jaquette):
		_jaquette.custom_minimum_size.x = HAUTEUR_JAQUETTE * echelle() * ratio


func _actions(e: float) -> Control:
	var ligne: HFlowContainer = _rangee(e)
	_bouton_jouer = bouton(tr("Jouer"), "jouer", "jouer", _jouer)
	_bouton_jouer.theme_type_variation = "BoutonAccent"
	ligne.add_child(_bouton_jouer)
	_bouton_favori = bouton("", "favori", "favoris", _basculer_favori)
	ligne.add_child(_bouton_favori)
	_actualiser_favori()
	_bouton_statut = bouton("", "statut", "termine", _statut_suivant)
	ligne.add_child(_bouton_statut)
	_actualiser_statut()
	ligne.add_child(bouton(tr("Options"), "options", "parametres", _ouvrir_options))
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
	_bouton_favori.text = tr("Retirer des favoris") if favori else tr("Ajouter aux favoris")
	_bouton_favori.icon = load("res://icones/favori_plein.svg" if favori else "res://icones/favoris.svg")


func _statut_suivant() -> void:
	var i: int = STATUTS.find(String(_fiche["statut"]))
	Bibliotheque.definir_statut(_fiche["id"], STATUTS[(i + 1) % STATUTS.size()])
	_actualiser_statut()


func _actualiser_statut() -> void:
	_bouton_statut.text = tr("Statut : %s") % Affichage.statut(_fiche["statut"])


func _actualiser_technique() -> void:
	if is_instance_valid(_valeur_emulateur):
		_valeur_emulateur.text = _nom_emulateur_court()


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


# --- Description ---

func _description(e: float) -> void:
	titre_section(_contenu, tr("Description"))
	var resume: String = String(_fiche["resume"])
	var texte: Label = _texte(resume if not resume.is_empty() else tr("Aucune description pour l'instant. Options › Modifier la description pour en écrire une."),
		"" if not resume.is_empty() else "TexteSecondaire")
	texte.custom_minimum_size = Vector2(320, 0) * e
	texte.set_meta("cle", "description_texte_lu")
	_contenu.add_child(texte)


func _modifier_description() -> void:
	var e: float = echelle()
	var texte: Control = _chercher_cle(_contenu, "description_texte_lu")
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


# --- Galerie : Artbox (face, dos, tranche, disque, manuel), ScreenScraper, images ajoutées ---

func _construire_galerie() -> void:
	_galerie.clear()
	for annexe: Dictionary in Scraper.annexes_artbox(_fiche):
		_galerie.append({"chemin": annexe["chemin"], "legende": annexe["legende"], "relatif": ""})
	for paire: Array in [["capture", tr("Capture d'écran")], ["fanart", tr("Illustration")], ["logo", tr("Logo")]]:
		var media: String = String(_fiche["medias"].get(paire[0], ""))
		if not media.is_empty() and FileAccess.file_exists(Config.chemin_donnees(media)):
			_galerie.append({"chemin": Config.chemin_donnees(media), "legende": paire[1], "relatif": ""})
	for relatif: Variant in _fiche["medias"].get("images", []):
		_galerie.append({"chemin": Config.chemin_donnees(String(relatif)), "legende": tr("Image ajoutée"), "relatif": String(relatif)})
	if _galerie.is_empty():
		return
	var vignettes: Array[Control] = []
	for i: int in _galerie.size():
		vignettes.append(_vignette(i))
	etagere(_contenu, tr("Images (%d)") % _galerie.size(), vignettes)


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


# --- Vidéo sous la galerie ---
# Lue en boucle et sans le son, comme une vitrine de musée ; le son et le plein
# écran restent à un bouton.

func _lecteur_integre(e: float) -> void:
	_video = null
	var relatif: String = String(_fiche["medias"].get("video", ""))
	if relatif.is_empty():
		return
	var chemin: String = Config.chemin_donnees(relatif)
	titre_section(_contenu, tr("Vidéo"))
	if not FileAccess.file_exists(chemin):
		_contenu.add_child(_texte(tr("Vidéo introuvable : %s") % chemin, "TexteSecondaire"))
		return
	if chemin.get_extension().to_lower() != "ogv":
		_contenu.add_child(_texte(tr("Cette vidéo est au format .%s : convertissez-la dans Paramètres › Médias pour la lire ici.") % chemin.get_extension(), "TexteSecondaire"))
		var ligne := HBoxContainer.new()
		_contenu.add_child(ligne)
		ligne.add_child(bouton(tr("Ouvrir dans le lecteur du système"), "video_externe", "jouer", OS.shell_open.bind(chemin)))
		return

	var cadre := PanelContainer.new()
	cadre.theme_type_variation = "Encadre"
	cadre.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_contenu.add_child(cadre)
	_cadre_video = AspectRatioContainer.new()
	_cadre_video.ratio = 4.0 / 3.0
	_cadre_video.custom_minimum_size = Vector2(HAUTEUR_VIDEO * 4.0 / 3.0, HAUTEUR_VIDEO) * e
	cadre.add_child(_cadre_video)
	_video = VideoStreamPlayer.new()
	_video.expand = true
	var flux := VideoStreamTheora.new()
	flux.file = chemin
	_video.stream = flux
	_video.volume_db = -80.0
	_video.finished.connect(func() -> void: _video.play())
	_cadre_video.add_child(_video)

	var commandes: HFlowContainer = _rangee(e)
	_contenu.add_child(commandes)
	_bouton_pause = bouton(tr("Pause"), "video_pause", "", _basculer_pause)
	_bouton_son = bouton(tr("Activer le son"), "video_son", "", _basculer_son)
	commandes.add_child(_bouton_pause)
	commandes.add_child(_bouton_son)
	commandes.add_child(bouton(tr("Plein écran"), "video_plein", "jouer", func() -> void:
		_video.paused = true
		_actualiser_commandes()
		_regarder_video()))
	_video.play()
	_ajuster_format_video.call_deferred()


# La forme réelle n'est connue qu'une fois les premières images décodées.
func _ajuster_format_video() -> void:
	for i: int in 30:
		await get_tree().process_frame
		if not is_instance_valid(_video):
			return
		var texture: Texture2D = _video.get_video_texture()
		if texture != null and texture.get_height() > 0:
			var ratio: float = float(texture.get_width()) / texture.get_height()
			_cadre_video.ratio = ratio
			_cadre_video.custom_minimum_size.x = HAUTEUR_VIDEO * echelle() * ratio
			return


func _basculer_pause() -> void:
	_video.paused = not _video.paused
	_actualiser_commandes()


func _basculer_son() -> void:
	_video.volume_db = 0.0 if _video.volume_db < -40.0 else -80.0
	_actualiser_commandes()


func _actualiser_commandes() -> void:
	_bouton_pause.text = tr("Lecture") if _video.paused else tr("Pause")
	_bouton_son.text = tr("Couper le son") if _video.volume_db > -40.0 else tr("Activer le son")


# Menu ouvert : la vidéo de la page s'arrête, puis reprend (sauf si l'utilisateur l'avait mise en pause).
func _pauser_video(pause: bool) -> void:
	if not is_instance_valid(_video):
		return
	if pause:
		_video.set_meta("pause_utilisateur", _video.paused)
		_video.paused = true
	else:
		_video.paused = bool(_video.get_meta("pause_utilisateur", false))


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
	focaliser.call_deferred("video_plein" if video else "image_%d" % _index_vue)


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
