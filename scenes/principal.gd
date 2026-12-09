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
	"profils": preload("res://scenes/profils.tscn"),
	"statistiques": preload("res://scenes/statistiques.tscn"),
}
# Pages qui affichent la bibliothèque : rechargées quand elle change (fin de scan).
const PAGES_BIBLIOTHEQUE: Array[String] = ["accueil", "consoles", "liste_jeux", "recherche"]
const SCENE_BARRE: PackedScene = preload("res://composants/barre_laterale.tscn")
const SCENE_AIDE: PackedScene = preload("res://composants/aide_manette.tscn")
const TAILLE_FENETRE: Vector2i = Vector2i(1280, 720)
const LARGEUR_TIROIR: float = 340.0
## Hauteur logique de l'interface : celle de la maquette (1536 × 1060).
const HAUTEUR_BASE: float = 1060.0
## Taille physique minimale d'un point logique sur mobile (tablette 14,6" : 0,18 mm).
const TAILLE_POINT_MM: float = 0.095

var _sons: SonsInterface
var _historique: Array[Dictionary] = []
var _actuelle: Dictionary = {}
var _page: Page
var _format: String = ""
var _dernier_focus: Control
var _dernier_focus_page: Control

var _barre_haute: PanelContainer
var _bouton_menu: Button
var _titre_haut: Label
var _fil: HBoxContainer
var _bouton_recherche: Button
var _raccourci: PanelContainer
var _bouton_theme: Button
var _corps: HBoxContainer
var _fond_degrade: TextureRect
var _halo: TextureRect
var _fond_console: TextureRect
var _musique: AudioStreamPlayer
## Console dont l'ambiance est appliquée ("" : aucune) et musique en cours.
var _ambiance_console: String = A_REFAIRE
var _musique_chemin: String = ""
var _zone: Control
var _barre: BarreLaterale
var _aide: AideManette
var _tiroir: Control
# Assistant de premier lancement : pas de barre latérale, pas d'échappatoire.
var _mode_assistant: bool = false
# « Qui joue ? » : plein écran aussi ; on n'en sort qu'en choisissant un profil.
var _mode_profils: bool = false
var _profils_depuis_barre: bool = false

# Écran « partie en cours » et message d'erreur : ils recouvrent tout et
# gardent le focus tant qu'ils sont affichés.
var _ecran_partie: PanelContainer
var _partie_titre: Label
var _partie_detail: Label
var _partie_duree: Label
var _bouton_arret: Button
var _arret_demande_ms: int = 0
var _horloge: Timer
var _cle_avant_partie: String = ""
var _alerte: Control
var _alerte_cadre: PanelContainer
var _alerte_titre: Label
var _alerte_texte: Label
var _bouton_alerte: Button
var _bouton_regler: Button
var _bouton_bios: Button
var _bouton_maj: Button
var _boutons_alerte: HBoxContainer
## Version déjà annoncée pendant cette session (une seule annonce par version).
var _maj_annoncee: String = ""
## Console du jeu qui n'a pas pu se lancer.
var _console_alerte: String = ""
# Économiseur d'écran : démarre après Config.veille_minutes sans rien toucher.
var _economiseur: Economiseur
var _derniere_action_ms: int = 0


func _ready() -> void:
	# Android : l'accès à tous les fichiers (ROMs, BIOS) se demande à l'utilisateur.
	if OS.get_name() == "Android":
		OS.request_permissions()
	_construire()
	Config.theme_change.connect(_sur_apparence)
	Config.format_change.connect(_sur_apparence)
	get_viewport().gui_focus_changed.connect(_sur_focus)
	get_viewport().size_changed.connect(_adapter_largeur)
	Bibliotheque.bibliotheque_changee.connect(_sur_bibliotheque)
	Config.consoles_changees.connect(_sur_bibliotheque)
	# Image de console ou réglage de musique changés : l'ambiance se refait.
	Config.consoles_changees.connect(_reprendre_ambiance)
	Config.ambiance_changee.connect(_reprendre_ambiance)
	Bibliotheque.collections_changees.connect(_sur_collections)
	Profils.profils_modifies.connect(_sur_profils_modifies)
	Lanceur.partie_lancee.connect(_sur_partie_lancee)
	Lanceur.partie_terminee.connect(_sur_partie_terminee)
	Lanceur.lancement_echoue.connect(_sur_lancement_echoue)
	MiseAJour.etat_change.connect(_annoncer_maj)
	_sons = SonsInterface.new()
	add_child(_sons)
	_appliquer_apparence()
	if Config.est_configure():
		_synchro_auto()
		_scan_au_demarrage()
		if Profils.doit_choisir():
			_ouvrir_profils(false)
		else:
			_ouvrir({"page": "accueil", "parametres": {}}, "")
			_ouvrir_raccourci()
			_quoi_de_neuf.call_deferred()
	else:
		_lancer_assistant()
	Journal.info("Interface prête (format %s)" % _format)


# --- Économiseur d'écran ---

## Une vraie action de l'utilisateur (pas un stick au repos ni un frôlement de souris).
static func _est_une_action(event: InputEvent) -> bool:
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton \
			or event is InputEventScreenTouch or event is InputEventScreenDrag:
		return event.is_pressed() or event is InputEventScreenDrag
	if event is InputEventJoypadMotion:
		return absf((event as InputEventJoypadMotion).axis_value) > 0.5
	if event is InputEventMouseMotion:
		return (event as InputEventMouseMotion).relative.length() > 4.0
	return false


func _surveiller_veille() -> void:
	if _economiseur.visible or Config.veille_minutes <= 0:
		return
	if _derniere_action_ms == 0:
		_derniere_action_ms = Time.get_ticks_msec()
	# Ni pendant une partie, ni dans l'assistant, ni par-dessus un message.
	if _ecran_partie.visible or _alerte.visible or _mode_assistant or Lanceur.en_cours():
		_derniere_action_ms = Time.get_ticks_msec()
		return
	if Time.get_ticks_msec() - _derniere_action_ms >= Config.veille_minutes * 60000:
		if not _economiseur.demarrer():
			_derniere_action_ms = Time.get_ticks_msec()


func _process(delta: float) -> void:
	_surveiller_veille()
	# Gardien du focus : si l'élément focalisé disparaît, on le replace aussitôt.
	if get_viewport().gui_get_focus_owner() == null:
		_retablir_focus()
	_defiler_au_stick(delta, _axe_stick_droit() if get_window().has_focus() else 0.0)
	_glisser_sur_lancee(delta)
	_garder_champ_visible()


# --- Clavier à l'écran ---
# Sur mobile, le clavier s'affiche par-dessus l'appli et cachait le champ en
# cours de saisie. Tant qu'il est ouvert, toute l'interface remonte juste assez
# pour que le champ reste visible au-dessus.

var _decalage_clavier: float = 0.0


