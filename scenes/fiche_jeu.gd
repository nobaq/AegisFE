extends Page
## Fiche d'un jeu : jaquette, informations, actions (jouer, favori, émulateur,
## statut), description, médias (jaquette, images, vidéo) et galerie.
# Paramètres : {"id": identifiant du jeu}.

const HAUTEUR_JAQUETTE: float = 430.0
const HAUTEUR_VIGNETTE: float = 190.0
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
var _bouton_coeur: Button
var _bouton_statut: Button
var _message: Label
var _message_medias: Label
var _edition: TextEdit
var _galerie: Array[Dictionary] = []
## Jeux proposés par ScreenScraper pour le choix manuel : [{gameid, titre, annee}].
var _choix_ss: Array = []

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
	_creer_visionneuse()


func _construire() -> void:
	vider(_colonne)
	_edition = null
	var e: float = echelle()

	var corps := HBoxContainer.new()
	corps.add_theme_constant_override("separation", roundi(44 * e))
	_colonne.add_child(corps)

	var ratio: float = Bibliotheque.ratio_jaquette(_fiche)
	_jaquette = Affichage.jaquette(_fiche, _console, Vector2(HAUTEUR_JAQUETTE * ratio, HAUTEUR_JAQUETTE) * e, e, _ajuster_jaquette)
	_jaquette.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	corps.add_child(_jaquette)

	var infos := VBoxContainer.new()
	infos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	infos.add_theme_constant_override("separation", roundi(14 * e))
	corps.add_child(infos)

	var nom_console := Label.new()
	nom_console.theme_type_variation = "Surtitre"
	nom_console.text = Plateformes.nom(_console).to_upper()
	nom_console.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	nom_console.add_theme_color_override("font_color", Plateformes.couleur(_console).lightened(0.2))
	infos.add_child(nom_console)

	var titre := Label.new()
	titre.theme_type_variation = "Titre"
	titre.text = _fiche["titre"]
	titre.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	titre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	infos.add_child(titre)

	var details: PackedStringArray = []
	for morceau: String in [Affichage.annee(_fiche["annee"]), _fiche["studio"], _fiche["genre"], Affichage.joueurs(_fiche["joueurs"])]:
		if not morceau.is_empty() and morceau != "—":
			details.append(morceau)
	if not details.is_empty():
		var ligne_details := Label.new()
		ligne_details.theme_type_variation = "TexteSecondaire"
		ligne_details.text = " · ".join(details)
		ligne_details.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		infos.add_child(ligne_details)

	infos.add_child(_actions(e))

	_message = Label.new()
	_message.theme_type_variation = "TexteAccent"
	_message.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	infos.add_child(_message)
	_verifier_emulateur()

	statistiques(infos, [
		["recents", tr("Temps de jeu"), Affichage.duree(_fiche["temps_jeu_s"]), ""],
		["accueil", tr("Dernière session"), Affichage.date(_fiche["derniere_session"]), ""],
	])

	var fichier := Label.new()
	fichier.theme_type_variation = "TexteSecondaire"
	fichier.text = tr("Fichier : %s") % _fiche["fichier"]
	fichier.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	fichier.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	infos.add_child(fichier)

	_description(e)
	_medias(e)
	_construire_galerie()
	_lecteur_integre(e)


# --- Vidéo sous la galerie ---
# Lue en boucle et sans le son, comme une vitrine de musée ; le son et le plein
# écran restent à un bouton.

const HAUTEUR_VIDEO: float = 380.0

var _video: VideoStreamPlayer
var _cadre_video: AspectRatioContainer
var _bouton_pause: Button
var _bouton_son: Button


func _lecteur_integre(e: float) -> void:
	_video = null
	var relatif: String = String(_fiche["medias"].get("video", ""))
	if relatif.is_empty():
		return
	var chemin: String = Config.chemin_donnees(relatif)
	titre_section(_colonne, tr("Vidéo"))
	if not FileAccess.file_exists(chemin):
		_colonne.add_child(_ligne_texte(tr("Vidéo introuvable : %s") % chemin))
		return
	if chemin.get_extension().to_lower() != "ogv":
		_colonne.add_child(_ligne_texte(tr("Cette vidéo est au format .%s : convertissez-la dans Paramètres › Médias pour la lire ici.") % chemin.get_extension()))
		var ligne := HBoxContainer.new()
		_colonne.add_child(ligne)
		ligne.add_child(bouton(tr("Ouvrir dans le lecteur du système"), "video_externe", "jouer", OS.shell_open.bind(chemin)))
		return

	var cadre := PanelContainer.new()
	cadre.theme_type_variation = "Encadre"
	cadre.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_colonne.add_child(cadre)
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

	var commandes := HFlowContainer.new()
	commandes.add_theme_constant_override("h_separation", roundi(12 * e))
	commandes.add_theme_constant_override("v_separation", roundi(12 * e))
	_colonne.add_child(commandes)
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


