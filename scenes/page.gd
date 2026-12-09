class_name Page
extends Control
## Base des écrans : paramètres reçus, demande de navigation, focus initial,
## et briques de mise en page communes (colonne défilante, étagère, grille).

signal navigation_demandee(page: String, parametres: Dictionary)

const CARTE_JEU: PackedScene = preload("res://composants/carte_jeu.tscn")
const CARTE_CONSOLE: PackedScene = preload("res://composants/carte_console.tscn")
## Largeur maximale du contenu, avant mise à l'échelle (maquette : 1620 px marges comprises).
const LARGEUR_MAX: float = 1560.0

## Renseigné par le cadre avant l'ajout à l'arbre.
var parametres: Dictionary = {}


## Fil d'Ariane de la barre haute : [{texte, page?, parametres?}] ; vide = la devise.
func fil_ariane() -> Array[Dictionary]:
	return []


## Titre affiché dans la barre haute du format tactile.
func titre_page() -> String:
	return ""


func controle_initial() -> Control:
	return Page.premier_focusable(self)


## Retrouve l'élément marqué d'une clé (meta « cle »), pour rendre le focus au retour.
func controle_pour_cle(cle: String) -> Control:
	if cle.is_empty():
		return null
	return _chercher_cle(self, cle)


func demander(page: String, params: Dictionary = {}) -> void:
	navigation_demandee.emit(page, params)


## Appelé sur B / Échap avant la navigation du cadre. Vrai si la page l'a traité.
func gerer_retour() -> bool:
	return false


