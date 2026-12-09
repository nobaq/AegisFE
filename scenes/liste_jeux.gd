extends Page
## Jeux d'une console ou d'une collection, en grille ou en liste, avec filtres et tri.
# Paramètres : {"console": id} ou {"collection": "favoris" | "recents"},
# plus « filtre » et « tri », conservés pour le retour depuis une fiche.

const SCENE_LIGNE: PackedScene = preload("res://composants/ligne_jeu.tscn")
# Les éléments sont créés par lots d'une image à l'autre : une console de
# 500 jeux s'affiche aussitôt au lieu de figer l'interface. En grille, ce ne
# sont que des emplacements vides, remplis à l'approche de l'écran.
const LOT: int = 40
const LOT_EMPLACEMENTS: int = 300
## Marge, en hauteurs d'écran, au-dessus et en dessous de la zone visible :
## cartes remplies d'avance (1) et cartes gardées avant d'être libérées (3).
const AVANCE_REMPLIR: float = 1.0
const AVANCE_LIBERER: float = 3.0

var _defilement: ScrollContainer

const FILTRES: Array = [
	["tous", "Tous"], ["favoris", "Favoris"], ["en-cours", "En cours"],
	["jamais", "Jamais lancés"], ["termine", "Terminés"],
]
const TRIS: Array = [["titre", "A → Z"], ["annee", "Année"], ["recent", "Dernière session"]]

var _titre: String = ""
var _source: Array[Dictionary] = []
var _fiches: Array[Dictionary] = []
var _zone: VBoxContainer
var _conteneur: Container
var _construits: int = 0
var _generation: int = 0


func titre_page() -> String:
	return _titre


func _ready() -> void:
	var colonne: VBoxContainer = creer_colonne()
	_defilement = colonne.get_parent().get_parent() as ScrollContainer
	# Différé : le défilement ne replace son contenu qu'après ce signal.
	_defilement.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void: _cartes_visibles.call_deferred())
	_defilement.resized.connect(_cartes_visibles)
	var sous_titre: String = ""
	if parametres.has("console"):
		var id: String = parametres["console"]
		var p: Dictionary = Plateformes.obtenir(id)
		_titre = Plateformes.nom(id)
		_source = Bibliotheque.jeux(id)
		sous_titre = "%s · %s · %s" % [p.get("constructeur", ""), Affichage.annee(p.get("annee")),
			Affichage.nombre(_source.size(), "%d jeu", "%d jeux")]
	else:
		match parametres.get("collection", ""):
			"favoris":
				_titre = tr("Favoris")
				_source = Bibliotheque.favoris()
			"recents":
				_titre = tr("Récemment joués")
				_source = Bibliotheque.recents(200)
			"a_terminer":
				_titre = tr("À terminer")
				_source = Bibliotheque.par_statut("en-cours")
			"introuvables":
				var console_ss: String = parametres.get("console_ss", "")
				_titre = tr("Non trouvés sur ScreenScraper")
				if not console_ss.is_empty():
					_titre += " · " + Plateformes.nom(console_ss)
				_source = Bibliotheque.introuvables(console_ss)
			"perso":
				_titre = String(Bibliotheque.collection(parametres.get("id", "")).get("nom", tr("Collection")))
				_source = Bibliotheque.jeux_collection(parametres.get("id", ""))
		sous_titre = Affichage.nombre(_source.size(), "%d jeu", "%d jeux")

	entete(colonne, _titre, sous_titre)
	if parametres.has("console"):
		_personnalisation(colonne, parametres["console"])
	if parametres.get("collection", "") == "perso":
		_gestion_collection(colonne)
	if parametres.get("collection", "") == "introuvables" and not _source.is_empty():
		message(colonne, tr("Ouvrez un jeu puis Options › Choisir dans une liste… pour indiquer le bon jeu : il sera mémorisé."))
	if _source.is_empty():
		match parametres.get("collection", ""):
			"perso":
				message(colonne, tr("Collection vide : ajoutez des jeux depuis leur fiche, Options › Collections."))
			"introuvables":
				message(colonne, tr("Tous les jeux cherchés ont été reconnus."))
			_:
				message(colonne, tr("Aucun jeu ici pour l'instant."))
		return
	colonne.add_child(_outils())
	_zone = VBoxContainer.new()
	colonne.add_child(_zone)
	_afficher()


