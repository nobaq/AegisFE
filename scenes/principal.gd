extends Control
## Cadre de l'appli : barre latérale, zone des pages, aide des touches.
# Gère la pile de navigation, les trois formats d'affichage, et garantit
# que le focus n'est jamais perdu (indispensable à la manette).

const SCENES: Dictionary = {
	"accueil": preload("res://scenes/accueil.tscn"),
	"consoles": preload("res://scenes/consoles.tscn"),
	"liste_jeux": preload("res://scenes/liste_jeux.tscn"),
	"fiche_jeu": preload("res://scenes/fiche_jeu.tscn"),
	"parametres": preload("res://scenes/parametres.tscn"),
	"recherche": preload("res://scenes/recherche.tscn"),
	"assistant": preload("res://scenes/assistant.tscn"),
}
# Pages qui affichent la bibliothèque : rechargées quand elle change (fin de scan).
const PAGES_BIBLIOTHEQUE: Array[String] = ["accueil", "consoles", "liste_jeux", "recherche"]
const SCENE_BARRE: PackedScene = preload("res://composants/barre_laterale.tscn")
const SCENE_AIDE: PackedScene = preload("res://composants/aide_manette.tscn")
const TAILLE_FENETRE: Vector2i = Vector2i(1280, 720)
const LARGEUR_TIROIR: float = 340.0

var _historique: Array[Dictionary] = []
var _actuelle: Dictionary = {}
var _page: Page
var _format: String = ""
var _dernier_focus: Control
var _dernier_focus_page: Control

var _barre_haute: MarginContainer
var _bouton_menu: Button
var _titre_haut: Label
var _corps: HBoxContainer
var _zone: Control
var _barre: BarreLaterale
var _aide: AideManette
var _tiroir: Control
# Assistant de premier lancement : pas de barre latérale, pas d'échappatoire.
var _mode_assistant: bool = false


func _ready() -> void:
	_construire()
	Config.theme_change.connect(_sur_apparence)
	Config.format_change.connect(_sur_apparence)
	get_viewport().gui_focus_changed.connect(_sur_focus)
	Bibliotheque.bibliotheque_changee.connect(_sur_bibliotheque)
	_appliquer_apparence()
	if Config.est_configure():
		_ouvrir({"page": "accueil", "parametres": {}}, "")
	else:
		_lancer_assistant()
	Journal.info("Interface prête (format %s)" % _format)


func _process(_delta: float) -> void:
	# Gardien du focus : si l'élément focalisé disparaît, on le replace aussitôt.
	if get_viewport().gui_get_focus_owner() == null:
		_retablir_focus()


func _input(event: InputEvent) -> void:
	_suivre_appareil(event)
	if event.is_action_pressed("plein_ecran"):
		get_viewport().set_input_as_handled()
		_basculer_plein_ecran()
		return

	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus == null:
		return
	if _tiroir.visible:
		_garder_dans_tiroir(event, focus)
		return
	if event.is_action_pressed("recherche") and not _mode_assistant:
		get_viewport().set_input_as_handled()
		if _actuelle.get("page", "") != "recherche":
			_depuis_barre("rechercher")
		return
	if _format == "tactile" or _mode_assistant:
		return

	# Passage barre latérale <-> page : on revient là où on était.
	if event.is_action_pressed("ui_right", true) and _barre.is_ancestor_of(focus):
		get_viewport().set_input_as_handled()
		_entrer_dans_page()
	# Dans un champ de saisie, la flèche gauche déplace le curseur, sauf en début de texte.
	elif event.is_action_pressed("ui_left", true) and _page != null and _page.is_ancestor_of(focus) \
			and not (focus is LineEdit and (focus as LineEdit).caret_column > 0):
		var voisin: Control = focus.find_valid_focus_neighbor(SIDE_LEFT)
		if voisin == null or not _page.is_ancestor_of(voisin):
			get_viewport().set_input_as_handled()
			_barre.bouton_actif().grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if _tiroir.visible:
		_fermer_tiroir()
		return
	if _page != null and _page.gerer_retour():
		return
	if _mode_assistant:
		return
	if _retour():
		return
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus != null and _page != null and _page.is_ancestor_of(focus):
		if _format == "tactile":
			_ouvrir_tiroir()
		else:
			_barre.bouton_actif().grab_focus()
	elif _actuelle.get("page", "") != "accueil":
		_depuis_barre("accueil")


# --- Construction ---