func _ligne_texte(texte: String) -> Label:
	var l := Label.new()
	l.theme_type_variation = "TexteSecondaire"
	l.text = texte
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


# La jaquette garde sa hauteur et prend la largeur de l'image.
func _ajuster_jaquette(ratio: float) -> void:
	if is_instance_valid(_jaquette):
		_jaquette.custom_minimum_size.x = HAUTEUR_JAQUETTE * echelle() * ratio


# --- Actions principales ---

func _actions(e: float) -> Control:
	var ligne := HFlowContainer.new()
	ligne.add_theme_constant_override("h_separation", roundi(12 * e))
	ligne.add_theme_constant_override("v_separation", roundi(12 * e))

	_bouton_jouer = bouton(tr("Jouer"), "jouer", "jouer", _jouer)
	_bouton_jouer.theme_type_variation = "BoutonAccent"
	ligne.add_child(_bouton_jouer)

	_bouton_favori = bouton("", "favori", "favoris", _basculer_favori)
	ligne.add_child(_bouton_favori)
	_actualiser_favori()

	_bouton_coeur = bouton("", "coeur", "consoles", _coeur_suivant)
	ligne.add_child(_bouton_coeur)
	_actualiser_coeur()

	if not Lanceur.profils(_console).is_empty():
		ligne.add_child(bouton(tr("Choisir l'exécutable…"), "executable", "dossier", _choisir_executable))

	_bouton_statut = bouton("", "statut", "termine", _statut_suivant)
	ligne.add_child(_bouton_statut)
	_actualiser_statut()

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


# Le choix tourne entre « par défaut » puis chaque profil de la console.
func _coeur_suivant() -> void:
	var choix: Array[String] = [""]
	choix.append_array(Array(Lanceur.profils(_console)))
	var actuel: String = "" if _fiche["coeur"] == null else String(_fiche["coeur"])
	var i: int = maxi(choix.find(actuel), 0)
	Bibliotheque.definir_coeur(_fiche["id"], choix[(i + 1) % choix.size()])
	_actualiser_coeur()
	_verifier_emulateur()


func _actualiser_coeur() -> void:
	var profils: PackedStringArray = Lanceur.profils(_console)
	_bouton_coeur.disabled = profils.size() <= 1
	if profils.is_empty():
		_bouton_coeur.text = tr("Aucun émulateur prévu")
		return
	var nom: String = Lanceur.nom_profil(_console, Lanceur.profil_du_jeu(_fiche))
	if _fiche["coeur"] == null:
		_bouton_coeur.text = tr("Émulateur : %s (par défaut)") % nom
	else:
		_bouton_coeur.text = tr("Émulateur : %s") % nom


func _statut_suivant() -> void:
	var i: int = STATUTS.find(String(_fiche["statut"]))
	Bibliotheque.definir_statut(_fiche["id"], STATUTS[(i + 1) % STATUTS.size()])
	_actualiser_statut()


func _actualiser_statut() -> void:
	_bouton_statut.text = tr("Statut : %s") % Affichage.statut(_fiche["statut"])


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


# Prévient dès l'ouverture de la fiche si le jeu ne pourra pas se lancer.
func _verifier_emulateur() -> void:
	var profil: String = Lanceur.profil_du_jeu(_fiche)
	if profil.is_empty():
		_message.text = tr("Aucun émulateur n'est prévu pour cette console.")
	elif Config.mode_demo:
		_message.text = ""
	elif Lanceur.trouver_executable(_console, profil).is_empty():
		_message.text = tr("%s est introuvable : indiquez l'exécutable avec « Choisir l'exécutable… ».") % Lanceur.nom_profil(_console, profil)
	else:
		_message.text = ""


# --- Description ---

func _description(e: float) -> void:
	titre_section(_colonne, tr("Description"))
	var resume: String = String(_fiche["resume"])
	var texte := Label.new()
	texte.text = resume if not resume.is_empty() else tr("Aucune description pour l'instant.")
	if resume.is_empty():
		texte.theme_type_variation = "TexteSecondaire"
	texte.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texte.custom_minimum_size = Vector2(320, 0) * e
	_colonne.add_child(texte)
	var modifier: Button = bouton(tr("Modifier la description"), "description", "", _modifier_description.bind(texte))
	modifier.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_colonne.add_child(modifier)