## Au retour d'une fiche, l'élément visé peut ne pas encore être créé.
func controle_pour_cle(cle: String) -> Control:
	var trouve: Control = super(cle)
	if trouve != null or cle.is_empty():
		return trouve
	for i: int in range(_construits, _fiches.size()):
		if _fiches[i]["id"] == cle:
			_construire_jusqua(i + 1)
			return super(cle)
	return null


# --- Barre d'outils : affichage, filtre, tri ---

func _outils() -> Control:
	var e: float = echelle()
	var flux := HFlowContainer.new()
	flux.add_theme_constant_override("h_separation", roundi(10 * e))
	flux.add_theme_constant_override("v_separation", roundi(10 * e))

	var affichages: Array = [["grille", tr("Grille"), "grille"], ["liste", tr("Liste"), "liste"]]
	_puces(flux, affichages, Config.affichage, "affichage_", _choisir_affichage)
	flux.add_child(_espace(e))

	var filtres: Array = []
	for f: Array in FILTRES:
		filtres.append([f[0], tr(f[1]), ""])
	_puces(flux, filtres, parametres.get("filtre", "tous"), "filtre_", _choisir_filtre)
	flux.add_child(_espace(e))

	var tris: Array = []
	for t: Array in TRIS:
		tris.append([t[0], tr(t[1]), ""])
	_puces(flux, tris, _tri(), "tri_", _choisir_tri)
	flux.add_child(_espace(e))
	_filtres_avances(flux, e)
	return flux


func _choisir_affichage(valeur: String) -> void:
	Config.definir_affichage(valeur)
	_afficher()


func _choisir_filtre(valeur: String) -> void:
	parametres["filtre"] = valeur
	_afficher()


func _choisir_tri(valeur: String) -> void:
	parametres["tri"] = valeur
	_afficher()


func _puces(parent: Control, options: Array, actuelle: String, prefixe: String, appliquer: Callable) -> void:
	var groupe := ButtonGroup.new()
	for option: Array in options:
		var valeur: String = option[0]
		var b := Button.new()
		b.theme_type_variation = "Puce"
		b.text = option[1]
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		if not String(option[2]).is_empty():
			b.icon = load("res://icones/%s.svg" % option[2])
		b.toggle_mode = true
		b.button_group = groupe
		b.button_pressed = valeur == actuelle
		b.focus_mode = Control.FOCUS_ALL
		b.set_meta("cle", prefixe + valeur)
		b.pressed.connect(func() -> void: appliquer.call(valeur))
		Affichage.focus_au_survol(b)
		parent.add_child(b)


func _espace(e: float) -> Control:
	var espace := Control.new()
	espace.custom_minimum_size = Vector2(18 * e, 0)
	return espace


func _tri() -> String:
	var defaut: String = "recent" if parametres.get("collection", "") == "recents" else "titre"
	return parametres.get("tri", defaut)


# --- Résultats ---

func _afficher() -> void:
	_generation += 1
	vider(_zone)
	_fiches = _filtrer()
	var compte := Label.new()
	compte.theme_type_variation = "TexteSecondaire"
	compte.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	compte.text = Affichage.nombre(_fiches.size(), "%d jeu affiché", "%d jeux affichés")
	_zone.add_child(compte)
	if _fiches.is_empty():
		message(_zone, tr("Aucun jeu ne correspond à ce filtre."))
		return

	if Config.affichage == "liste":
		var liste := VBoxContainer.new()
		liste.add_theme_constant_override("separation", roundi(10 * echelle()))
		_conteneur = liste
	else:
		_conteneur = HFlowContainer.new()
		# Après chaque mise en page (lot ajouté, fenêtre redimensionnée), les cartes bougent.
		_conteneur.sort_children.connect(func() -> void: _cartes_visibles.call_deferred())
	_conteneur.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var marge := MarginContainer.new()
	for cote: String in ["left", "top", "right", "bottom"]:
		marge.add_theme_constant_override("margin_" + cote, roundi(18 * echelle()))
	marge.add_child(_conteneur)
	_zone.add_child(marge)

	_construits = 0
	_construire_jusqua(_lot())
	_continuer(_generation)


