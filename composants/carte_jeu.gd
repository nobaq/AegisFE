class_name CarteJeu
extends Button
## Carte d'un jeu dans une grille ou une étagère : jaquette, titre, année.
# Dans les grandes grilles, la carte n'est d'abord qu'un emplacement à sa
# taille définitive (preparer) ; son contenu est créé quand elle approche de
# l'écran (remplir) et libéré quand elle s'en éloigne (liberer).

signal jeu_choisi(id: String)

## Largeur minimale (jaquettes très étroites) ; sinon la carte suit la forme de la jaquette.
const LARGEUR_MIN: float = 150.0
const HAUTEUR_JAQUETTE: float = 250.0
const HAUTEUR_TEXTE: float = 112.0

var id_jeu: String = ""
var _fiche: Dictionary = {}
var _jaquette: PanelContainer
var _contenu: MarginContainer
var _e: float = 1.0


## Carte complète tout de suite (étagères, petites listes).
func configurer(fiche: Dictionary) -> void:
	preparer(fiche)
	remplir()


## Emplacement seul : taille, focus et clic, sans aucun nœud enfant.
func preparer(fiche: Dictionary) -> void:
	_fiche = fiche
	id_jeu = fiche["id"]
	set_meta("cle", id_jeu)
	_e = Config.palette().echelle
	theme_type_variation = "Carte"
	focus_mode = Control.FOCUS_ALL
	_dimensionner(Bibliotheque.ratio_jaquette(fiche))
	Affichage.animer_focus(self)
	# Atteinte au clavier avant d'être remplie (saut rapide) : on la remplit.
	focus_entered.connect(remplir)
	focus_entered.connect(_programmer_apercu)
	focus_exited.connect(_arreter_apercu)
	pressed.connect(func() -> void: jeu_choisi.emit(id_jeu))


func est_remplie() -> bool:
	return _contenu != null


func remplir() -> void:
	if _contenu != null or _fiche.is_empty():
		return
	var e: float = _e
	var console: String = Bibliotheque.console_de(id_jeu)

	_contenu = MarginContainer.new()
	_contenu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for cote: String in ["left", "top", "right", "bottom"]:
		_contenu.add_theme_constant_override("margin_" + cote, roundi(10 * e))
	add_child(_contenu)

	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", roundi(8 * e))
	_contenu.add_child(colonne)

	var ratio: float = Bibliotheque.ratio_jaquette(_fiche)
	_jaquette = Affichage.jaquette(_fiche, console, Vector2(HAUTEUR_JAQUETTE * ratio, HAUTEUR_JAQUETTE) * e, e, _dimensionner)
	colonne.add_child(_jaquette)
	_dimensionner(ratio)

	var titre := Label.new()
	titre.text = _fiche["titre"]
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
	annee.text = Affichage.annee(_fiche["annee"])
	annee.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ligne.add_child(annee)

	if _fiche["statut"] == "en-cours":
		var badge := Label.new()
		badge.theme_type_variation = "TexteAccent"
		badge.text = tr("En cours")
		ligne.add_child(badge)

	# Coop à deux sur le même écran : icône pleine si confirmée, estompée si probable.
	var coop: String = Coop.etat(_fiche)
	if not coop.is_empty():
		var duo := TextureRect.new()
		duo.texture = preload("res://icones/coop.svg")
		duo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		duo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		duo.custom_minimum_size = Vector2(22, 22) * e
		duo.modulate = Config.palette().texte if coop == Coop.CONFIRMEE else Color(Config.palette().texte_secondaire, 0.8)
		duo.tooltip_text = Coop.libelle(_fiche)
		ligne.add_child(duo)

	if _fiche["favori"]:
		var etoile := TextureRect.new()
		etoile.texture = preload("res://icones/favori_plein.svg")
		etoile.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		etoile.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		etoile.custom_minimum_size = Vector2(20, 20) * e
		etoile.modulate = Config.palette().accent
		ligne.add_child(etoile)

	Affichage.ignorer_souris(_contenu)


## Rend la mémoire du contenu ; la carte garde sa place et sa taille.
func liberer() -> void:
	if _contenu == null or has_focus():
		return
	remove_child(_contenu)
	_contenu.queue_free()
	_contenu = null
	_arreter_apercu()
	_jaquette = null


# La carte prend la forme de sa jaquette : même hauteur pour toutes, largeur
# selon l'image, donc ni bandes vides ni trous dans les grilles.
func _dimensionner(ratio: float) -> void:
	var largeur: float = HAUTEUR_JAQUETTE * _e * ratio
	if _jaquette != null:
		_jaquette.custom_minimum_size.x = largeur
	custom_minimum_size = Vector2(maxf(largeur, LARGEUR_MIN * _e) + 20.0 * _e, (HAUTEUR_JAQUETTE + HAUTEUR_TEXTE) * _e)


# --- Aperçu vidéo ---
# Le focus reste une seconde sur la carte : la vidéo du jeu (OGV) démarre par-dessus
# la jaquette, avec le son si le réglage le permet (la musique d'ambiance se met
# alors en pause) ; elle s'arrête dès que le focus s'en va.

const DELAI_APERCU_S: float = 1.0
const VOLUME_APERCU_DB: float = -6.0

var _apercu: Control
var _attente_apercu: SceneTreeTimer


func _programmer_apercu() -> void:
	if not Config.apercu_video or Lanceur.en_cours():
		return
	var medias: Variant = _fiche.get("medias", {})
	var relatif: String = String(medias.get("video", "")) if medias is Dictionary else ""
	if relatif.get_extension().to_lower() != "ogv":
		return
	var chemin: String = Config.chemin_donnees(relatif)
	if not FileAccess.file_exists(chemin):
		return
	_attente_apercu = get_tree().create_timer(DELAI_APERCU_S)
	var attente: SceneTreeTimer = _attente_apercu
	attente.timeout.connect(func() -> void:
		if attente == _attente_apercu and has_focus() and _jaquette != null and _apercu == null:
			_lancer_apercu(chemin))


func _lancer_apercu(chemin: String) -> void:
	var cadre := AspectRatioContainer.new()
	cadre.stretch_mode = AspectRatioContainer.STRETCH_COVER
	cadre.ratio = 4.0 / 3.0
	cadre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cadre.clip_contents = true
	cadre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cadre.modulate.a = 0.0
	var lecteur := VideoStreamPlayer.new()
	lecteur.expand = true
	lecteur.volume_db = -80.0
	lecteur.loop = true
	var flux := VideoStreamTheora.new()
	flux.file = chemin
	lecteur.stream = flux
	lecteur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cadre.add_child(lecteur)
	_jaquette.add_child(cadre)
	_jaquette.clip_contents = true
	_apercu = cadre
	lecteur.play()
	# Fondu d'entrée : le temps que la première image soit prête.
	create_tween().tween_property(cadre, "modulate:a", 1.0, 0.4).set_delay(0.15)
	# Son : montée douce, pour ne pas surprendre en parcourant la grille.
	if Config.son_apercu:
		lecteur.add_to_group("video_sonore")
		lecteur.create_tween().tween_property(lecteur, "volume_db", VOLUME_APERCU_DB, 0.8).set_delay(0.15)


func _arreter_apercu() -> void:
	_attente_apercu = null
	if _apercu != null and is_instance_valid(_apercu):
		_apercu.queue_free()
	_apercu = null
