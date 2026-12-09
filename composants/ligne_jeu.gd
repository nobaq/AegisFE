class_name LigneJeu
extends Button
## Ligne d'un jeu en vue liste ou en résultat de recherche : plus dense qu'une carte.

signal jeu_choisi(id: String)

const HAUTEUR: float = 64.0

var id_jeu: String = ""


func configurer(fiche: Dictionary, afficher_console: bool = false) -> void:
	id_jeu = fiche["id"]
	set_meta("cle", id_jeu)
	var e: float = Config.palette().echelle
	var console: String = Bibliotheque.console_de(id_jeu)

	theme_type_variation = "Carte"
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(0, HAUTEUR * e)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var ligne := HBoxContainer.new()
	ligne.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ligne.add_theme_constant_override("separation", roundi(18 * e))
	add_child(ligne)

	# Liseré aux couleurs de la console, comme le bandeau des cartes.
	var lisere := ColorRect.new()
	lisere.color = Plateformes.couleur(console)
	lisere.custom_minimum_size = Vector2(6 * e, 0)
	ligne.add_child(lisere)

	var titre := _texte(fiche["titre"], "", 20, e)
	titre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titre.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ligne.add_child(titre)

	if fiche["favori"]:
		var etoile := TextureRect.new()
		etoile.texture = preload("res://icones/favori_plein.svg")
		etoile.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		etoile.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		etoile.custom_minimum_size = Vector2(22, 22) * e
		etoile.modulate = Config.palette().accent
		ligne.add_child(etoile)
	if fiche["statut"] == "en-cours":
		ligne.add_child(_texte(tr("En cours"), "TexteAccent", 0, e))
	if not Coop.libelle(fiche).is_empty():
		ligne.add_child(_texte(Coop.libelle(fiche), "TexteSecondaire", 0, e))
	if afficher_console:
		ligne.add_child(_colonne(Plateformes.obtenir(console).get("court", console), 170, e))
	ligne.add_child(_colonne(Affichage.annee(fiche["annee"]), 70, e))
	var marge := Control.new()
	marge.custom_minimum_size = Vector2(4 * e, 0)
	ligne.add_child(marge)

	Affichage.ignorer_souris(ligne)
	Affichage.focus_au_survol(self)
	pressed.connect(func() -> void: jeu_choisi.emit(id_jeu))


func _texte(texte: String, variation: String, taille: int, e: float) -> Label:
	var l := Label.new()
	l.text = texte
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if not variation.is_empty():
		l.theme_type_variation = variation
	if taille > 0:
		l.add_theme_font_size_override("font_size", roundi(taille * e))
	return l


func _colonne(texte: String, largeur: float, e: float) -> Label:
	var l: Label = _texte(texte, "TexteSecondaire", 0, e)
	l.custom_minimum_size = Vector2(largeur * e, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return l