func _lot() -> int:
	return LOT if Config.affichage == "liste" else LOT_EMPLACEMENTS


func _continuer(generation: int) -> void:
	while _construits < _fiches.size():
		await get_tree().process_frame
		# Filtre changé ou page quittée entre-temps : ce lot n'a plus lieu d'être.
		if generation != _generation or not is_inside_tree():
			return
		_construire_jusqua(_construits + _lot())


func _construire_jusqua(n: int) -> void:
	var fin: int = mini(n, _fiches.size())
	for i: int in range(_construits, fin):
		_conteneur.add_child(_element(_fiches[i]))
	_construits = maxi(_construits, fin)
	# Les positions ne sont connues qu'après la mise en page.
	_cartes_visibles.call_deferred()


func _element(fiche: Dictionary) -> Control:
	if Config.affichage == "liste":
		var ligne: LigneJeu = SCENE_LIGNE.instantiate()
		ligne.configurer(fiche, parametres.has("collection"))
		ligne.jeu_choisi.connect(_ouvrir)
		return ligne
	var carte: CarteJeu = CARTE_JEU.instantiate()
	carte.preparer(fiche)
	carte.jeu_choisi.connect(_ouvrir)
	return carte


# Remplit les cartes proches de la zone visible, libère celles qui s'en sont
# éloignées : 1 000 jeux ne coûtent que la vingtaine de cartes à l'écran.
func _cartes_visibles() -> void:
	if not is_inside_tree() or not is_instance_valid(_conteneur) or not is_instance_valid(_defilement) or Config.affichage == "liste":
		return
	var vue: Rect2 = _defilement.get_global_rect()
	var hauteur: float = vue.size.y
	var proche: Rect2 = vue.grow_individual(0, hauteur * AVANCE_REMPLIR, 0, hauteur * AVANCE_REMPLIR)
	var garde: Rect2 = vue.grow_individual(0, hauteur * AVANCE_LIBERER, 0, hauteur * AVANCE_LIBERER)
	for enfant: Node in _conteneur.get_children():
		var carte: CarteJeu = enfant as CarteJeu
		if carte == null:
			continue
		var zone: Rect2 = carte.get_global_rect()
		if proche.intersects(zone):
			carte.remplir()
		elif carte.est_remplie() and not garde.intersects(zone):
			carte.liberer()


func _ouvrir(id: String) -> void:
	demander("fiche_jeu", {"id": id})


func _filtrer() -> Array[Dictionary]:
	var filtre: String = parametres.get("filtre", "tous")
	var resultat: Array[Dictionary] = []
	for fiche: Dictionary in _source:
		match filtre:
			"favoris":
				if not fiche["favori"]:
					continue
			"en-cours", "jamais", "termine":
				if fiche["statut"] != filtre:
					continue
		if not _garde_avance(fiche):
			continue
		resultat.append(fiche)
	match _tri():
		"annee":
			resultat.sort_custom(_par_annee)
		"recent":
			resultat.sort_custom(_par_session)
		_:
			resultat.sort_custom(Bibliotheque.trier_par_titre)
	return resultat


# Année inconnue en dernier, puis ordre alphabétique.
func _par_annee(a: Dictionary, b: Dictionary) -> bool:
	var ya: int = a["annee"] if a["annee"] != null else 99999
	var yb: int = b["annee"] if b["annee"] != null else 99999
	if ya != yb:
		return ya < yb
	return Bibliotheque.trier_par_titre(a, b)