func _garder_champ_visible() -> void:
	if not OS.has_feature("mobile"):
		return
	var voulu: float = 0.0
	var focus: Control = get_viewport().gui_get_focus_owner()
	var clavier_px: int = DisplayServer.virtual_keyboard_get_height()
	if clavier_px > 0 and (focus is LineEdit or focus is TextEdit) and get_window().size.y > 0:
		var hauteur_vue: float = get_viewport_rect().size.y
		var haut_clavier: float = hauteur_vue - clavier_px * hauteur_vue / float(get_window().size.y)
		var rect: Rect2 = focus.get_global_rect()
		# Place d'origine du champ, sans le décalage déjà appliqué.
		var haut: float = rect.position.y + _decalage_clavier
		# Une grande zone de texte : on en montre le haut, là où l'on écrit.
		var bas: float = haut + minf(rect.size.y, 160.0 * Config.palette().echelle)
		voulu = clampf(bas + 12.0 * Config.palette().echelle - haut_clavier, 0.0, haut)
	if absf(voulu - _decalage_clavier) >= 1.0:
		_decalage_clavier = voulu
		offset_top = -voulu
		offset_bottom = -voulu


# --- Défilement au doigt ---
# Godot ne fait pas défiler une zone quand le doigt glisse sur un bouton : le
# bouton garde le toucher et s'active au relâcher. Une grande vignette qui
# remplit l'écran devenait impossible à quitter. On fait donc défiler nous-mêmes
# et, dès que le doigt glisse, l'appui en cours est annulé.

## Distance (points d'interface) au-delà de laquelle un toucher devient un glissement.
const SEUIL_GLISSEMENT: float = 10.0
## Appareil des événements souris imités à partir du toucher.
const APPAREIL_IMITE: int = -1

var _doigt_zone: ScrollContainer
var _doigt_depart: Vector2
var _doigt_glisse: bool = false
var _lancee: float = 0.0
var _lancee_zone: ScrollContainer