func _construire() -> void:
	var fond := PanelContainer.new()
	fond.theme_type_variation = "Fond"
	fond.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fond)

	var racine := VBoxContainer.new()
	racine.add_theme_constant_override("separation", 0)
	fond.add_child(racine)

	# Barre haute, visible seulement en format tactile.
	_barre_haute = MarginContainer.new()
	racine.add_child(_barre_haute)
	var ligne_haute := HBoxContainer.new()
	_barre_haute.add_child(ligne_haute)
	_bouton_menu = Button.new()
	_bouton_menu.icon = preload("res://icones/menu.svg")
	_bouton_menu.tooltip_text = tr("Menu")
	_bouton_menu.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bouton_menu.pressed.connect(_ouvrir_tiroir)
	ligne_haute.add_child(_bouton_menu)
	_titre_haut = Label.new()
	_titre_haut.theme_type_variation = "SousTitre"
	_titre_haut.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_titre_haut.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_titre_haut.size_flags_vertical = Control.SIZE_FILL
	ligne_haute.add_child(_titre_haut)

	_corps = HBoxContainer.new()
	_corps.add_theme_constant_override("separation", 0)
	_corps.size_flags_vertical = Control.SIZE_EXPAND_FILL
	racine.add_child(_corps)

	_barre = SCENE_BARRE.instantiate()
	_barre.entree_choisie.connect(_depuis_barre)
	_corps.add_child(_barre)

	# Les cartes agrandies ne débordent pas sur la barre latérale.
	_zone = Control.new()
	_zone.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_zone.clip_contents = true
	_corps.add_child(_zone)

	_aide = SCENE_AIDE.instantiate()
	racine.add_child(_aide)

	# Tiroir du format tactile : voile + barre latérale par-dessus la page.
	_tiroir = Control.new()
	_tiroir.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tiroir.visible = false
	add_child(_tiroir)
	var voile := Panel.new()
	voile.theme_type_variation = "Voile"
	voile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	voile.gui_input.connect(_sur_voile)
	_tiroir.add_child(voile)


func _sur_apparence(_valeur: String) -> void:
	var focus: Control = get_viewport().gui_get_focus_owner()
	var dans_barre: bool = focus != null and _barre.is_ancestor_of(focus)
	var cle: String = _cle_de(focus)
	_appliquer_apparence()
	if _actuelle.is_empty():
		return
	_ouvrir(_actuelle, cle, not dans_barre)
	if dans_barre:
		_focus_navigation()


func _appliquer_apparence() -> void:
	var p: Palette = Config.palette()
	_format = Config.format_effectif()
	theme = FabriqueTheme.construire(p, _format)
	RenderingServer.set_default_clear_color(p.fond)
	var tactile: bool = _format == "tactile"

	_barre.definir_compact(_format == "portable")
	_barre.reconstruire()
	_aide.rafraichir()
	_aide.visible = not tactile

	_barre_haute.visible = tactile and not _mode_assistant
	_barre.visible = not _mode_assistant
	var m: int = roundi(12 * p.echelle)
	for cote: String in ["left", "top", "right", "bottom"]:
		_barre_haute.add_theme_constant_override("margin_" + cote, m)
	_bouton_menu.custom_minimum_size = Vector2(64, 64) * p.echelle

	if tactile and _barre.get_parent() != _tiroir:
		_corps.remove_child(_barre)
		_tiroir.add_child(_barre)
		_barre.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
		_barre.offset_right = LARGEUR_TIROIR * p.echelle
	elif not tactile and _barre.get_parent() != _corps:
		_fermer_tiroir()
		_tiroir.remove_child(_barre)
		_corps.add_child(_barre)
		_corps.move_child(_barre, 0)
	elif tactile:
		_barre.offset_right = LARGEUR_TIROIR * p.echelle
	Journal.info("Apparence : thème %s, format %s" % [Config.theme_nom, _format])


# --- Navigation ---

func _depuis_barre(entree: String) -> void:
	if entree == "quitter":
		Journal.info("Fermeture demandée")
		get_tree().quit()
		return
	_historique.clear()
	_fermer_tiroir(false)
	match entree:
		"rechercher":
			_ouvrir({"page": "recherche", "parametres": {}}, "")
		"favoris", "recents":
			_ouvrir({"page": "liste_jeux", "parametres": {"collection": entree}}, "")
		_:
			_ouvrir({"page": entree, "parametres": {}}, "")


func _sur_navigation(page: String, params: Dictionary) -> void:
	if page == "retour":
		if not _retour():
			_focus_navigation()
		return
	if page == "assistant":
		_lancer_assistant()
		return
	if page == "assistant_termine":
		_mode_assistant = false
		_appliquer_apparence()
		_depuis_barre("accueil")
		return
	# On mémorise l'élément focalisé pour le retrouver au retour.
	_actuelle["cle_focus"] = _cle_de(get_viewport().gui_get_focus_owner())
	_historique.append(_actuelle)
	_ouvrir({"page": page, "parametres": params}, "")


func _retour() -> bool:
	if _historique.is_empty():
		return false
	var precedente: Dictionary = _historique.pop_back()
	_ouvrir(precedente, precedente.get("cle_focus", ""))
	return true


func _ouvrir(entree: Dictionary, cle_focus: String, focaliser: bool = true) -> void:
	_actuelle = {"page": entree["page"], "parametres": entree["parametres"]}
	if _page != null:
		_zone.remove_child(_page)
		_page.queue_free()
	var scene: PackedScene = SCENES[entree["page"]]
	_page = scene.instantiate()
	_page.parametres = entree["parametres"]
	_page.navigation_demandee.connect(_sur_navigation)
	_zone.add_child(_page)
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dernier_focus_page = null
	_barre.definir_active(_entree_barre(_actuelle))
	_titre_haut.text = _page.titre_page()
	if focaliser:
		# Différé : les conteneurs doivent d'abord calculer leurs tailles
		# pour que le défilement suive l'élément focalisé.
		_focaliser_page.call_deferred(cle_focus)