# Plus récente d'abord ; jamais lancé en dernier, puis ordre alphabétique.
func _par_session(a: Dictionary, b: Dictionary) -> bool:
	var sa: String = a["derniere_session"] if a["derniere_session"] != null else ""
	var sb: String = b["derniere_session"] if b["derniere_session"] != null else ""
	if sa != sb:
		return sa > sb
	return Bibliotheque.trier_par_titre(a, b)


# --- Collection personnelle : renommer, supprimer ---

var _champ_nom: LineEdit
var _bouton_supprimer: Button


func _gestion_collection(colonne: VBoxContainer) -> void:
	var e: float = echelle()
	var rangee := HFlowContainer.new()
	rangee.add_theme_constant_override("h_separation", roundi(10 * e))
	rangee.add_theme_constant_override("v_separation", roundi(10 * e))
	colonne.add_child(rangee)
	if parametres.get("renommer", false):
		_champ_nom = LineEdit.new()
		_champ_nom.text = _titre
		_champ_nom.max_length = Bibliotheque.NOM_MAX
		_champ_nom.custom_minimum_size = Vector2(320, 0) * e
		_champ_nom.focus_mode = Control.FOCUS_ALL
		_champ_nom.set_meta("cle", "collection_nom")
		_champ_nom.text_submitted.connect(func(_t: String) -> void: _renommer())
		rangee.add_child(_champ_nom)
		rangee.add_child(bouton(tr("Enregistrer"), "collection_enregistrer", "termine", _renommer))
		rangee.add_child(bouton(tr("Annuler"), "collection_annuler", "fermer", _basculer_renommer))
		return
	rangee.add_child(bouton(tr("Renommer"), "collection_renommer", "", _basculer_renommer))
	_bouton_supprimer = bouton(tr("Supprimer la collection"), "collection_supprimer", "fermer", _supprimer)
	rangee.add_child(_bouton_supprimer)


func _basculer_renommer() -> void:
	parametres["renommer"] = not parametres.get("renommer", false)
	# Le cadre reconstruit la page ; le focus va au champ ou revient au bouton.
	Bibliotheque.collections_changees.emit()


func _renommer() -> void:
	parametres["renommer"] = false
	Bibliotheque.renommer_collection(parametres.get("id", ""), _champ_nom.text)


# Deux appuis : le premier demande confirmation. Seule la liste disparaît, pas les jeux.
func _supprimer() -> void:
	if not _bouton_supprimer.has_meta("confirmer"):
		_bouton_supprimer.set_meta("confirmer", true)
		_bouton_supprimer.text = tr("Confirmer : supprimer la liste (les jeux restent)")
		return
	Bibliotheque.supprimer_collection(parametres.get("id", ""))


# --- Personnalisation de la console : couleur et image du bandeau ---

const COULEURS: Array = [
	["#E8625A", "Rouge"], ["#E3A85F", "Ambre"], ["#D9C85A", "Jaune"], ["#7BC47F", "Vert"],
	["#3DBDAE", "Turquoise"], ["#6B97F2", "Bleu"], ["#BC8CEB", "Violet"], ["#E07FB0", "Rose"],
	["#9AA3B2", "Gris"],
]
const FILTRES_IMAGE: PackedStringArray = ["*.png, *.jpg, *.jpeg, *.webp ; Images"]

var _message_perso: Label