## Traite le toucher ; vrai si l'événement est consommé (glissement en cours).
func _defiler_au_doigt(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		var toucher := event as InputEventScreenTouch
		if toucher.index != 0:
			return false
		if toucher.pressed:
			_lancee = 0.0
			_doigt_zone = _zone_sous(toucher.position)
			_doigt_depart = toucher.position
			_doigt_glisse = false
			return false
		var glissait: bool = _doigt_glisse
		_lancee_zone = _doigt_zone if glissait else null
		_doigt_zone = null
		_doigt_glisse = false
		return glissait
	if event is InputEventScreenDrag:
		var glisse := event as InputEventScreenDrag
		if glisse.index != 0 or not is_instance_valid(_doigt_zone):
			return false
		if not _doigt_glisse:
			if absf(glisse.position.y - _doigt_depart.y) < SEUIL_GLISSEMENT * Config.palette().echelle:
				return false
			_doigt_glisse = true
			_annuler_appui.call_deferred()
		_doigt_zone.scroll_vertical -= roundi(glisse.relative.y)
		_lancee = -glisse.velocity.y
		return true
	# Pendant un glissement, la souris imitée ne doit rien activer.
	return _doigt_glisse and event.device == APPAREIL_IMITE \
		and (event is InputEventMouseButton or event is InputEventMouseMotion)


# Le bouton qui a reçu l'appui le voit relâché loin de lui : il ne s'active pas.
func _annuler_appui() -> void:
	var loin := Vector2(-10000, -10000)
	var mouvement := InputEventMouseMotion.new()
	mouvement.position = loin
	mouvement.global_position = loin
	get_viewport().push_input(mouvement)
	var lacher := InputEventMouseButton.new()
	lacher.button_index = MOUSE_BUTTON_LEFT
	lacher.pressed = false
	lacher.position = loin
	lacher.global_position = loin
	get_viewport().push_input(lacher)


# La zone continue sur sa lancée après le lâcher, en ralentissant.
func _glisser_sur_lancee(delta: float) -> void:
	if absf(_lancee) < 30.0 or not is_instance_valid(_lancee_zone):
		_lancee = 0.0
		return
	_lancee_zone.scroll_vertical += roundi(_lancee * delta)
	_lancee *= pow(0.04, delta)


# Zone défilante la plus profonde sous le doigt.
func _zone_sous(point: Vector2) -> ScrollContainer:
	var meilleure: ScrollContainer = null
	for noeud: Node in find_children("*", "ScrollContainer", true, false):
		var zone := noeud as ScrollContainer
		if zone.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED or not zone.is_visible_in_tree():
			continue
		if not zone.get_global_rect().has_point(point):
			continue
		if meilleure == null or meilleure.is_ancestor_of(zone):
			meilleure = zone
	return meilleure


# --- Stick droit : défilement ---
# Le stick droit fait défiler la zone qui contient le focus (la page, ou un
# menu ouvert par-dessus) sans changer la sélection. Au relâchement, la
# sélection passe sur l'élément visible le plus proche : A agit sur ce qu'on
# voit, et le focus ne reste jamais hors de l'écran.

const ZONE_MORTE_STICK: float = 0.2
## Pixels d'interface par seconde, stick à fond.
const VITESSE_STICK: float = 2200.0

var _zone_stick: ScrollContainer
var _reste_stick: float = 0.0


# Plusieurs manettes branchées : la plus inclinée l'emporte.
func _axe_stick_droit() -> float:
	var axe: float = 0.0
	for appareil: int in Input.get_connected_joypads():
		var valeur: float = Input.get_joy_axis(appareil, JOY_AXIS_RIGHT_Y)
		if absf(valeur) > absf(axe):
			axe = valeur
	return axe


func _defiler_au_stick(delta: float, axe: float) -> void:
	var actif: bool = absf(axe) >= ZONE_MORTE_STICK \
		and not (is_instance_valid(_ecran_partie) and _ecran_partie.visible) \
		and not (is_instance_valid(_alerte) and _alerte.visible)
	if not actif:
		if is_instance_valid(_zone_stick):
			_focaliser_visible(_zone_stick)
		_zone_stick = null
		_reste_stick = 0.0
		return
	if not is_instance_valid(_zone_stick):
		_zone_stick = _zone_a_defiler()
		if _zone_stick == null:
			return
	# Courbe douce : précis près du centre, rapide à fond.
	var force: float = (absf(axe) - ZONE_MORTE_STICK) / (1.0 - ZONE_MORTE_STICK)
	_reste_stick += signf(axe) * force * force * VITESSE_STICK * Config.palette().echelle * delta
	var pas: int = int(_reste_stick)
	if pas != 0:
		_reste_stick -= pas
		_zone_stick.scroll_vertical += pas


# Zone défilante la plus proche du focus, sinon celle de la page.
func _zone_a_defiler() -> ScrollContainer:
	var noeud: Node = get_viewport().gui_get_focus_owner()
	while noeud != null:
		if noeud is ScrollContainer and (noeud as ScrollContainer).vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
			return noeud
		noeud = noeud.get_parent()
	if is_instance_valid(_page):
		for zone: Node in _page.find_children("*", "ScrollContainer", true, false):
			if (zone as ScrollContainer).vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED and (zone as Control).is_visible_in_tree():
				return zone
	return null


# Le focus est sorti de la vue : il passe sur l'élément entièrement visible
# le plus proche de son ancienne place.
func _focaliser_visible(zone: ScrollContainer) -> void:
	var focus: Control = get_viewport().gui_get_focus_owner()
	var vue: Rect2 = zone.get_global_rect()
	if focus != null and zone.is_ancestor_of(focus) and vue.encloses(focus.get_global_rect()):
		return
	if focus != null and not zone.is_ancestor_of(focus):
		return
	var repere: Vector2 = focus.get_global_rect().get_center() if focus != null else vue.get_center()
	var meilleur: Control = null
	var distance: float = INF
	for c: Node in zone.find_children("*", "Control", true, false):
		var candidat: Control = c as Control
		if candidat.focus_mode != Control.FOCUS_ALL or not candidat.is_visible_in_tree():
			continue
		var rect: Rect2 = candidat.get_global_rect()
		if not vue.encloses(rect):
			continue
		var d: float = rect.get_center().distance_squared_to(repere)
		if d < distance:
			distance = d
			meilleur = candidat
	if meilleur != null:
		# La page ne doit pas se recadrer : l'utilisateur vient de choisir la vue.
		Page.suspendre_cadrage()
		meilleur.grab_focus()


## Délai au-delà duquel une fermeture bloquée est forcée.
const DELAI_FERMETURE_MS: int = 4000
# Statique : le fil de garde doit survivre à la libération de la scène.
static var _garde_fermeture: Thread = null
static var _fermeture_finie: bool = false


## Ferme l'appli. Tout est déjà enregistré au fil de l'eau ; un fil de garde
## force l'arrêt si la fermeture du moteur reste bloquée (fenêtre figée).
func quitter() -> void:
	Journal.info("Fermeture demandée")
	if _garde_fermeture == null:
		_garde_fermeture = Thread.new()
		_garde_fermeture.start(_forcer_fermeture.bind(OS.get_process_id()))
	get_tree().quit()


# Attend par petites tranches : si la fermeture aboutit, le fil s'arrête de lui-même.
static func _forcer_fermeture(pid: int) -> void:
	var limite: int = Time.get_ticks_msec() + DELAI_FERMETURE_MS
	while Time.get_ticks_msec() < limite:
		if _fermeture_finie:
			return
		OS.delay_msec(50)
	OS.kill(pid)


func _notification(what: int) -> void:
	# Croix de la fenêtre ou Alt+F4 : même chemin que le bouton Quitter.
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quitter()
	# Dernière étape côté scène : la fermeture n'a pas bloqué, on libère le fil de garde.
	# Android : AegisFE rouvert par un raccourci de jeu épinglé.
	elif what == NOTIFICATION_APPLICATION_RESUMED and not _mode_profils and not _mode_assistant:
		_ouvrir_raccourci()
	elif what == NOTIFICATION_PREDELETE and _garde_fermeture != null:
		_fermeture_finie = true
		_garde_fermeture.wait_to_finish()
		_garde_fermeture = null


func _input(event: InputEvent) -> void:
	if _est_une_action(event):
		_derniere_action_ms = Time.get_ticks_msec()
		# Économiseur affiché : la touche le referme et ne fait rien d'autre.
		if _economiseur.visible:
			get_viewport().set_input_as_handled()
			_economiseur.arreter()
			return
	elif _economiseur.visible:
		get_viewport().set_input_as_handled()
		return
	_suivre_appareil(event)
	if event.is_action_pressed("ui_accept"):
		_sons.jouer("valider")
	elif event.is_action_pressed("ui_cancel"):
		_sons.jouer("retour")
	if event.is_action_pressed("plein_ecran"):
		get_viewport().set_input_as_handled()
		_basculer_plein_ecran()
		return
	if _alerte.visible or _ecran_partie.visible:
		_filtrer_recouvrement(event)
		return
	if _defiler_au_doigt(event):
		get_viewport().set_input_as_handled()
		return

	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus == null:
		return
	if _tiroir.visible:
		_garder_dans_tiroir(event, focus)
		return
	if event.is_action_pressed("recherche") and not _plein_ecran():
		get_viewport().set_input_as_handled()
		if _actuelle.get("page", "") != "recherche":
			_depuis_barre("rechercher")
		return
	if _format == "tactile" or _plein_ecran():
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
	# Haut / bas ne font pas sortir de la page : le voisin le plus proche peut
	# être Paramètres ou Quitter, en bas de la barre latérale.
	elif (event.is_action_pressed("ui_down", true) or event.is_action_pressed("ui_up", true)) \
			and _page != null and _page.is_ancestor_of(focus) and not focus is TextEdit:
		var cote: Side = SIDE_BOTTOM if event.is_action("ui_down") else SIDE_TOP
		var voisin_vertical: Control = focus.find_valid_focus_neighbor(cote)
		if voisin_vertical != null and not _page.is_ancestor_of(voisin_vertical):
			get_viewport().set_input_as_handled()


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
	# Fond de la maquette : dégradé oblique et halo bleuté en bas à droite.
	_fond_degrade = TextureRect.new()
	_fond_degrade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fond_degrade.stretch_mode = TextureRect.STRETCH_SCALE
	_fond_degrade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fond.add_child(_fond_degrade)
	_halo = TextureRect.new()
	_halo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_halo.stretch_mode = TextureRect.STRETCH_SCALE
	_halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fond.add_child(_halo)
	# Ambiance de console : image discrète par-dessus le dégradé, halo teinté.
	_fond_console = TextureRect.new()
	_fond_console.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fond_console.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_fond_console.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fond_console.modulate.a = 0.0
	fond.add_child(_fond_console)
	_musique = AudioStreamPlayer.new()
	_musique.volume_db = -80.0
	add_child(_musique)
	# Une vidéo avec le son (fiche du jeu) met la musique en pause.
	var veille := Timer.new()
	veille.wait_time = 0.5
	veille.autostart = true
	veille.timeout.connect(_surveiller_videos)
	add_child(veille)

	var racine := VBoxContainer.new()
	racine.add_theme_constant_override("separation", 0)
	fond.add_child(racine)

	_corps = HBoxContainer.new()
	_corps.add_theme_constant_override("separation", 0)
	_corps.size_flags_vertical = Control.SIZE_EXPAND_FILL
	racine.add_child(_corps)

	_barre = SCENE_BARRE.instantiate()
	_barre.entree_choisie.connect(_depuis_barre)
	_corps.add_child(_barre)

	var droite := VBoxContainer.new()
	droite.add_theme_constant_override("separation", 0)
	droite.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_corps.add_child(droite)

	# Barre haute (66 px) : fil d'Ariane ou devise (titre de page en tactile),
	# recherche, thème.
	_barre_haute = PanelContainer.new()
	droite.add_child(_barre_haute)
	var ligne_haute := HBoxContainer.new()
	ligne_haute.add_theme_constant_override("separation", 10)
	_barre_haute.add_child(ligne_haute)
	_bouton_menu = Button.new()
	_bouton_menu.icon = preload("res://icones/menu.svg")
	_bouton_menu.tooltip_text = tr("Menu")
	_bouton_menu.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bouton_menu.pressed.connect(_ouvrir_tiroir)
	ligne_haute.add_child(_bouton_menu)
	_titre_haut = Label.new()
	_titre_haut.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_titre_haut.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_titre_haut.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_titre_haut.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ligne_haute.add_child(_titre_haut)
	_fil = HBoxContainer.new()
	_fil.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ligne_haute.add_child(_fil)
	# Souris et toucher seulement : à la manette, Y ouvre la recherche et le
	# thème se règle dans les Paramètres ; le focus reste ainsi entre barre et page.
	_bouton_recherche = Button.new()
	_bouton_recherche.theme_type_variation = "ChampRecherche"
	_bouton_recherche.icon = preload("res://icones/rechercher.svg")
	_bouton_recherche.text = tr("Rechercher un jeu")
	_bouton_recherche.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_bouton_recherche.focus_mode = Control.FOCUS_NONE
	_bouton_recherche.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bouton_recherche.pressed.connect(_depuis_barre.bind("rechercher"))
	_raccourci = PanelContainer.new()
	_raccourci.theme_type_variation = "Touche"
	_raccourci.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	_raccourci.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_raccourci.grow_vertical = Control.GROW_DIRECTION_BOTH
	_raccourci.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var touche := Label.new()
	touche.theme_type_variation = "TexteTouche"
	touche.text = "Ctrl K"
	touche.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_raccourci.add_child(touche)
	_bouton_recherche.add_child(_raccourci)
	ligne_haute.add_child(_bouton_recherche)
	_bouton_theme = Button.new()
	_bouton_theme.theme_type_variation = "BoutonIcone"
	_bouton_theme.icon = preload("res://icones/theme.svg")
	_bouton_theme.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bouton_theme.expand_icon = true
	_bouton_theme.tooltip_text = tr("Passer au thème suivant")
	_bouton_theme.focus_mode = Control.FOCUS_NONE
	_bouton_theme.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bouton_theme.pressed.connect(_theme_suivant)
	ligne_haute.add_child(_bouton_theme)

	# Les cartes agrandies ne débordent pas sur la barre latérale.
	_zone = Control.new()
	_zone.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_zone.clip_contents = true
	droite.add_child(_zone)

	# Rappel des touches sous la page, à droite, comme le pied de la maquette.
	_aide = SCENE_AIDE.instantiate()
	droite.add_child(_aide)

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

	_construire_ecran_partie()
	_construire_alerte()
	_economiseur = Economiseur.new()
	add_child(_economiseur)


func _construire_ecran_partie() -> void:
	_ecran_partie = PanelContainer.new()
	_ecran_partie.theme_type_variation = "Fond"
	_ecran_partie.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ecran_partie.visible = false
	add_child(_ecran_partie)
	var centre := CenterContainer.new()
	_ecran_partie.add_child(centre)
	var colonne := VBoxContainer.new()
	colonne.alignment = BoxContainer.ALIGNMENT_CENTER
	centre.add_child(colonne)
	var surtitre := Label.new()
	surtitre.theme_type_variation = "Surtitre"
	surtitre.text = tr("Partie en cours").to_upper()
	surtitre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(surtitre)
	_partie_titre = _libelle_centre(colonne, "Titre")
	_partie_detail = _libelle_centre(colonne, "TexteSecondaire")
	_partie_duree = _libelle_centre(colonne, "SousTitre")
	var aide: Label = _libelle_centre(colonne, "TexteSecondaire")
	if OS.get_name() == "Android":
		aide.text = tr("AegisFE attend la fin de la partie : quittez l'émulateur pour revenir ici.")
	else:
		aide.text = tr("AegisFE attend la fin de la partie : quittez l'émulateur, ou maintenez Select + Start sur la manette, pour revenir ici.")
	var espace := Control.new()
	espace.custom_minimum_size = Vector2(0, 16)
	colonne.add_child(espace)
	_bouton_arret = Button.new()
	_bouton_arret.theme_type_variation = "BoutonDiscret"
	_bouton_arret.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bouton_arret.pressed.connect(_demander_arret)
	colonne.add_child(_bouton_arret)
	_horloge = Timer.new()
	_horloge.wait_time = 1.0
	_horloge.timeout.connect(_actualiser_partie)
	add_child(_horloge)


func _construire_alerte() -> void:
	_alerte = Control.new()
	_alerte.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_alerte.visible = false
	add_child(_alerte)
	var voile := Panel.new()
	voile.theme_type_variation = "Voile"
	voile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_alerte.add_child(voile)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_alerte.add_child(centre)
	_alerte_cadre = PanelContainer.new()
	_alerte_cadre.theme_type_variation = "Encadre"
	centre.add_child(_alerte_cadre)
	var colonne := VBoxContainer.new()
	_alerte_cadre.add_child(colonne)
	_alerte_titre = Label.new()
	_alerte_titre.theme_type_variation = "SousTitre"
	_alerte_titre.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	colonne.add_child(_alerte_titre)
	_alerte_texte = Label.new()
	_alerte_texte.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_alerte_texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	colonne.add_child(_alerte_texte)
	# Erreur de lancement : de quoi la régler tout de suite (émulateur, BIOS).
	var boutons := HBoxContainer.new()
	boutons.alignment = BoxContainer.ALIGNMENT_END
	boutons.add_theme_constant_override("separation", 12)
	colonne.add_child(boutons)
	_bouton_regler = Button.new()
	_bouton_regler.theme_type_variation = "BoutonDoux"
	_bouton_regler.text = tr("Régler l'émulateur")
	_bouton_regler.pressed.connect(func() -> void:
		_fermer_alerte()
		_aller_vers("parametres", {"onglet": "emulateurs"}, "exe_" + _console_alerte))
	boutons.add_child(_bouton_regler)
	_bouton_bios = Button.new()
	_bouton_bios.theme_type_variation = "BoutonDoux"
	_bouton_bios.text = tr("Ouvrir le dossier des BIOS")
	_bouton_bios.pressed.connect(func() -> void:
		var dossier: String = Config.dossier_bios
		if not dossier.is_empty():
			DirAccess.make_dir_recursive_absolute(dossier)
			OS.shell_open(ProjectSettings.globalize_path(dossier)))
	boutons.add_child(_bouton_bios)
	# Nouvelle version : l'installer d'ici, sans aller la chercher dans À propos.
	_bouton_maj = Button.new()
	_bouton_maj.theme_type_variation = "BoutonAccent"
	_bouton_maj.set_meta("cle", "alerte_maj")
	_bouton_maj.pressed.connect(func() -> void:
		# Le focus rendu à la fermeture va au bouton de la page À propos.
		_cle_avant_partie = "maj_installer"
		_fermer_alerte()
		_aller_vers("parametres", {"onglet": "a_propos"}, "maj_installer")
		MiseAJour.installer())
	boutons.add_child(_bouton_maj)
	_bouton_alerte = Button.new()
	_bouton_alerte.theme_type_variation = "BoutonAccent"
	_bouton_alerte.text = tr("Compris")
	_bouton_alerte.pressed.connect(_fermer_alerte)
	boutons.add_child(_bouton_alerte)
	_boutons_alerte = boutons


func _libelle_centre(parent: Control, variation: String) -> Label:
	var l := Label.new()
	l.theme_type_variation = variation
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l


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

	_barre_haute.visible = not _plein_ecran()
	_barre.visible = not _plein_ecran()
	var e: float = p.echelle
	# Barre haute de la maquette : 66 px, fond translucide, filet bas.
	var style_haut := StyleBoxFlat.new()
	style_haut.bg_color = Color(p.fond, 0.81)
	style_haut.border_width_bottom = 1
	style_haut.border_color = Color(p.texte_secondaire.darkened(0.1), 0.17)
	_barre_haute.add_theme_stylebox_override("panel", style_haut)
	_barre_haute.custom_minimum_size.y = (56 if tactile else 66) * e
	_bouton_menu.visible = tactile
	_bouton_menu.custom_minimum_size = Vector2(56, 56) * e
	_bouton_recherche.custom_minimum_size = Vector2((220 if tactile else 244) * e, (52 if tactile else 39) * e)
	_raccourci.visible = not tactile
	_raccourci.offset_right = -10 * e
	_bouton_theme.visible = not tactile
	_bouton_theme.custom_minimum_size = Vector2(39, 39) * e
	_bouton_theme.add_theme_constant_override("icon_max_width", roundi(19 * e))
	_fond_degrade.texture = FabriqueTheme.degrade(PackedColorArray([p.fond, p.fond.lerp(p.surface, 0.45)]), PackedFloat32Array([0.35, 1.0]), 154.0)
	var lueur := Gradient.new()
	lueur.offsets = PackedFloat32Array([0.0, 0.42])
	var bleu: Color = p.surface_2.lerp(p.lueur, 0.7)
	lueur.colors = PackedColorArray([bleu, Color(bleu, 0.0)])
	var halo := GradientTexture2D.new()
	halo.gradient = lueur
	halo.fill = GradientTexture2D.FILL_RADIAL
	halo.fill_from = Vector2(0.87, 0.68)
	halo.fill_to = Vector2(0.87 + 1.1, 0.68)
	_halo.texture = halo
	# Changement de thème : l'ambiance de la console en cours se refait par-dessus.
	if _ambiance_console != A_REFAIRE:
		_reprendre_ambiance()
	_adapter_largeur()
	_actualiser_titre_haut()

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


# L'échelle suit la hauteur de la fenêtre (1060 px logiques, la maquette) et la
# largeur logique suit la fenêtre : une fenêtre étroite ou un écran en portrait
# réorganise les blocs (paliers de la maquette) au lieu de tout rapetisser.
# Godot n'a pas ce mode d'étirement : on recalcule la taille de base.
func _caler_echelle() -> void:
	var fenetre: Vector2i = get_window().size
	if fenetre.x <= 0 or fenetre.y <= 0:
		return
	var hauteur: float = HAUTEUR_BASE
	# Sur un petit écran mobile (téléphone), 1060 points logiques rendraient le
	# texte illisible : on garde au moins TAILLE_POINT_MM par point, comme sur tablette.
	if OS.has_feature("mobile"):
		var dpi: int = DisplayServer.screen_get_dpi()
		if dpi > 0:
			var hauteur_mm: float = fenetre.y / float(dpi) * 25.4
			hauteur = clampf(hauteur_mm / TAILLE_POINT_MM, 360.0, HAUTEUR_BASE)
	var base := Vector2i(maxi(320, roundi(fenetre.x * hauteur / fenetre.y)), roundi(hauteur))
	if get_window().content_scale_size != base:
		get_window().content_scale_size = base


# Règles de largeur de la maquette : sous 1110 px, barre latérale de 180 px et
# marges de 19 px ; au-delà, 228 px et 30 px. La gouttière de défilement des
# pages (15 px) s'ajoute à droite pour que la barre haute reste alignée dessus.
func _adapter_largeur() -> void:
	_caler_echelle()
	if _barre == null:
		return
	var e: float = Config.palette().echelle
	var largeur: float = get_viewport_rect().size.x
	_barre.definir_etroite(largeur < 1110.0)
	var m: float = FabriqueTheme.marge_page(largeur)
	_barre_haute.add_theme_stylebox_override("panel", _style_marges(_barre_haute.get_theme_stylebox("panel"), m * e, (m + FabriqueTheme.GOUTTIERE) * e))
	_aide.definir_marges(m * e, (m + FabriqueTheme.GOUTTIERE) * e)


func _style_marges(style: StyleBox, gauche: float, droite: float) -> StyleBox:
	var copie: StyleBox = style.duplicate() as StyleBox
	copie.content_margin_left = gauche
	copie.content_margin_right = droite
	return copie


# --- Navigation ---

func _depuis_barre(entree: String) -> void:
	if entree == "quitter":
		quitter()
		return
	if entree == "profil":
		_ouvrir_profils(true)
		return
	_historique.clear()
	_fermer_tiroir(false)
	if entree.begins_with("console:"):
		_ouvrir({"page": "liste_jeux", "parametres": {"console": entree.trim_prefix("console:")}}, "")
		return
	if entree.begins_with("collection:"):
		_ouvrir({"page": "liste_jeux", "parametres": {"collection": "perso", "id": entree.trim_prefix("collection:")}}, "")
		return
	match entree:
		"rechercher":
			_ouvrir({"page": "recherche", "parametres": {}}, "")
		"favoris", "recents", "a_terminer":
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
	if page == "profils":
		_ouvrir_profils(true)
		return
	if page == "profil_choisi":
		_fermer_profils(params)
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
	_sons.taire()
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
	_appliquer_ambiance(_cle_ambiance(_actuelle))
	_barre.definir_active(_entree_barre(_actuelle))
	_actualiser_titre_haut()
	if focaliser:
		# Différé : les conteneurs doivent d'abord calculer leurs tailles
		# pour que le défilement suive l'élément focalisé.
		_focaliser_page.call_deferred(cle_focus)


func _entree_barre(entree: Dictionary) -> String:
	var params: Dictionary = entree["parametres"]
	match entree["page"]:
		"liste_jeux":
			if params.has("console"):
				return "console:" + String(params["console"])
			if params.get("collection", "") == "perso":
				return "collection:" + String(params.get("id", ""))
			if params.get("collection", "") == "introuvables":
				return "parametres"
			return params.get("collection", "consoles")
		"fiche_jeu":
			return _barre.active
		"recherche":
			return "rechercher"
		"assistant":
			return "parametres"
		"profils":
			return "profil"
		_:
			return entree["page"]


func _focaliser_page(cle: String) -> void:
	if _page == null:
		return
	# Une image plus tard : la page est mise en page, et le défilement qui suit
	# le focus se cale sur la vraie position de l'élément (pas sur une position
	# provisoire, qui l'envoyait parfois tout en bas).
	var page: Page = _page
	await get_tree().process_frame
	if _page != page or not is_instance_valid(page):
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
	if _alerte.visible:
		_bouton_alerte.grab_focus()
		return
	if _ecran_partie.visible:
		_bouton_arret.grab_focus()
		return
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
	if _plein_ecran():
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


# En tactile, la barre haute porte le titre de la page ; ailleurs, le fil
# d'Ariane de la page s'il en a un (« ‹ PlayStation 2 › Fiche du jeu »), sinon la devise.
func _actualiser_titre_haut() -> void:
	for enfant: Node in _fil.get_children():
		_fil.remove_child(enfant)
		enfant.queue_free()
	var fil: Array[Dictionary] = _page.fil_ariane() if _page != null and _format != "tactile" else ([] as Array[Dictionary])
	_fil.visible = not fil.is_empty()
	_titre_haut.visible = fil.is_empty()
	if _format == "tactile":
		_titre_haut.theme_type_variation = "SousTitre"
		_titre_haut.text = _page.titre_page() if _page != null else ""
		return
	_titre_haut.theme_type_variation = "Surtitre"
	_titre_haut.text = tr("Votre collection, à portée de main").to_upper()
	var p: Palette = Config.palette()
	var e: float = p.echelle
	_fil.add_theme_constant_override("separation", roundi(10 * e))
	for i: int in fil.size():
		var etape: Dictionary = fil[i]
		if i > 0:
			var chevron := TextureRect.new()
			chevron.texture = preload("res://icones/chevron_droite.svg")
			chevron.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			chevron.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			chevron.custom_minimum_size = Vector2(15, 15) * e
			chevron.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			chevron.modulate = p.texte_secondaire.lightened(0.15)
			_fil.add_child(chevron)
		if etape.has("page"):
			# Lien vers la page parente ; la souris seulement, comme la recherche.
			var lien := Button.new()
			lien.theme_type_variation = "Lien"
			lien.text = String(etape["texte"])
			lien.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			lien.icon = preload("res://icones/retour.svg") if i == 0 else null
			lien.focus_mode = Control.FOCUS_NONE
			lien.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			lien.pressed.connect(_sur_navigation.bind(String(etape["page"]), etape.get("parametres", {})))
			_fil.add_child(lien)
		else:
			var actuel := Label.new()
			actuel.text = String(etape["texte"])
			actuel.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			actuel.autowrap_mode = TextServer.AUTOWRAP_OFF
			actuel.add_theme_font_override("font", FabriqueTheme.police(600))
			actuel.add_theme_font_size_override("font_size", roundi(13 * e))
			actuel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_fil.add_child(actuel)


func _theme_suivant() -> void:
	var i: int = Config.THEMES.find(Config.theme_nom)
	Config.definir_theme(Config.THEMES[(i + 1) % Config.THEMES.size()])


## Écrans sans barre latérale ni barre haute : assistant et « Qui joue ? ».
func _plein_ecran() -> bool:
	return _mode_assistant or _mode_profils


## « Qui joue ? ». « retour » : B ramène à la page d'avant (ouvert depuis la barre).
func _ouvrir_profils(retour: bool) -> void:
	if retour and not _actuelle.is_empty() and not _mode_profils:
		var focus: Control = get_viewport().gui_get_focus_owner()
		_profils_depuis_barre = focus != null and _barre.is_ancestor_of(focus)
		_actuelle["cle_focus"] = _cle_de(focus)
		_historique.append(_actuelle)
	_mode_profils = true
	_fermer_tiroir(false)
	_appliquer_apparence()
	_ouvrir({"page": "profils", "parametres": {"retour": retour and not _historique.is_empty()}}, "")


# Profil choisi (ou retour) : la page d'avant, l'accueil, ou les réglages d'un nouveau profil.
func _fermer_profils(params: Dictionary) -> void:
	_mode_profils = false
	_appliquer_apparence()
	_quoi_de_neuf.call_deferred()
	if params.get("vers", "") == "parametres":
		_historique.clear()
		_ouvrir({"page": "parametres", "parametres": params}, "profil_nom_" + String(params.get("profil", "")))
		return
	if _historique.is_empty():
		_depuis_barre("accueil")
		_ouvrir_raccourci()
		return
	# Ouvert depuis la barre : le focus y revient (hors tactile, où la barre est un tiroir).
	var vers_barre: bool = _profils_depuis_barre and _format != "tactile"
	var precedente: Dictionary = _historique.pop_back()
	_ouvrir(precedente, precedente.get("cle_focus", ""), not vers_barre)
	if vers_barre:
		_barre.bouton("profil").grab_focus()


# Nom ou avatar changé : la barre latérale (profil actif) suit, focus conservé.
func _sur_profils_modifies() -> void:
	var focus: Control = get_viewport().gui_get_focus_owner()
	var dans_barre: bool = focus != null and _barre.is_ancestor_of(focus)
	_barre.reconstruire()
	if dans_barre:
		_barre.bouton_actif().grab_focus()


func _lancer_assistant() -> void:
	_mode_assistant = true
	_historique.clear()
	_fermer_tiroir(false)
	_appliquer_apparence()
	_ouvrir({"page": "assistant", "parametres": {}}, "")


# Fin de scan : les pages qui montrent des jeux se redessinent, focus conservé.
func _sur_bibliotheque() -> void:
	# Compteurs et plateformes de la barre latérale suivent la bibliothèque.
	var focus_barre: Control = get_viewport().gui_get_focus_owner()
	var dans_barre: bool = focus_barre != null and _barre.is_ancestor_of(focus_barre)
	_barre.reconstruire()
	if dans_barre:
		_barre.bouton_actif().grab_focus()
	if _plein_ecran() or _actuelle.is_empty() or not _actuelle["page"] in PAGES_BIBLIOTHEQUE:
		return
	var focus: Control = get_viewport().gui_get_focus_owner()
	var dans_page: bool = focus != null and _page != null and _page.is_ancestor_of(focus)
	_ouvrir(_actuelle, _cle_de(focus), dans_page)


# Collection créée, renommée, supprimée ou jeu ajouté : la barre suit, et la
# page de la collection se redessine (ou laisse place à l'accueil si elle a disparu).
func _sur_collections() -> void:
	var focus: Control = get_viewport().gui_get_focus_owner()
	var dans_barre: bool = focus != null and _barre.is_ancestor_of(focus)
	_barre.reconstruire()
	if dans_barre:
		_barre.bouton_actif().grab_focus()
	if _plein_ecran() or _actuelle.is_empty() or _actuelle["page"] != "liste_jeux":
		return
	var params: Dictionary = _actuelle["parametres"]
	if params.get("collection", "") != "perso":
		return
	if Bibliotheque.collection(params.get("id", "")).is_empty():
		_depuis_barre("accueil")
		return
	var cle: String = _cle_de(focus)
	if params.get("renommer", false):
		cle = "collection_nom"
	elif cle.begins_with("collection_"):
		cle = "collection_renommer"
	var dans_page: bool = focus != null and _page != null and _page.is_ancestor_of(focus)
	_ouvrir(_actuelle, cle, dans_page or cle.begins_with("collection_"))


# --- Partie en cours et messages d'erreur ---

func _sur_partie_lancee(id: String) -> void:
	_couper_musique()
	var fiche: Dictionary = Bibliotheque.jeu(id)
	var console: String = Bibliotheque.console_de(id)
	_cle_avant_partie = _cle_de(get_viewport().gui_get_focus_owner())
	_fermer_tiroir(false)
	_partie_titre.text = fiche.get("titre", "")
	_partie_detail.text = "%s · %s" % [Plateformes.nom(console), Lanceur.nom_profil(console, Lanceur.profil_du_jeu(fiche))]
	_arret_demande_ms = 0
	_actualiser_partie()
	_ecran_partie.visible = true
	_bouton_arret.grab_focus()
	_horloge.start()


func _sur_partie_terminee(_id: String, _duree_s: int) -> void:
	_reprendre_ambiance.call_deferred()
	_synchro_auto.call_deferred()
	_fin_partie()


func _sur_lancement_echoue(id: String, message_erreur: String) -> void:
	_sons.jouer("erreur")
	_sons.taire()
	if _ecran_partie.visible:
		_fin_partie()
	if _cle_avant_partie.is_empty():
		_cle_avant_partie = _cle_de(get_viewport().gui_get_focus_owner())
	_alerte_titre.text = tr("Lancement impossible")
	_alerte_texte.text = message_erreur
	_console_alerte = Bibliotheque.console_de(id)
	_bouton_regler.visible = not _console_alerte.is_empty() and not Lanceur.profils(_console_alerte).is_empty()
	var bios: Dictionary = VerifBios.verifier(_console_alerte, Config.dossier_bios) if VerifBios.catalogue().has(_console_alerte) else {}
	_bouton_bios.visible = String(bios.get("etat", "")) == "manquant" and not Config.dossier_bios.is_empty()
	_bouton_maj.visible = false
	_bouton_alerte.text = tr("Compris")
	_bouton_alerte.theme_type_variation = "BoutonAccent"
	_alerte_cadre.custom_minimum_size = Vector2(620, 0) * Config.palette().echelle
	_alerte.visible = true
	_bouton_alerte.grab_focus()


# Retour d'une partie : la page se redessine (temps de jeu, récents), focus conservé.
func _fin_partie() -> void:
	_horloge.stop()
	_ecran_partie.visible = false
	if not _actuelle.is_empty():
		_ouvrir(_actuelle, _cle_avant_partie)
	# Une mise à jour trouvée pendant la partie s'annonce au retour.
	_annoncer_maj.call_deferred()


## Nouvelle version trouvée : une fenêtre l'annonce, une fois par version et par
## lancement, jamais pendant une partie, l'assistant ou une autre alerte.
func _annoncer_maj() -> void:
	var dispo: Dictionary = MiseAJour.disponible()
	if dispo.is_empty() or String(dispo["version"]) == _maj_annoncee or MiseAJour.en_cours():
		return
	if _ecran_partie.visible or _alerte.visible or _mode_assistant or Lanceur.en_cours():
		return
	_maj_annoncee = String(dispo["version"])
	_cle_avant_partie = _cle_de(get_viewport().gui_get_focus_owner())
	_alerte_titre.text = tr("Nouvelle version d'AegisFE")
	var texte: String = tr("La version %s est disponible (vous avez la %s).") % [dispo["version"], MiseAJour.version_actuelle()]
	if MiseAJour.installable():
		texte += "\n" + tr("Elle s'installe en un appui, puis AegisFE redémarre.")
	_alerte_texte.text = texte
	_bouton_regler.visible = false
	_bouton_bios.visible = false
	_bouton_maj.visible = true
	_bouton_maj.text = tr("Installer maintenant") if MiseAJour.installable() else tr("Voir la version")
	_bouton_alerte.text = tr("Plus tard")
	_bouton_alerte.theme_type_variation = "BoutonDoux"
	_alerte_cadre.custom_minimum_size = Vector2(620, 0) * Config.palette().echelle
	_alerte.visible = true
	_bouton_maj.grab_focus()


## Après une mise à jour : les nouveautés des versions installées depuis la
## dernière ouverture, une seule fois (rien pour une toute nouvelle installation).
func _quoi_de_neuf() -> void:
	var version: String = MiseAJour.version_actuelle()
	if Config.mode_demo or Config.dossier_donnees.is_empty() or Config.version_vue == version:
		return
	if _mode_profils or _mode_assistant or _ecran_partie.visible or _alerte.visible:
		return
	var avant: String = Config.version_vue
	Config.definir_version_vue(version)
	if avant.is_empty():
		return
	var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/nouveautes.json"))
	if not lu is Dictionary:
		return
	var points: PackedStringArray = []
	for v: String in lu:
		if v.begins_with("_") or not MiseAJour.plus_recente(v, avant) or MiseAJour.plus_recente(v, version):
			continue
		for point: Variant in lu[v]:
			points.append("•  " + tr(String(point)))
	if points.is_empty():
		return
	_cle_avant_partie = _cle_de(get_viewport().gui_get_focus_owner())
	_alerte_titre.text = tr("Quoi de neuf dans la version %s") % version
	_alerte_texte.text = "\n".join(points)
	_bouton_regler.visible = false
	_bouton_bios.visible = false
	_bouton_maj.visible = false
	_bouton_alerte.text = tr("Compris")
	_bouton_alerte.theme_type_variation = "BoutonAccent"
	_alerte_cadre.custom_minimum_size = Vector2(760, 0) * Config.palette().echelle
	_alerte.visible = true
	_bouton_alerte.grab_focus()


func _deplacer_dans_alerte(sens: int) -> void:
	var visibles: Array[Button] = []
	for enfant: Node in _boutons_alerte.get_children():
		if enfant is Button and (enfant as Button).visible:
			visibles.append(enfant)
	if visibles.is_empty():
		return
	var i: int = visibles.find(get_viewport().gui_get_focus_owner())
	visibles[clampi(i + sens, 0, visibles.size() - 1) if i >= 0 else 0].grab_focus()


func _fermer_alerte() -> void:
	_alerte.visible = false
	_focaliser_page.call_deferred(_cle_avant_partie)
	_cle_avant_partie = ""
	# Une autre annonce attendait que celle-ci se ferme.
	_quoi_de_neuf.call_deferred()
	_annoncer_maj.call_deferred()


func _actualiser_partie() -> void:
	var minutes: int = floori(Lanceur.duree_en_cours() / 60.0)
	_partie_duree.text = tr("Depuis moins d'une minute") if minutes == 0 else tr("Depuis %s") % Affichage.duree(minutes * 60)
	if _arret_demande_ms > 0 and Time.get_ticks_msec() - _arret_demande_ms > 5000:
		_arret_demande_ms = 0
	# Android : impossible de fermer une autre appli ; le bouton clôt seulement
	# la session (temps de jeu compté), l'émulateur se quitte de son côté.
	if OS.get_name() == "Android":
		_bouton_arret.text = tr("Terminer la partie (compter le temps de jeu)")
	elif _arret_demande_ms > 0:
		_bouton_arret.text = tr("Confirmer : fermer l'émulateur (la progression non sauvegardée sera perdue)")
	else:
		_bouton_arret.text = tr("Forcer la fermeture de l'émulateur")


# Fermeture forcée en deux appuis espacés de moins de 5 s, pour un émulateur figé.
func _demander_arret() -> void:
	# Android : rien n'est perdu (l'émulateur reste ouvert), un seul appui suffit.
	if OS.get_name() == "Android":
		Lanceur.forcer_arret()
		return
	if _arret_demande_ms > 0:
		Lanceur.forcer_arret()
		_arret_demande_ms = 0
	else:
		_arret_demande_ms = Time.get_ticks_msec()
	_actualiser_partie()


# Tant qu'un écran recouvre l'interface, rien ne doit atteindre la page dessous.
# Pendant la partie, la manette est aussi lue par Godot : on ignore tout tant
# que la fenêtre d'AegisFE n'a pas le focus, pour ne rien déclencher en jouant.
func _filtrer_recouvrement(event: InputEvent) -> void:
	if _ecran_partie.visible and not _alerte.visible and not get_window().has_focus():
		get_viewport().set_input_as_handled()
		return
	if _alerte.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_fermer_alerte()
		return
	# Gauche / droite passent d'un bouton de l'alerte à l'autre, sans en sortir.
	if _alerte.visible and (event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right")):
		get_viewport().set_input_as_handled()
		_deplacer_dans_alerte(1 if event.is_action_pressed("ui_right") else -1)
		return
	for action: String in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_cancel", "recherche", "ui_focus_next", "ui_focus_prev"]:
		if event.is_action(action):
			get_viewport().set_input_as_handled()
			return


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
	if event is InputEventMouseMotion:
		Affichage.noter_mouvement_souris()
	elif event is InputEventJoypadButton:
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


# Synchronisation entre appareils : au démarrage et après chaque partie, si un
# dossier partagé est choisi. Le résultat va au journal, sans déranger.
func _synchro_auto() -> void:
	if Config.dossier_synchro.is_empty() or Config.mode_demo:
		return
	Synchro.synchroniser()


# --- Ambiance de console ---
# En parcourant les jeux d'une console (liste, fiche), le halo prend sa couleur,
# son image s'affiche en filigrane et sa musique (thème de l'utilisateur) joue
# tout doucement. Ailleurs, on revient au fond du thème.

const ALPHA_FOND_CONSOLE: float = 0.10
## Illustration du jeu en fond de sa fiche : un peu plus présente, effet « cinéma ».
const ALPHA_FOND_JEU: float = 0.22
## Valeur de _ambiance_console qui force la prochaine application.
const A_REFAIRE: String = "#a-refaire#"
const FONDU_AMBIANCE_S: float = 0.6


func _console_de_page(entree: Dictionary) -> String:
	var params: Dictionary = entree.get("parametres", {})
	match entree.get("page", ""):
		"liste_jeux":
			return String(params.get("console", ""))
		"fiche_jeu":
			return Bibliotheque.console_de(String(params.get("id", "")))
	return ""


func _appliquer_ambiance(cle: String) -> void:
	if cle == _ambiance_console:
		return
	_ambiance_console = cle
	# Clé « console|jeu » : sur la fiche d'un jeu, son illustration remplace l'image de la console.
	var console: String = cle.get_slice("|", 0)
	var jeu: String = cle.get_slice("|", 1) if cle.contains("|") else ""
	var p: Palette = Config.palette()
	var a: Dictionary = Ambiance.pour_console(console) if not console.is_empty() else {}
	# Halo : couleur de la console mêlée à la lueur du thème.
	var lueur := Gradient.new()
	lueur.offsets = PackedFloat32Array([0.0, 0.42])
	var teinte: Color = p.surface_2.lerp(p.lueur, 0.7)
	if not a.is_empty():
		teinte = teinte.lerp(a["couleur"], 0.55)
	lueur.colors = PackedColorArray([teinte, Color(teinte, 0.0)])
	var halo := GradientTexture2D.new()
	halo.gradient = lueur
	halo.fill = GradientTexture2D.FILL_RADIAL
	halo.fill_from = Vector2(0.87, 0.68)
	halo.fill_to = Vector2(0.87 + 1.1, 0.68)
	_halo.texture = halo
	# Image en filigrane, décodée hors du fil principal.
	var t: Tween = create_tween()
	t.tween_property(_fond_console, "modulate:a", 0.0, FONDU_AMBIANCE_S / 2.0)
	var fond: String = String(a.get("fond", ""))
	var alpha: float = ALPHA_FOND_CONSOLE
	var fanart: String = String(Bibliotheque.jeu(jeu).get("medias", {}).get("fanart", "")) if not jeu.is_empty() else ""
	if not fanart.is_empty() and FileAccess.file_exists(Config.chemin_donnees(fanart)):
		fond = Config.chemin_donnees(fanart)
		alpha = ALPHA_FOND_JEU
	if not fond.is_empty():
		Scraper.texture_fichier(fond, 1080, func(tex: Texture2D) -> void:
			if tex == null or _ambiance_console != cle:
				return
			_fond_console.texture = tex
			create_tween().tween_property(_fond_console, "modulate:a", alpha, FONDU_AMBIANCE_S))
	if a.is_empty():
		a = Ambiance.musique_menu()
	_changer_musique(String(a.get("musique", "")), float(a.get("volume", 0.35)))


func _changer_musique(chemin: String, volume: float) -> void:
	if not Config.musique_ambiance or Lanceur.en_cours():
		chemin = ""
	if chemin == _musique_chemin:
		return
	_musique_chemin = chemin
	var t: Tween = create_tween()
	if _musique.playing:
		t.tween_property(_musique, "volume_db", -60.0, FONDU_AMBIANCE_S)
		t.tween_callback(_musique.stop)
	if chemin.is_empty():
		return
	var flux: AudioStream = Ambiance.charger_musique(chemin)
	if flux == null:
		Journal.erreur("Musique illisible : %s" % chemin)
		return
	t.tween_callback(func() -> void:
		if _musique_chemin != chemin:
			return
		_musique.stream = flux
		_musique.volume_db = -60.0
		_musique.play())
	# Volume « discret » : 1,0 correspond à -12 dB.
	t.tween_property(_musique, "volume_db", linear_to_db(maxf(volume, 0.01)) - 12.0, FONDU_AMBIANCE_S * 2.0)


func _couper_musique() -> void:
	_musique_chemin = ""
	if _musique.playing:
		create_tween().tween_property(_musique, "volume_db", -60.0, 0.3).finished.connect(_musique.stop)


## Après une partie ou un changement de réglage : on réapplique l'ambiance.
func _reprendre_ambiance() -> void:
	var console: String = _ambiance_console
	if console == A_REFAIRE:
		return
	_ambiance_console = A_REFAIRE
	_appliquer_ambiance(console)


func _surveiller_videos() -> void:
	var sonore: bool = false
	for v: Node in get_tree().get_nodes_in_group("video_sonore"):
		if v is VideoStreamPlayer and (v as VideoStreamPlayer).is_playing() and (v as VideoStreamPlayer).is_visible_in_tree():
			sonore = true
			break
	if _musique.stream_paused != sonore:
		_musique.stream_paused = sonore


func _cle_ambiance(entree: Dictionary) -> String:
	var console: String = _console_de_page(entree)
	if entree.get("page", "") == "fiche_jeu" and not console.is_empty():
		return console + "|" + String(entree.get("parametres", {}).get("id", ""))
	return console


## Comme une navigation habituelle (retour possible), avec un élément à focaliser à l'arrivée.
func _aller_vers(page: String, params: Dictionary, cle_focus: String) -> void:
	_actuelle["cle_focus"] = _cle_de(get_viewport().gui_get_focus_owner())
	_historique.append(_actuelle)
	_ouvrir({"page": page, "parametres": params}, cle_focus)


# --- Raccourcis Android : un jeu épinglé ouvre directement sa fiche ---

func _ouvrir_raccourci() -> void:
	var id: String = RaccourcisAndroid.jeu_demande()
	if id.is_empty() or Bibliotheque.jeu(id).is_empty() or Lanceur.en_cours():
		return
	Journal.info("Ouverture par raccourci : %s" % id)
	_sur_navigation("fiche_jeu", {"id": id})


# --- Scan du démarrage : jeux ajoutés ou retirés depuis la dernière fois ---

func _scan_au_demarrage() -> void:
	if not Config.scan_demarrage or Config.mode_demo:
		return
	# Un peu plus tard : l'interface s'affiche d'abord, le scan ne la ralentit pas.
	await get_tree().create_timer(4.0).timeout
	if not Lanceur.en_cours():
		Bibliotheque.scanner(true)