func _modifier_description(texte: Label) -> void:
	var e: float = echelle()
	var parent: Node = texte.get_parent()
	var rang: int = texte.get_index()
	var modifier: Node = parent.get_child(rang + 1)
	texte.hide()
	modifier.hide()
	_edition = TextEdit.new()
	_edition.text = String(_fiche["resume"])
	_edition.placeholder_text = tr("Écrivez ici la description du jeu…")
	_edition.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_edition.custom_minimum_size = Vector2(0, 220) * e
	_edition.set_meta("cle", "description_texte")
	parent.add_child(_edition)
	parent.move_child(_edition, rang + 2)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(12 * e))
	ligne.add_child(bouton(tr("Enregistrer"), "description_enregistrer", "", _enregistrer_description))
	ligne.add_child(bouton(tr("Annuler"), "description_annuler", "", _annuler_description))
	parent.add_child(ligne)
	parent.move_child(ligne, rang + 3)
	_edition.grab_focus()


func _enregistrer_description() -> void:
	Bibliotheque.definir_resume(_fiche["id"], _edition.text)
	_reconstruire("description")


func _annuler_description() -> void:
	_reconstruire("description")


# --- Médias ---

func _medias(e: float) -> void:
	titre_section(_colonne, tr("Médias"))
	var ligne := HFlowContainer.new()
	ligne.add_theme_constant_override("h_separation", roundi(12 * e))
	ligne.add_theme_constant_override("v_separation", roundi(12 * e))
	_colonne.add_child(ligne)
	var a_jaquette: bool = not String(_fiche["medias"].get("jaquette", "")).is_empty()
	ligne.add_child(bouton(tr("Changer la jaquette…") if a_jaquette else tr("Ajouter une jaquette…"), "media_jaquette", "dossier", _choisir_jaquette))
	ligne.add_child(bouton(tr("Ajouter des images…"), "media_images", "dossier", _choisir_images))
	var video: String = String(_fiche["medias"].get("video", ""))
	if video.is_empty():
		ligne.add_child(bouton(tr("Ajouter une vidéo…"), "media_video", "dossier", _choisir_video))
	else:
		ligne.add_child(bouton(tr("Regarder la vidéo"), "media_regarder", "jouer", _regarder_video))
		ligne.add_child(bouton(tr("Retirer la vidéo"), "media_retirer_video", "fermer", Scraper.retirer_video.bind(_fiche["id"])))
	ligne.add_child(bouton(tr("Chercher sur ScreenScraper"), "ss_identifier", "rechercher", _identifier_ss))
	ligne.add_child(bouton(tr("Choisir dans une liste…"), "ss_liste", "liste", _rechercher_ss))
	_message_medias = Label.new()
	_message_medias.theme_type_variation = "TexteAccent"
	_message_medias.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_message_medias.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_colonne.add_child(_message_medias)
	_afficher_choix_ss(e)


# --- ScreenScraper : identification et choix manuel ---

func _identifier_ss() -> void:
	_choix_ss.clear()
	var erreur: String = Scraper.ss_identifier(_fiche["id"])
	_message_medias.text = erreur if not erreur.is_empty() else tr("Recherche sur ScreenScraper…")


func _rechercher_ss() -> void:
	var erreur: String = Scraper.ss_rechercher(_fiche["id"], _fiche["titre"])
	_message_medias.text = erreur if not erreur.is_empty() else tr("Recherche de « %s »…") % _fiche["titre"]


func _sur_ss_traite(id: String, erreur: String) -> void:
	if id != _fiche.get("id", ""):
		return
	_reconstruire(_cle_focus_actuelle())
	if erreur.is_empty():
		_message_medias.text = tr("Infos et médias récupérés sur ScreenScraper.")
	elif bool(_fiche.get("ss_introuvable", false)):
		# Pas reconnu par son fichier : on propose les jeux au titre proche.
		_message_medias.text = erreur
		Scraper.ss_rechercher(id, _fiche["titre"])
	else:
		_message_medias.text = erreur