func _personnalisation(colonne: VBoxContainer, id: String) -> void:
	var ouvert: bool = parametres.get("perso", false)
	var bascule: Button = bouton(tr("Fermer la personnalisation") if ouvert else tr("Personnaliser la console"),
		"perso", "theme", _basculer_perso)
	bascule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	colonne.add_child(bascule)
	if not ouvert:
		return

	var e: float = echelle()
	var cadre := PanelContainer.new()
	cadre.theme_type_variation = "Encadre"
	colonne.add_child(cadre)
	var corps := HBoxContainer.new()
	corps.add_theme_constant_override("separation", roundi(32 * e))
	cadre.add_child(corps)

	# Aperçu : la carte telle qu'elle apparaîtra dans les grilles.
	var apercu: CarteConsole = CARTE_CONSOLE.instantiate()
	apercu.configurer(id)
	apercu.focus_mode = Control.FOCUS_NONE
	apercu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	apercu.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	corps.add_child(apercu)

	var reglages := VBoxContainer.new()
	reglages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reglages.add_theme_constant_override("separation", roundi(12 * e))
	corps.add_child(reglages)

	var titre_couleur := Label.new()
	titre_couleur.theme_type_variation = "Gras"
	titre_couleur.text = tr("Couleur")
	reglages.add_child(titre_couleur)
	var pastilles := HFlowContainer.new()
	pastilles.add_theme_constant_override("h_separation", roundi(10 * e))
	pastilles.add_theme_constant_override("v_separation", roundi(10 * e))
	reglages.add_child(pastilles)
	var actuelle: String = String(Config.perso_console(id).get("couleur", "")).to_upper()
	for c: Array in COULEURS:
		pastilles.add_child(_pastille(id, c[0], tr(c[1]), actuelle == String(c[0]).to_upper(), e))
	var origine: Button = bouton(tr("Couleur d'origine"), "couleur_origine", "", _definir_couleur.bind(id, ""))
	origine.disabled = actuelle.is_empty()
	pastilles.add_child(origine)

	var titre_image := Label.new()
	titre_image.theme_type_variation = "Gras"
	titre_image.text = tr("Image du bandeau")
	reglages.add_child(titre_image)
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", roundi(10 * e))
	actions.add_theme_constant_override("v_separation", roundi(10 * e))
	reglages.add_child(actions)
	var choisir: Button = bouton(tr("Choisir une image…"), "image_choisir", "dossier", _choisir_image.bind(id))
	choisir.disabled = Config.mode_demo
	actions.add_child(choisir)
	var retirer: Button = bouton(tr("Retirer l'image"), "image_retirer", "", Config.retirer_image_console.bind(id))
	retirer.disabled = not Config.perso_console(id).has("image")
	actions.add_child(retirer)

	if Config.perso_console(id).has("image"):
		_reglages_cadrage(reglages, id, e)

	_message_perso = Label.new()
	_message_perso.theme_type_variation = "TexteSecondaire"
	_message_perso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message_perso.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_message_perso.text = tr("Les réglages de démonstration ne sont pas enregistrés.") if Config.mode_demo \
		else tr("L'image est copiée dans le dossier de données : l'original n'est jamais modifié.")
	reglages.add_child(_message_perso)


# Pastille ronde de couleur ; l'anneau de focus du thème reste visible autour.
func _pastille(id: String, hex: String, nom: String, choisie: bool, e: float) -> Button:
	var b: Button = bouton("", "couleur_" + hex.trim_prefix("#"), "", _definir_couleur.bind(id, hex))
	b.tooltip_text = nom
	b.custom_minimum_size = Vector2(52, 52) * e
	var couleur := Color(hex)
	for etat: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = couleur.lightened(0.12) if etat.begins_with("hover") else couleur
		style.set_corner_radius_all(roundi(26 * e))
		if choisie:
			style.set_border_width_all(roundi(4 * e))
			style.border_color = Config.palette().texte
		b.add_theme_stylebox_override(etat, style)
	return b


func _basculer_perso() -> void:
	parametres["perso"] = not parametres.get("perso", false)
	# Le cadre reconstruit la page et rend le focus au bouton de bascule.
	Config.consoles_changees.emit()


func _definir_couleur(id: String, hex: String) -> void:
	Config.definir_couleur_console(id, hex)


func _choisir_image(id: String) -> void:
	choisir_fichier(tr("Image pour %s") % Plateformes.nom(id), "", FILTRES_IMAGE, _image_choisie.bind(id))


func _image_choisie(chemin: String, id: String) -> void:
	var erreur: String = Config.definir_image_console(id, chemin)
	if not erreur.is_empty() and _message_perso != null:
		_message_perso.text = erreur