## Bouton standard, repérable par sa clé pour rendre le focus après reconstruction.
static func bouton(texte: String, cle: String, icone: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = texte
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	if not icone.is_empty():
		b.icon = load("res://icones/%s.svg" % icone)
	b.focus_mode = Control.FOCUS_ALL
	b.set_meta("cle", cle)
	b.pressed.connect(action)
	Affichage.focus_au_survol(b)
	return b


## Sélecteur de dossier du système (souris et clavier) ; « rappel » reçoit le chemin choisi.
func choisir_dossier(titre: String, depart: String, rappel: Callable) -> void:
	var dialogue := FileDialog.new()
	dialogue.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	dialogue.access = FileDialog.ACCESS_FILESYSTEM
	dialogue.use_native_dialog = true
	dialogue.title = titre
	if not depart.is_empty() and DirAccess.dir_exists_absolute(depart):
		dialogue.current_dir = depart
	dialogue.dir_selected.connect(func(dossier: String) -> void:
		dialogue.queue_free()
		rappel.call(Fichiers.depuis_android(dossier))
	)
	dialogue.canceled.connect(dialogue.queue_free)
	add_child(dialogue)
	dialogue.popup_centered_ratio(0.7)


## Sélecteur de fichier du système ; « filtres » au format Godot (« *.exe ; Programmes »).
func choisir_fichier(titre: String, depart: String, filtres: PackedStringArray, rappel: Callable) -> void:
	var dialogue := FileDialog.new()
	dialogue.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialogue.access = FileDialog.ACCESS_FILESYSTEM
	dialogue.use_native_dialog = true
	dialogue.title = titre
	dialogue.filters = filtres
	if not depart.is_empty() and DirAccess.dir_exists_absolute(depart):
		dialogue.current_dir = depart
	dialogue.file_selected.connect(func(fichier: String) -> void:
		dialogue.queue_free()
		rappel.call(Fichiers.depuis_android(fichier))
	)
	dialogue.canceled.connect(dialogue.queue_free)
	add_child(dialogue)
	dialogue.popup_centered_ratio(0.7)


## Sélecteur de plusieurs fichiers ; « rappel » reçoit un PackedStringArray.
func choisir_fichiers(titre: String, depart: String, filtres: PackedStringArray, rappel: Callable) -> void:
	var dialogue := FileDialog.new()
	dialogue.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	dialogue.access = FileDialog.ACCESS_FILESYSTEM
	dialogue.use_native_dialog = true
	dialogue.title = titre
	dialogue.filters = filtres
	if not depart.is_empty() and DirAccess.dir_exists_absolute(depart):
		dialogue.current_dir = depart
	dialogue.files_selected.connect(func(fichiers: PackedStringArray) -> void:
		dialogue.queue_free()
		rappel.call(PackedStringArray(Array(fichiers).map(Fichiers.depuis_android)))
	)
	dialogue.canceled.connect(dialogue.queue_free)
	add_child(dialogue)
	dialogue.popup_centered_ratio(0.7)


## Retire tous les enfants d'un conteneur, immédiatement.
static func vider(conteneur: Node) -> void:
	for enfant: Node in conteneur.get_children():
		conteneur.remove_child(enfant)
		enfant.queue_free()


## Rend le focus à l'élément de clé donnée, sinon au premier élément focalisable.
func focaliser(cle: String) -> void:
	# Appel différé : la page a pu quitter l'arbre entre-temps.
	if not is_inside_tree():
		return
	var cible: Control = controle_pour_cle(cle)
	if cible == null:
		cible = controle_initial()
	if cible != null:
		cible.grab_focus()


static func premier_focusable(noeud: Node) -> Control:
	for enfant: Node in noeud.get_children():
		if enfant is Control:
			var c: Control = enfant
			if c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree() and not (c is BaseButton and (c as BaseButton).disabled):
				return c
		var trouve: Control = premier_focusable(enfant)
		if trouve != null:
			return trouve
	return null


func _chercher_cle(noeud: Node, cle: String) -> Control:
	for enfant: Node in noeud.get_children():
		if enfant is Control and enfant.get_meta("cle", "") == cle and (enfant as Control).is_visible_in_tree():
			return enfant
		var trouve: Control = _chercher_cle(enfant, cle)
		if trouve != null:
			return trouve
	return null


# --- Briques de mise en page ---

func echelle() -> float:
	return Config.palette().echelle


## Zone défilante verticale qui suit le focus ; renvoie la colonne où ajouter le contenu.
func creer_colonne() -> VBoxContainer:
	var p: Palette = Config.palette()
	var defilement := ScrollContainer.new()
	defilement.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Gouttière toujours réservée : la mise en page ne saute pas quand la
	# barre de défilement apparaît (comme le navigateur de la maquette).
	defilement.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	defilement.get_v_scroll_bar().custom_minimum_size.x = FabriqueTheme.GOUTTIERE * p.echelle
	defilement.follow_focus = true
	add_child(defilement)

	# Marges de la maquette : 21 px en haut et en bas, 30 px sur les côtés.
	var marge := MarginContainer.new()
	marge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	marge.add_theme_constant_override("margin_top", roundi(21 * p.echelle * p.marges))
	marge.add_theme_constant_override("margin_bottom", roundi(20 * p.echelle * p.marges))
	defilement.add_child(marge)
	# Sur grand écran, le contenu reste une colonne centrée de largeur lisible.
	var ajuster := func() -> void:
		var m: float = FabriqueTheme.marge_page(get_viewport_rect().size.x) * p.echelle
		var libre: float = defilement.size.x - FabriqueTheme.GOUTTIERE * p.echelle - LARGEUR_MAX * p.echelle
		var cote: int = maxi(roundi(m), roundi(libre / 2.0))
		marge.add_theme_constant_override("margin_left", cote)
		marge.add_theme_constant_override("margin_right", cote)
	ajuster.call()
	defilement.resized.connect(ajuster)

	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", roundi(26 * p.echelle))
	marge.add_child(colonne)
	get_viewport().gui_focus_changed.connect(_cadrer_focus.bind(defilement, marge))
	return colonne


# Le suivi du focus ne montre que le contrôle lui-même : en remontant à la
# manette, le bandeau ou le titre de section au-dessus restait caché. Dans le
# premier écran, on remonte tout en haut ; ailleurs, on garde de l'air au-dessus.
func _cadrer_focus(focus: Control, defilement: ScrollContainer, contenu: Control) -> void:
	if is_instance_valid(defilement) and defilement.is_ancestor_of(focus):
		_cadrer_focus_differe.call_deferred(focus, defilement, contenu)


## Jusqu'à cet instant (ms), un changement de focus ne fait pas défiler la page.
static var _cadrage_suspendu_jusqu_a: int = 0


## Le prochain changement de focus garde la vue telle quelle (défilement au stick).
static func suspendre_cadrage() -> void:
	_cadrage_suspendu_jusqu_a = Time.get_ticks_msec() + 100


func _cadrer_focus_differe(focus: Control, defilement: ScrollContainer, contenu: Control) -> void:
	if not is_instance_valid(focus) or not is_instance_valid(defilement) or not focus.is_inside_tree():
		return
	if Time.get_ticks_msec() < _cadrage_suspendu_jusqu_a:
		return
	# Focus donné par le survol de la souris : on ne fait pas sauter la page.
	if focus.get_global_rect().has_point(focus.get_global_mouse_position()):
		return
	var haut: float = focus.get_global_rect().position.y - contenu.get_global_rect().position.y
	var cible: int = -1
	if haut + focus.size.y < defilement.size.y * 0.6:
		cible = 0
	else:
		var air: float = 90.0 * echelle()
		if haut - defilement.scroll_vertical < air:
			cible = maxi(0, roundi(haut - air))
	if cible >= 0 and cible != defilement.scroll_vertical:
		create_tween().tween_property(defilement, "scroll_vertical", cible, 0.18)


## Rangée de cartes de statistiques : [icone, surtitre, chiffre, légende].
func statistiques(colonne: VBoxContainer, cartes: Array) -> void:
	var e: float = echelle()
	var p: Palette = Config.palette()
	var grille_stats := GridContainer.new()
	grille_stats.columns = 4 if Config.format_effectif() == "bureau" else 2
	grille_stats.add_theme_constant_override("h_separation", roundi(16 * e))
	grille_stats.add_theme_constant_override("v_separation", roundi(16 * e))
	colonne.add_child(grille_stats)
	for donnees: Array in cartes:
		var carte := PanelContainer.new()
		carte.theme_type_variation = "CarteStat"
		carte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grille_stats.add_child(carte)
		var ligne := HBoxContainer.new()
		ligne.add_theme_constant_override("separation", roundi(16 * e))
		carte.add_child(ligne)

		var pastille := PanelContainer.new()
		pastille.theme_type_variation = "PastilleIcone"
		pastille.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var icone := TextureRect.new()
		icone.texture = load("res://icones/%s.svg" % donnees[0])
		icone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icone.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icone.custom_minimum_size = Vector2(22, 22) * e
		icone.modulate = p.accent
		pastille.add_child(icone)
		ligne.add_child(pastille)

		var textes := VBoxContainer.new()
		textes.add_theme_constant_override("separation", 0)
		ligne.add_child(textes)
		var surtitre := Label.new()
		surtitre.theme_type_variation = "Surtitre"
		surtitre.text = String(donnees[1]).to_upper()
		surtitre.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		textes.add_child(surtitre)
		var valeur := HBoxContainer.new()
		valeur.add_theme_constant_override("separation", roundi(8 * e))
		textes.add_child(valeur)
		var chiffre := Label.new()
		chiffre.theme_type_variation = "Chiffre"
		chiffre.text = donnees[2]
		chiffre.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		valeur.add_child(chiffre)
		var legende := Label.new()
		legende.theme_type_variation = "TexteSecondaire"
		legende.text = donnees[3]
		legende.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		legende.size_flags_vertical = Control.SIZE_SHRINK_END
		legende.add_theme_constant_override("line_spacing", 0)
		valeur.add_child(legende)


## Les quatre chiffres de la collection, communs à l'accueil et aux consoles.
func statistiques_collection(colonne: VBoxContainer) -> void:
	var heures: int = floori(Bibliotheque.temps_total() / 3600.0)
	statistiques(colonne, [
		["jeux", tr("Jeux au total"), str(Bibliotheque.nombre_total()),
			Affichage.nombre(Bibliotheque.consoles().size(), "sur %d console", "sur %d consoles")],
		["recents", tr("Temps de jeu"), tr("%d h") % heures, tr("au total")],
		["decouvrir", tr("À découvrir"), str(Bibliotheque.compter_statut("jamais")), tr("jamais lancés")],
		["termine", tr("Terminés"), str(Bibliotheque.compter_statut("termine")), tr("belles victoires")],
	])


func entete(colonne: VBoxContainer, titre: String, sous_titre: String = "") -> void:
	var bloc := VBoxContainer.new()
	bloc.add_theme_constant_override("separation", roundi(4 * echelle()))
	colonne.add_child(bloc)
	var libelle := Label.new()
	libelle.theme_type_variation = "Titre"
	libelle.text = titre
	libelle.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	libelle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bloc.add_child(libelle)
	if not sous_titre.is_empty():
		var sous := Label.new()
		sous.theme_type_variation = "TexteSecondaire"
		sous.text = sous_titre
		sous.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		bloc.add_child(sous)


## Rangée horizontale titrée de cartes, défilant avec le focus.
func etagere(colonne: VBoxContainer, titre: String, cartes: Array[Control]) -> void:
	if cartes.is_empty():
		return
	var e: float = echelle()
	titre_section(colonne, titre)

	var defilement := ScrollContainer.new()
	defilement.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	defilement.follow_focus = true
	colonne.add_child(defilement)

	var rangee := HBoxContainer.new()
	rangee.add_theme_constant_override("separation", roundi(24 * e))
	_avec_marge_focus(defilement, rangee)
	for carte: Control in cartes:
		rangee.add_child(carte)


func titre_section(colonne: VBoxContainer, titre: String) -> void:
	var libelle := Label.new()
	libelle.theme_type_variation = "SousTitre"
	libelle.text = titre
	libelle.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	libelle.add_theme_font_size_override("font_size", roundi(22 * echelle()))
	colonne.add_child(libelle)


## Grille de cartes qui passe à la ligne selon la largeur disponible.
func grille(colonne: VBoxContainer, cartes: Array[Control]) -> void:
	var flux := HFlowContainer.new()
	flux.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_avec_marge_focus(colonne, flux)
	for carte: Control in cartes:
		flux.add_child(carte)


func cartes_jeux(fiches: Array[Dictionary]) -> Array[Control]:
	var cartes: Array[Control] = []
	for fiche: Dictionary in fiches:
		var carte: CarteJeu = CARTE_JEU.instantiate()
		carte.configurer(fiche)
		carte.jeu_choisi.connect(func(id: String) -> void: demander("fiche_jeu", {"id": id}))
		cartes.append(carte)
	return cartes


func cartes_consoles(ids: Array[String]) -> Array[Control]:
	var cartes: Array[Control] = []
	for id: String in ids:
		var carte: CarteConsole = CARTE_CONSOLE.instantiate()
		carte.configurer(id)
		carte.console_choisie.connect(func(c: String) -> void: demander("liste_jeux", {"console": c}))
		cartes.append(carte)
	return cartes


func message(colonne: VBoxContainer, texte: String) -> void:
	var libelle := Label.new()
	libelle.theme_type_variation = "TexteSecondaire"
	libelle.text = texte
	libelle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	colonne.add_child(libelle)


# Marge autour des cartes : place pour l'agrandissement et l'anneau de focus,
# qui seraient sinon rognés par le défilement.
func _avec_marge_focus(parent: Control, contenu: Control) -> void:
	var marge := MarginContainer.new()
	marge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var m: int = roundi(18 * echelle())
	for cote: String in ["left", "top", "right", "bottom"]:
		marge.add_theme_constant_override("margin_" + cote, m)
	parent.add_child(marge)
	marge.add_child(contenu)
