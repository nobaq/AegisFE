class_name Page
extends Control
## Base des écrans : paramètres reçus, demande de navigation, focus initial,
## et briques de mise en page communes (colonne défilante, étagère, grille).

signal navigation_demandee(page: String, parametres: Dictionary)

const CARTE_JEU: PackedScene = preload("res://composants/carte_jeu.tscn")
const CARTE_CONSOLE: PackedScene = preload("res://composants/carte_console.tscn")

## Renseigné par le cadre avant l'ajout à l'arbre.
var parametres: Dictionary = {}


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
func bouton(texte: String, cle: String, icone: String, action: Callable) -> Button:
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
		rappel.call(dossier)
	)
	dialogue.canceled.connect(dialogue.queue_free)
	add_child(dialogue)
	dialogue.popup_centered_ratio(0.7)


## Retire tous les enfants d'un conteneur, immédiatement.
func vider(conteneur: Node) -> void:
	for enfant: Node in conteneur.get_children():
		conteneur.remove_child(enfant)
		enfant.queue_free()


## Rend le focus à l'élément de clé donnée, sinon au premier élément focalisable.
func focaliser(cle: String) -> void:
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
	defilement.follow_focus = true
	add_child(defilement)

	var marge := MarginContainer.new()
	marge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var m: int = roundi(44 * p.echelle * p.marges)
	marge.add_theme_constant_override("margin_left", m)
	marge.add_theme_constant_override("margin_right", m)
	marge.add_theme_constant_override("margin_top", roundi(36 * p.echelle * p.marges))
	marge.add_theme_constant_override("margin_bottom", roundi(36 * p.echelle * p.marges))
	defilement.add_child(marge)

	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", roundi(28 * p.echelle))
	marge.add_child(colonne)
	return colonne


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
	var libelle := Label.new()
	libelle.theme_type_variation = "SousTitre"
	libelle.text = titre
	libelle.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	libelle.add_theme_font_size_override("font_size", roundi(26 * e))
	colonne.add_child(libelle)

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