# Cadrage de l'image : ajustement, zoom et déplacement, tout à la manette.
func _reglages_cadrage(reglages: VBoxContainer, id: String, e: float) -> void:
	var cadrage: Dictionary = Config.cadrage_console(id)
	var titre := Label.new()
	titre.theme_type_variation = "Gras"
	titre.text = tr("Cadrage de l'image")
	reglages.add_child(titre)

	var ligne := HFlowContainer.new()
	ligne.add_theme_constant_override("h_separation", roundi(10 * e))
	ligne.add_theme_constant_override("v_separation", roundi(10 * e))
	reglages.add_child(ligne)
	var ajustements: Array = [["remplir", tr("Remplir"), ""], ["entiere", tr("Image entière"), ""]]
	_puces(ligne, ajustements, cadrage["ajustement"], "ajustement_",
		func(valeur: String) -> void: Config.definir_cadrage_console(id, "ajustement", null if valeur == "remplir" else valeur))

	var zoom: float = cadrage["zoom"]
	var moins: Button = bouton(tr("Zoom −"), "cadrage_zoom_moins", "", _zoomer.bind(id, -0.25))
	moins.disabled = zoom <= 1.0
	ligne.add_child(moins)
	var plus: Button = bouton(tr("Zoom +"), "cadrage_zoom_plus", "", _zoomer.bind(id, 0.25))
	plus.disabled = zoom >= 3.0
	ligne.add_child(plus)

	var deplacements := HFlowContainer.new()
	deplacements.add_theme_constant_override("h_separation", roundi(10 * e))
	deplacements.add_theme_constant_override("v_separation", roundi(10 * e))
	reglages.add_child(deplacements)
	for d: Array in [["gauche", "←", Vector2.LEFT], ["droite", "→", Vector2.RIGHT], ["haut", "↑", Vector2.UP], ["bas", "↓", Vector2.DOWN]]:
		var b: Button = bouton(d[1], "cadrage_" + d[0], "", _deplacer.bind(id, d[2]))
		b.tooltip_text = tr("Déplacer l'image")
		b.custom_minimum_size = Vector2(56, 0) * e
		b.disabled = _pas_cadrage(id, d[2]) == 0.0
		deplacements.add_child(b)
	var recentrer: Button = bouton(tr("Recentrer"), "cadrage_recentrer", "", _recentrer.bind(id))
	recentrer.disabled = cadrage["zoom"] == 1.0 and cadrage["cadrage_x"] == 0.5 and cadrage["cadrage_y"] == 0.5
	deplacements.add_child(recentrer)


func _zoomer(id: String, pas: float) -> void:
	var zoom: float = clampf(float(Config.cadrage_console(id)["zoom"]) + pas, 1.0, 3.0)
	Config.definir_cadrage_console(id, "zoom", null if is_equal_approx(zoom, 1.0) else zoom)


func _deplacer(id: String, sens: Vector2) -> void:
	var pas: float = _pas_cadrage(id, sens)
	if pas == 0.0:
		return
	var cle: String = "cadrage_x" if sens.x != 0.0 else "cadrage_y"
	var valeur: float = snappedf(clampf(float(Config.cadrage_console(id)[cle]) + pas, 0.0, 1.0), 0.05)
	Config.definir_cadrage_console(id, cle, null if is_equal_approx(valeur, 0.5) else valeur)


# Variation du point visé pour que l'image bouge dans le sens demandé : quand
# l'image déborde du bandeau, viser plus loin la décale dans l'autre sens.
# Renvoie 0 si l'image ne peut pas bouger (bord atteint ou aucune marge).
func _pas_cadrage(id: String, sens: Vector2) -> float:
	var texture: Texture2D = Plateformes.image(id)
	if texture == null:
		return 0.0
	var cadrage: Dictionary = Config.cadrage_console(id)
	var bandeau := Vector2(CarteConsole.TAILLE.x, CarteConsole.HAUTEUR_BANDEAU)
	var taille: Vector2 = texture.get_size()
	var base: float = minf(bandeau.x / taille.x, bandeau.y / taille.y) if cadrage["ajustement"] == "entiere" \
		else maxf(bandeau.x / taille.x, bandeau.y / taille.y)
	var marge: Vector2 = bandeau - taille * base * float(cadrage["zoom"])
	var horizontal: bool = sens.x != 0.0
	var libre: float = marge.x if horizontal else marge.y
	if absf(libre) < 1.0:
		return 0.0
	var pas: float = 0.1 * (sens.x if horizontal else sens.y) * signf(libre)
	var actuel: float = cadrage["cadrage_x"] if horizontal else cadrage["cadrage_y"]
	if (pas < 0.0 and actuel <= 0.0) or (pas > 0.0 and actuel >= 1.0):
		return 0.0
	return pas


