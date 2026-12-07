class_name BarreLaterale
extends PanelContainer
## Barre de navigation en sections (Espace, Ma collection, Plateformes) avec
## compteurs : complète (bureau/TV), réduite aux icônes (portable), ou placée
## dans le tiroir (tactile).
# Entrées : accueil, rechercher, consoles, favoris, recents, a_terminer,
# console:<id>, parametres, quitter.

signal entree_choisie(entree: String)

const LARGEUR: float = 300.0
const LARGEUR_COMPACTE: float = 88.0

var active: String = "accueil"
var _compact: bool = false
var _boutons: Dictionary = {}
var _compteurs: Dictionary = {}


func _ready() -> void:
	Bibliotheque.jeu_modifie.connect(func(_id: String) -> void: actualiser_compteurs())


func definir_compact(compact: bool) -> void:
	_compact = compact


func definir_active(entree: String) -> void:
	active = entree
	var visible_actif: String = _entree_visible(entree)
	for cle: String in _boutons:
		var b: Button = _boutons[cle]
		b.theme_type_variation = "EntreeBarreActive" if cle == visible_actif else "EntreeBarre"


func bouton_actif() -> Button:
	return _boutons.get(_entree_visible(active), _boutons.get("accueil"))


# Sans entrée pour la console (format réduit), « Toutes les consoles » la représente.
func _entree_visible(entree: String) -> String:
	if not _boutons.has(entree) and entree.begins_with("console:"):
		return "consoles"
	return entree


## Recrée le contenu, après un changement de thème, de format ou de bibliothèque.
func reconstruire() -> void:
	for enfant: Node in get_children():
		remove_child(enfant)
		enfant.queue_free()
	_boutons.clear()
	_compteurs.clear()

	var e: float = Config.palette().echelle
	theme_type_variation = "BarreLaterale"
	custom_minimum_size = Vector2((LARGEUR_COMPACTE if _compact else LARGEUR) * e, 0)

	var marge := MarginContainer.new()
	var m: int = roundi((10 if _compact else 18) * e)
	marge.add_theme_constant_override("margin_left", m)
	marge.add_theme_constant_override("margin_right", m)
	marge.add_theme_constant_override("margin_top", roundi(30 * e))
	marge.add_theme_constant_override("margin_bottom", roundi(16 * e))
	add_child(marge)

	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", roundi(4 * e))
	marge.add_child(colonne)
	colonne.add_child(_entete(e))

	# Les plateformes peuvent être nombreuses : la partie centrale défile.
	var defilement := ScrollContainer.new()
	defilement.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defilement.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	defilement.follow_focus = true
	colonne.add_child(defilement)
	var liste := VBoxContainer.new()
	liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	liste.add_theme_constant_override("separation", roundi(2 * e))
	defilement.add_child(liste)

	var ordre: Array[Button] = []
	_section(liste, tr("Espace"), e)
	ordre.append(_entree(liste, "accueil", tr("Accueil"), "accueil", e))
	ordre.append(_entree(liste, "rechercher", tr("Rechercher"), "rechercher", e))

	_section(liste, tr("Ma collection"), e)
	ordre.append(_entree(liste, "consoles", tr("Toutes les consoles"), "consoles", e))
	ordre.append(_entree(liste, "favoris", tr("Favoris"), "favoris", e))
	ordre.append(_entree(liste, "recents", tr("Récemment joués"), "recents", e))
	ordre.append(_entree(liste, "a_terminer", tr("À terminer"), "a_terminer", e))

	# En format réduit, les plateformes restent accessibles par « Toutes les consoles ».
	var consoles: Array[String] = Bibliotheque.consoles()
	if not _compact and not consoles.is_empty():
		_section(liste, tr("Plateformes"), e)
		for id: String in consoles:
			ordre.append(_entree(liste, "console:" + id, Plateformes.nom(id), "", e, Plateformes.couleur(id)))

	# Pied : réglages et sortie, toujours visibles.
	var filet := ColorRect.new()
	filet.color = Config.palette().bordure
	filet.custom_minimum_size = Vector2(0, 1)
	colonne.add_child(filet)
	ordre.append(_entree(colonne, "parametres", tr("Paramètres"), "parametres", e))
	ordre.append(_entree(colonne, "quitter", tr("Quitter"), "quitter", e))

	actualiser_compteurs()
	_chainer(ordre)
	definir_active(active)


func actualiser_compteurs() -> void:
	var valeurs: Dictionary = {
		"consoles": Bibliotheque.nombre_total(),
		"favoris": Bibliotheque.compter_favoris(),
		"a_terminer": Bibliotheque.compter_statut("en-cours"),
	}
	for cle: String in _compteurs:
		var libelle: Label = _compteurs[cle]
		if not is_instance_valid(libelle):
			continue
		var n: int = valeurs[cle] if valeurs.has(cle) else Bibliotheque.nombre_jeux(cle.trim_prefix("console:"))
		libelle.text = str(n) if n > 0 else ""


# Ordre fixe haut/bas entre les entrées : sans lui, Godot choisit l'élément
# le plus proche à l'écran, et une carte de la page passe avant « Quitter »,
# isolé en bas de la barre. Les extrémités pointent sur elles-mêmes pour que
# le focus ne quitte pas la barre par le haut, le bas ou la gauche.
func _chainer(boutons: Array[Button]) -> void:
	for i: int in boutons.size():
		var b: Button = boutons[i]
		var precedent: Button = boutons[i - 1] if i > 0 else b
		var suivant: Button = boutons[i + 1] if i < boutons.size() - 1 else b
		b.focus_neighbor_top = b.get_path_to(precedent)
		b.focus_neighbor_bottom = b.get_path_to(suivant)
		b.focus_neighbor_left = b.get_path_to(b)
		b.focus_previous = b.focus_neighbor_top
		b.focus_next = b.focus_neighbor_bottom