func _sur_ss_recherche(id: String, resultats: Array, erreur: String) -> void:
	if id != _fiche.get("id", ""):
		return
	_choix_ss = resultats
	var texte: String = erreur
	if erreur.is_empty():
		texte = tr("Choisissez le bon jeu :") if not resultats.is_empty() else tr("Aucun jeu trouvé pour « %s ».") % _fiche["titre"]
	_reconstruire(_cle_focus_actuelle() if resultats.is_empty() else "ss_choix_0")
	_message_medias.text = texte


func _afficher_choix_ss(e: float) -> void:
	if _choix_ss.is_empty():
		return
	var ligne := HFlowContainer.new()
	ligne.add_theme_constant_override("h_separation", roundi(12 * e))
	ligne.add_theme_constant_override("v_separation", roundi(12 * e))
	_colonne.add_child(ligne)
	for i: int in mini(_choix_ss.size(), 12):
		var choix: Dictionary = _choix_ss[i]
		var texte: String = String(choix["titre"]) + ("" if choix["annee"] == null else " (%d)" % int(choix["annee"]))
		ligne.add_child(bouton(texte, "ss_choix_%d" % i, "", _choisir_ss.bind(int(choix["gameid"]))))
	ligne.add_child(bouton(tr("Annuler"), "ss_choix_annuler", "fermer", func() -> void:
		_choix_ss.clear()
		_reconstruire("ss_liste")))


func _choisir_ss(gameid: int) -> void:
	_choix_ss.clear()
	var erreur: String = Scraper.ss_identifier(_fiche["id"], gameid)
	_reconstruire("ss_identifier")
	_message_medias.text = erreur if not erreur.is_empty() else tr("Récupération des infos…")


func _choisir_jaquette() -> void:
	choisir_fichier(tr("Jaquette de %s") % _fiche["titre"], Config.dossier_artbox, FILTRES_IMAGES, func(chemin: String) -> void:
		_message_medias.text = tr("Préparation de la jaquette…")
		Scraper.definir_jaquette(_fiche["id"], chemin))


func _choisir_images() -> void:
	choisir_fichiers(tr("Images de %s") % _fiche["titre"], Config.dossier_artbox, FILTRES_IMAGES, func(chemins: PackedStringArray) -> void:
		_message_medias.text = tr("Ajout des images…")
		Scraper.ajouter_images(_fiche["id"], chemins))


func _choisir_video() -> void:
	choisir_fichier(tr("Vidéo de %s") % _fiche["titre"], "", FILTRES_VIDEOS, func(chemin: String) -> void:
		_message_medias.text = tr("Copie de la vidéo…")
		Scraper.definir_video(_fiche["id"], chemin))


func _sur_medias(id: String, erreur: String) -> void:
	if id != _fiche.get("id", ""):
		return
	_reconstruire(_cle_focus_actuelle())
	_message_medias.text = erreur


func _cle_focus_actuelle() -> String:
	var focus: Control = get_viewport().gui_get_focus_owner()
	return String(focus.get_meta("cle", "")) if focus != null and is_ancestor_of(focus) else ""


func _reconstruire(cle: String) -> void:
	_construire()
	focaliser.call_deferred(cle)


# --- Galerie : Artbox (face, dos, tranche, disque, manuel) puis images ajoutées ---

func _construire_galerie() -> void:
	_galerie.clear()
	for annexe: Dictionary in Scraper.annexes_artbox(_fiche):
		_galerie.append({"chemin": annexe["chemin"], "legende": annexe["legende"], "relatif": ""})
	# Médias de ScreenScraper : capture, illustration et logo.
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
	etagere(_colonne, tr("Images (%d)") % _galerie.size(), vignettes)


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
	var legende := Label.new()
	legende.theme_type_variation = "TexteSecondaire"
	legende.text = _galerie[i]["legende"]
	legende.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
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
	_legende = Label.new()
	_legende.theme_type_variation = "TexteSecondaire"
	_legende.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_legende.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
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
	focaliser.call_deferred("media_regarder" if video else "image_%d" % _index_vue)


# Godot ne lit nativement que l'Ogg Theora (.ogv) ; les autres formats
# s'ouvrent dans le lecteur vidéo du système.
func _regarder_video() -> void:
	var chemin: String = Config.chemin_donnees(String(_fiche["medias"].get("video", "")))
	if not FileAccess.file_exists(chemin):
		_message_medias.text = tr("Vidéo introuvable : %s") % chemin
		return
	if chemin.get_extension().to_lower() != "ogv":
		OS.shell_open(chemin)
		_message_medias.text = tr("La vidéo s'ouvre dans votre lecteur habituel (la lecture dans AegisFE accepte le format .ogv).")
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