func _recentrer(id: String) -> void:
	for cle: String in ["zoom", "cadrage_x", "cadrage_y"]:
		Config.definir_cadrage_console(id, cle, null)


# --- Saut par lettre (LB / RB, Page préc. / Page suiv.) ---
# Dans les longues listes triées de A à Z : on passe d'un coup au premier jeu
# de la lettre suivante, et la lettre s'affiche en grand un instant.

var _bulle_lettre: Label


func _unhandled_input(event: InputEvent) -> void:
	var sens: int = 0
	if event.is_action_pressed("lettre_suivante"):
		sens = 1
	elif event.is_action_pressed("lettre_precedente"):
		sens = -1
	if sens == 0 or _tri() != "titre" or _fiches.is_empty() or not is_instance_valid(_conteneur):
		return
	get_viewport().set_input_as_handled()
	var actuel: int = maxi(0, _index_focus())
	var cible: int = index_lettre_voisine(_fiches, actuel, sens)
	if cible < 0:
		return
	_construire_jusqua(cible + 1)
	_focaliser_index.call_deferred(cible)
	_montrer_lettre(initiale(String(_fiches[cible]["titre"])))


## Première lettre de classement : A à Z, ou « # » pour les chiffres et signes.
static func initiale(titre: String) -> String:
	var n: String = AnalyseRoms.normaliser(titre).strip_edges()
	if n.is_empty():
		return "#"
	var c: String = n.substr(0, 1).to_upper()
	return c if c >= "A" and c <= "Z" else "#"


## Index du premier jeu de la lettre suivante (sens 1) ou du début de la lettre
## précédente (sens -1) ; -1 s'il n'y en a pas.
static func index_lettre_voisine(fiches: Array[Dictionary], depuis: int, sens: int) -> int:
	var lettre: String = initiale(String(fiches[depuis]["titre"]))
	if sens > 0:
		for i: int in range(depuis + 1, fiches.size()):
			if initiale(String(fiches[i]["titre"])) != lettre:
				return i
		return -1
	# En arrière : si on n'est pas au début de sa lettre, on y revient d'abord.
	var debut: int = depuis
	while debut > 0 and initiale(String(fiches[debut - 1]["titre"])) == lettre:
		debut -= 1
	if debut < depuis:
		return debut
	if debut == 0:
		return -1
	var precedente: String = initiale(String(fiches[debut - 1]["titre"]))
	var i: int = debut - 1
	while i > 0 and initiale(String(fiches[i - 1]["titre"])) == precedente:
		i -= 1
	return i


func _index_focus() -> int:
	var focus: Control = get_viewport().gui_get_focus_owner()
	while focus != null and focus.get_parent() != _conteneur:
		focus = focus.get_parent() as Control
	return focus.get_index() if focus != null else -1


func _focaliser_index(i: int) -> void:
	if not is_instance_valid(_conteneur) or i >= _conteneur.get_child_count():
		return
	var element: Control = _conteneur.get_child(i) as Control
	element.grab_focus()
	_cartes_visibles.call_deferred()


