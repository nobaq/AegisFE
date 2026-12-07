class_name BarreLaterale
extends PanelContainer
## Barre de navigation : complète (bureau/TV), réduite aux icônes (portable),
## ou placée dans le tiroir (tactile).

signal entree_choisie(entree: String)

const ENTREES: Array = [
	{"entree": "accueil", "texte": "Accueil", "icone": "accueil"},
	{"entree": "rechercher", "texte": "Rechercher", "icone": "rechercher"},
	{"entree": "consoles", "texte": "Consoles", "icone": "consoles"},
	{"entree": "favoris", "texte": "Favoris", "icone": "favoris"},
	{"entree": "recents", "texte": "Récents", "icone": "recents"},
	{"entree": "parametres", "texte": "Paramètres", "icone": "parametres"},
]
const LARGEUR: float = 300.0
const LARGEUR_COMPACTE: float = 104.0

var active: String = "accueil"
var _compact: bool = false
var _boutons: Dictionary = {}


func definir_compact(compact: bool) -> void:
	_compact = compact


func definir_active(entree: String) -> void:
	active = entree
	for cle: String in _boutons:
		var b: Button = _boutons[cle]
		b.theme_type_variation = "BoutonLateralActif" if cle == entree else "BoutonLateral"


func bouton_actif() -> Button:
	return _boutons.get(active, _boutons.get("accueil"))


## Recrée le contenu, après un changement de thème ou de format.
func reconstruire() -> void:
	for enfant: Node in get_children():
		remove_child(enfant)
		enfant.queue_free()
	_boutons.clear()

	var e: float = Config.palette().echelle
	theme_type_variation = "BarreLaterale"
	custom_minimum_size = Vector2((LARGEUR_COMPACTE if _compact else LARGEUR) * e, 0)

	var marge := MarginContainer.new()
	var m: int = roundi((12 if _compact else 20) * e)
	for cote: String in ["left", "right"]:
		marge.add_theme_constant_override("margin_" + cote, m)
	marge.add_theme_constant_override("margin_top", roundi(28 * e))
	marge.add_theme_constant_override("margin_bottom", roundi(20 * e))
	add_child(marge)

	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", roundi(6 * e))
	marge.add_child(colonne)

	colonne.add_child(_entete(e))

	for d: Dictionary in ENTREES:
		var b: Button = _bouton(d["entree"], d["texte"], d["icone"])
		colonne.add_child(b)
		_boutons[d["entree"]] = b

	var espace := Control.new()
	espace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	colonne.add_child(espace)
	var quitter: Button = _bouton("quitter", "Quitter", "quitter")
	colonne.add_child(quitter)

	_chainer(_boutons.values() + [quitter])
	definir_active(active)


# Ordre fixe haut/bas entre les entrées : sans lui, Godot choisit l'élément
# le plus proche à l'écran, et une carte de la page passe avant « Quitter »,
# isolé en bas de la barre. Les extrémités pointent sur elles-mêmes pour que
# le focus ne quitte pas la barre par le haut, le bas ou la gauche.
func _chainer(boutons: Array) -> void:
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
	var entete := HBoxContainer.new()
	entete.add_theme_constant_override("separation", roundi(12 * e))
	entete.alignment = BoxContainer.ALIGNMENT_CENTER if _compact else BoxContainer.ALIGNMENT_BEGIN

	var logo := TextureRect.new()
	logo.texture = preload("res://icon.svg")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(52, 52) * e
	entete.add_child(logo)

	if not _compact:
		var textes := VBoxContainer.new()
		textes.add_theme_constant_override("separation", 0)
		entete.add_child(textes)
		var titre := Label.new()
		titre.theme_type_variation = "Titre"
		titre.text = "AegisFE"
		titre.add_theme_font_size_override("font_size", roundi(30 * e))
		textes.add_child(titre)
		var sous_titre := Label.new()
		sous_titre.theme_type_variation = "TexteSecondaire"
		sous_titre.text = tr("Votre Musée du Jeu")
		textes.add_child(sous_titre)

	var bloc := VBoxContainer.new()
	bloc.add_child(entete)
	var espace := Control.new()
	espace.custom_minimum_size = Vector2(0, 24 * e)
	bloc.add_child(espace)
	return bloc


func _bouton(entree: String, texte: String, icone: String) -> Button:
	var b := Button.new()
	b.theme_type_variation = "BoutonLateral"
	b.focus_mode = Control.FOCUS_ALL
	b.icon = load("res://icones/%s.svg" % icone)
	b.tooltip_text = tr(texte)
	if _compact:
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		b.text = tr(texte)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func() -> void: entree_choisie.emit(entree))
	Affichage.focus_au_survol(b)
	return b
