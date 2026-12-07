class_name BarreRecherche
extends PanelContainer
## Champ de recherche avec loupe ; prévient à chaque frappe.

signal texte_change(texte: String)
## Entrée validée (Entrée / A) : on passe aux résultats.
signal valide(texte: String)

var champ: LineEdit


func _ready() -> void:
	var e: float = Config.palette().echelle
	var p: Palette = Config.palette()
	var fond := StyleBoxFlat.new()
	fond.bg_color = p.surface_2
	fond.set_corner_radius_all(roundi(14 * e))
	fond.content_margin_left = 18 * e
	fond.content_margin_right = 10 * e
	fond.content_margin_top = 6 * e
	fond.content_margin_bottom = 6 * e
	add_theme_stylebox_override("panel", fond)

	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(12 * e))
	add_child(ligne)

	var loupe := TextureRect.new()
	loupe.texture = preload("res://icones/rechercher.svg")
	loupe.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	loupe.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	loupe.custom_minimum_size = Vector2(28, 28) * e
	loupe.modulate = p.texte_secondaire
	ligne.add_child(loupe)

	champ = LineEdit.new()
	champ.placeholder_text = tr("Titre, console ou nom de fichier…")
	champ.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	champ.clear_button_enabled = true
	champ.add_theme_font_size_override("font_size", roundi(26 * e))
	# Le fond est porté par le panneau : le champ reste transparent.
	champ.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	champ.set_meta("cle", "champ_recherche")
	champ.text_changed.connect(func(t: String) -> void: texte_change.emit(t))
	champ.text_submitted.connect(func(t: String) -> void: valide.emit(t))
	ligne.add_child(champ)


## Donne le focus au champ et ouvre la saisie (clavier virtuel sur tablette).
func activer() -> void:
	champ.grab_focus()
	if champ.has_method("edit"):
		champ.call("edit")