func _montrer_lettre(lettre: String) -> void:
	if not is_instance_valid(_bulle_lettre):
		_bulle_lettre = Label.new()
		_bulle_lettre.theme_type_variation = "Titre"
		_bulle_lettre.add_theme_font_size_override("font_size", roundi(120 * echelle()))
		_bulle_lettre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_bulle_lettre.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_bulle_lettre.add_theme_color_override("font_color", Config.palette().accent)
		_bulle_lettre.add_theme_constant_override("outline_size", roundi(18 * echelle()))
		_bulle_lettre.add_theme_color_override("font_outline_color", Color(Config.palette().fond, 0.85))
		_bulle_lettre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_bulle_lettre.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bulle_lettre.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		add_child(_bulle_lettre)
	_bulle_lettre.text = lettre
	_bulle_lettre.modulate.a = 1.0
	var t: Tween = _bulle_lettre.create_tween()
	t.tween_interval(0.5)
	t.tween_property(_bulle_lettre, "modulate:a", 0.0, 0.4)


# --- Filtres « à plusieurs » : joueurs, genre, décennie ---
# Le genre et la décennie se choisissent d'un appui qui passe à la valeur
# suivante (pratique à la manette) ; seules les valeurs présentes sont proposées.

const JOUEURS: Array = [["tous", "Tous joueurs"], ["deux", "À 2 et plus"], ["coop", "Coop à 2"]]


func _filtres_avances(flux: HFlowContainer, e: float) -> void:
	var joueurs: Array = []
	for j: Array in JOUEURS:
		joueurs.append([j[0], tr(j[1]), ""])
	_puces(flux, joueurs, parametres.get("joueurs", "tous"), "joueurs_", func(v: String) -> void:
		parametres["joueurs"] = v
		_afficher())
	flux.add_child(_espace(e))
	for reglage: Array in [["genre", tr("Genre : %s"), _genres()], ["decennie", tr("Décennie : %s"), _decennies()]]:
		var cle: String = reglage[0]
		var valeurs: Array = reglage[2]
		if valeurs.is_empty():
			continue
		var modele: String = reglage[1]
		var b := Button.new()
		b.theme_type_variation = "Puce"
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_ALL
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.set_meta("cle", "filtre_" + cle)
		var montrer := func() -> void:
			var actuelle: String = String(parametres.get(cle, ""))
			b.text = modele % (actuelle if not actuelle.is_empty() else tr("tous"))
			b.set_pressed_no_signal(not actuelle.is_empty())
		montrer.call()
		b.pressed.connect(func() -> void:
			var i: int = valeurs.find(String(parametres.get(cle, "")))
			# Tous -> première valeur -> … -> dernière -> Tous.
			parametres[cle] = valeurs[i + 1] if i + 1 < valeurs.size() else ""
			montrer.call()
			_afficher())
		Affichage.focus_au_survol(b)
		flux.add_child(b)


func _genres() -> Array:
	var vus: Dictionary = {}
	for fiche: Dictionary in _source:
		var g: String = String(fiche.get("genre", "")).strip_edges()
		if not g.is_empty():
			vus[g] = true
	var liste: Array = vus.keys()
	liste.sort()
	return liste


static func decennie(annee: Variant) -> String:
	var a: int = int(annee) if annee != null and str(annee).is_valid_int() else 0
	return "" if a < 1970 else "%d" % (a / 10 * 10) + "s"


func _decennies() -> Array:
	var vus: Dictionary = {}
	for fiche: Dictionary in _source:
		var d: String = decennie(fiche.get("annee"))
		if not d.is_empty():
			vus[d] = true
	var liste: Array = vus.keys()
	liste.sort()
	return liste


func _garde_avance(fiche: Dictionary) -> bool:
	match String(parametres.get("joueurs", "tous")):
		"deux":
			if Coop.joueurs_max(String(fiche.get("joueurs", ""))) < 2:
				return false
		"coop":
			if Coop.etat(fiche).is_empty():
				return false
	var genre: String = String(parametres.get("genre", ""))
	if not genre.is_empty() and String(fiche.get("genre", "")).strip_edges() != genre:
		return false
	var dec: String = String(parametres.get("decennie", ""))
	if not dec.is_empty() and decennie(fiche.get("annee")) != dec:
		return false
	return true
