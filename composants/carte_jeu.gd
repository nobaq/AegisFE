class_name CarteJeu
extends Button
## Carte d'un jeu dans une grille ou une étagère : jaquette, titre, année.

signal jeu_choisi(id: String)

## Largeur minimale (jaquettes très étroites) ; sinon la carte suit la forme de la jaquette.
const LARGEUR_MIN: float = 150.0
const HAUTEUR_JAQUETTE: float = 250.0
const HAUTEUR_TEXTE: float = 112.0

var id_jeu: String = ""
var _jaquette: PanelContainer
var _e: float = 1.0


func configurer(fiche: Dictionary) -> void:
	id_jeu = fiche["id"]
	set_meta("cle", id_jeu)
	var e: float = Config.palette().echelle
	var console: String = Bibliotheque.console_de(id_jeu)

	theme_type_variation = "Carte"
	focus_mode = Control.FOCUS_ALL
	_e = e

	var marge := MarginContainer.new()
	marge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for cote: String in ["left", "top", "right", "bottom"]:
		marge.add_theme_constant_override("margin_" + cote, roundi(10 * e))
	add_child(marge)

	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", roundi(8 * e))
	marge.add_child(colonne)

	var ratio: float = Bibliotheque.ratio_jaquette(fiche)
	_jaquette = Affichage.jaquette(fiche, console, Vector2(HAUTEUR_JAQUETTE * ratio, HAUTEUR_JAQUETTE) * e, e, _dimensionner)
	colonne.add_child(_jaquette)
	_dimensionner(ratio)

	var titre := Label.new()
	titre.text = fiche["titre"]
	titre.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	titre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titre.max_lines_visible = 2
	titre.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	titre.add_theme_font_size_override("font_size", roundi(18 * e))
	colonne.add_child(titre)

	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(8 * e))
	colonne.add_child(ligne)

	var annee := Label.new()
	annee.theme_type_variation = "TexteSecondaire"
	annee.text = Affichage.annee(fiche["annee"])
	annee.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ligne.add_child(annee)

	if fiche["statut"] == "en-cours":
		var badge := Label.new()
		badge.theme_type_variation = "TexteAccent"
		badge.text = tr("En cours")
		ligne.add_child(badge)

	if fiche["favori"]:
		var etoile := TextureRect.new()
		etoile.texture = preload("res://icones/favori_plein.svg")
		etoile.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		etoile.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		etoile.custom_minimum_size = Vector2(20, 20) * e
		etoile.modulate = Config.palette().accent
		ligne.add_child(etoile)

	Affichage.ignorer_souris(marge)
	Affichage.animer_focus(self)
	pressed.connect(func() -> void: jeu_choisi.emit(id_jeu))


# La carte prend la forme de sa jaquette : même hauteur pour toutes, largeur
# selon l'image, donc ni bandes vides ni trous dans les grilles.
func _dimensionner(ratio: float) -> void:
	var largeur: float = HAUTEUR_JAQUETTE * _e * ratio
	_jaquette.custom_minimum_size.x = largeur
	custom_minimum_size = Vector2(maxf(largeur, LARGEUR_MIN * _e) + 20.0 * _e, (HAUTEUR_JAQUETTE + HAUTEUR_TEXTE) * _e)