func _entree_barre(entree: Dictionary) -> String:
	var params: Dictionary = entree["parametres"]
	match entree["page"]:
		"liste_jeux":
			return params.get("collection", "consoles")
		"fiche_jeu":
			return _barre.active
		"recherche":
			return "rechercher"
		"assistant":
			return "parametres"
		_:
			return entree["page"]


func _focaliser_page(cle: String) -> void:
	if _page == null:
		return
	var cible: Control = _page.controle_pour_cle(cle)
	if cible == null:
		cible = _page.controle_initial()
	if cible != null:
		cible.grab_focus()
	else:
		_focus_navigation()


# --- Focus ---

func _sur_focus(c: Control) -> void:
	_dernier_focus = c
	if _page != null and _page.is_ancestor_of(c):
		_dernier_focus_page = c


func _retablir_focus() -> void:
	if _tiroir.visible:
		_barre.bouton_actif().grab_focus()
		return
	for candidat: Variant in [_dernier_focus, _dernier_focus_page]:
		if _focalisable(candidat):
			(candidat as Control).grab_focus()
			return
	var initial: Control = _page.controle_initial() if _page != null else null
	if initial != null:
		initial.grab_focus()
	else:
		_focus_navigation()


func _focus_navigation() -> void:
	if _mode_assistant:
		var initial: Control = _page.controle_initial() if _page != null else null
		if initial != null:
			initial.grab_focus()
		return
	if _format == "tactile":
		_bouton_menu.grab_focus()
	else:
		_barre.bouton_actif().grab_focus()


func _entrer_dans_page() -> void:
	if _focalisable(_dernier_focus_page):
		_dernier_focus_page.grab_focus()
		return
	var initial: Control = _page.controle_initial() if _page != null else null
	if initial != null:
		initial.grab_focus()


func _focalisable(candidat: Variant) -> bool:
	if not is_instance_valid(candidat) or not candidat is Control:
		return false
	var c: Control = candidat
	return c.is_inside_tree() and c.is_visible_in_tree() and c.focus_mode != Control.FOCUS_NONE


## Clé de l'élément focalisé (ou de son parent marqué) dans la page.
func _cle_de(c: Control) -> String:
	var noeud: Node = c
	while noeud != null and noeud != _page:
		if noeud.has_meta("cle"):
			return String(noeud.get_meta("cle"))
		noeud = noeud.get_parent()
	return ""


func _lancer_assistant() -> void:
	_mode_assistant = true
	_historique.clear()
	_fermer_tiroir(false)
	_appliquer_apparence()
	_ouvrir({"page": "assistant", "parametres": {}}, "")


# Fin de scan : les pages qui montrent des jeux se redessinent, focus conservé.
func _sur_bibliotheque() -> void:
	if _mode_assistant or _actuelle.is_empty() or not _actuelle["page"] in PAGES_BIBLIOTHEQUE:
		return
	var focus: Control = get_viewport().gui_get_focus_owner()
	var dans_page: bool = focus != null and _page != null and _page.is_ancestor_of(focus)
	_ouvrir(_actuelle, _cle_de(focus), dans_page)


# --- Tiroir (format tactile) ---

func _ouvrir_tiroir() -> void:
	_tiroir.visible = true
	_barre.bouton_actif().grab_focus()


func _fermer_tiroir(rendre_focus: bool = true) -> void:
	if not _tiroir.visible:
		return
	_tiroir.visible = false
	if rendre_focus:
		_entrer_dans_page()


func _sur_voile(event: InputEvent) -> void:
	if (event is InputEventMouseButton and (event as InputEventMouseButton).pressed) \
			or (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed):
		_fermer_tiroir()


# Tiroir ouvert : les flèches ne doivent pas atteindre la page cachée dessous.
func _garder_dans_tiroir(event: InputEvent, focus: Control) -> void:
	if not _barre.is_ancestor_of(focus):
		_barre.bouton_actif().grab_focus()
	var directions: Array = [["ui_up", SIDE_TOP], ["ui_down", SIDE_BOTTOM], ["ui_left", SIDE_LEFT], ["ui_right", SIDE_RIGHT]]
	for d: Array in directions:
		if event.is_action_pressed(d[0], true):
			var voisin: Control = focus.find_valid_focus_neighbor(d[1])
			if voisin == null or not _barre.is_ancestor_of(voisin):
				get_viewport().set_input_as_handled()
			return


# --- Divers ---

func _suivre_appareil(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		_aide.definir_appareil("manette")
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5:
		_aide.definir_appareil("manette")
	elif event is InputEventKey:
		_aide.definir_appareil("clavier")


func _basculer_plein_ecran() -> void:
	var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(TAILLE_FENETRE)
		var ecran: int = DisplayServer.window_get_current_screen()
		var position_ecran: Vector2i = DisplayServer.screen_get_position(ecran)
		DisplayServer.window_set_position(position_ecran + (DisplayServer.screen_get_size(ecran) - TAILLE_FENETRE) / 2)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