func _entete(e: float) -> Control:
	var bloc := VBoxContainer.new()
	bloc.add_theme_constant_override("separation", roundi(2 * e))

	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(10 * e))
	ligne.alignment = BoxContainer.ALIGNMENT_CENTER if _compact else BoxContainer.ALIGNMENT_BEGIN
	bloc.add_child(ligne)
	ligne.add_child(_losange(e))

	if not _compact:
		# « Aegis » en clair, « FE » en accent, comme le logo de la maquette.
		var nom := RichTextLabel.new()
		nom.bbcode_enabled = true
		nom.fit_content = true
		nom.autowrap_mode = TextServer.AUTOWRAP_OFF
		nom.scroll_active = false
		nom.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nom.add_theme_font_override("normal_font", FabriqueTheme.police(600, true))
		nom.add_theme_font_size_override("normal_font_size", roundi(28 * e))
		nom.text = "Aegis[color=#%s]FE[/color]" % Config.palette().accent.to_html(false)
		ligne.add_child(nom)

		var devise := Label.new()
		devise.theme_type_variation = "Surtitre"
		devise.text = tr("Votre Musée du Jeu")
		devise.add_theme_color_override("font_color", Config.palette().texte_secondaire)
		bloc.add_child(devise)

	var espace := Control.new()
	espace.custom_minimum_size = Vector2(0, 18 * e)
	bloc.add_child(espace)
	return bloc


# Losange du logo, dessiné pour ne pas dépendre d'un glyphe de la police.
func _losange(e: float) -> Control:
	var c := Control.new()
	var cote: float = 22 * e
	c.custom_minimum_size = Vector2(cote, cote)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var couleur: Color = Config.palette().texte
	c.draw.connect(func() -> void:
		var m: Vector2 = c.size / 2.0
		var r: float = cote * 0.45
		var exterieur := PackedVector2Array([m + Vector2(0, -r), m + Vector2(r, 0), m + Vector2(0, r), m + Vector2(-r, 0), m + Vector2(0, -r)])
		c.draw_polyline(exterieur, couleur, maxf(1.5, 2 * e), true)
		var ri: float = r * 0.42
		c.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -ri), m + Vector2(ri, 0), m + Vector2(0, ri), m + Vector2(-ri, 0)]), couleur)
	)
	return c


func _section(parent: Control, titre: String, e: float) -> void:
	if _compact:
		var espace := Control.new()
		espace.custom_minimum_size = Vector2(0, 14 * e)
		parent.add_child(espace)
		return
	var marge := MarginContainer.new()
	marge.add_theme_constant_override("margin_left", roundi(14 * e))
	marge.add_theme_constant_override("margin_top", roundi(18 * e))
	marge.add_theme_constant_override("margin_bottom", roundi(6 * e))
	var libelle := Label.new()
	libelle.theme_type_variation = "Surtitre"
	libelle.text = titre.to_upper()
	libelle.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	marge.add_child(libelle)
	parent.add_child(marge)


## Entrée : icône (ou pastille de couleur pour une console), libellé, compteur.
func _entree(parent: Control, entree: String, texte: String, icone: String, e: float, pastille: Color = Color.TRANSPARENT) -> Button:
	var p: Palette = Config.palette()
	var b := Button.new()
	b.theme_type_variation = "EntreeBarre"
	b.focus_mode = Control.FOCUS_ALL
	b.tooltip_text = texte
	var tactile: bool = Config.format_effectif() == "tactile"
	b.custom_minimum_size = Vector2(0, (56 if tactile else 44) * e)

	var marge := MarginContainer.new()
	marge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	marge.add_theme_constant_override("margin_left", roundi((0 if _compact else 14) * e))
	marge.add_theme_constant_override("margin_right", roundi((0 if _compact else 14) * e))
	b.add_child(marge)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(12 * e))
	ligne.alignment = BoxContainer.ALIGNMENT_CENTER if _compact else BoxContainer.ALIGNMENT_BEGIN
	marge.add_child(ligne)

	if not icone.is_empty():
		var image := TextureRect.new()
		image.texture = load("res://icones/%s.svg" % icone)
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.custom_minimum_size = Vector2(18, 18) * e * (1.3 if _compact else 1.0)
		image.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		image.modulate = p.texte_secondaire
		ligne.add_child(image)
	else:
		var point := Panel.new()
		var rond := StyleBoxFlat.new()
		rond.bg_color = pastille
		rond.set_corner_radius_all(99)
		point.add_theme_stylebox_override("panel", rond)
		point.custom_minimum_size = Vector2(9, 9) * e
		point.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ligne.add_child(point)

	if not _compact:
		var libelle := Label.new()
		libelle.text = texte
		libelle.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		libelle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		libelle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		libelle.add_theme_font_size_override("font_size", roundi(16 * e))
		ligne.add_child(libelle)
		if entree in ["consoles", "favoris", "a_terminer"] or entree.begins_with("console:"):
			var compte := Label.new()
			compte.theme_type_variation = "TexteSecondaire"
			compte.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			ligne.add_child(compte)
			_compteurs[entree] = compte

	Affichage.ignorer_souris(marge)
	b.pressed.connect(func() -> void: entree_choisie.emit(entree))
	Affichage.focus_au_survol(b)
	parent.add_child(b)
	_boutons[entree] = b
	return b
