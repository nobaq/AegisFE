class_name Economiseur
extends Control
## Économiseur d'écran : les illustrations de la collection en fondu enchaîné,
## avec un lent zoom, le titre du jeu et l'heure. Toute touche le referme.
# Images décodées hors du fil principal (Scraper.texture) ; aucune vidéo, pour
# rester léger sur une tablette restée allumée.

const DUREE_IMAGE_S: float = 9.0
const DUREE_FONDU_S: float = 1.6
## Agrandissement atteint à la fin d'une image (effet de travelling lent).
const ZOOM_FIN: float = 1.08
## Nombre de jeux tirés à chaque démarrage.
const TIRAGE: int = 40

var _jeux: Array[Dictionary] = []
var _index: int = 0
var _images: Array[TextureRect] = []
var _courante: int = 0
var _titre: Label
var _detail: Label
var _heure: Label
var _minuteur: Timer
var _horloge: Timer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var fond := ColorRect.new()
	fond.color = Color.BLACK
	fond.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fond)
	# Deux images qui se relaient pour le fondu enchaîné.
	for i: int in 2:
		var image := TextureRect.new()
		image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		image.modulate.a = 0.0
		add_child(image)
		_images.append(image)
	# Voile en bas : le titre reste lisible sur une image claire.
	var voile := TextureRect.new()
	var degrade := GradientTexture2D.new()
	degrade.gradient = Gradient.new()
	degrade.gradient.set_color(0, Color(0, 0, 0, 0))
	degrade.gradient.set_color(1, Color(0, 0, 0, 0.85))
	degrade.fill_from = Vector2(0, 0.45)
	degrade.fill_to = Vector2(0, 1)
	voile.texture = degrade
	voile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	voile.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	voile.stretch_mode = TextureRect.STRETCH_SCALE
	voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(voile)

	var e: float = Config.palette().echelle
	var marge := MarginContainer.new()
	marge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for cote: String in ["left", "right", "bottom", "top"]:
		marge.add_theme_constant_override("margin_" + cote, roundi(56 * e))
	marge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(marge)
	var bas := HBoxContainer.new()
	bas.size_flags_vertical = Control.SIZE_SHRINK_END
	bas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marge.add_child(bas)
	var textes := VBoxContainer.new()
	textes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	textes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bas.add_child(textes)
	_titre = _libelle(FabriqueTheme.police_titre_jeu(), 54 * e, Config.palette().texte)
	textes.add_child(_titre)
	_detail = _libelle(null, 22 * e, Config.palette().texte_secondaire)
	textes.add_child(_detail)
	_heure = _libelle(FabriqueTheme.police(300, true), 64 * e, Config.palette().texte)
	_heure.size_flags_vertical = Control.SIZE_SHRINK_END
	bas.add_child(_heure)

	_minuteur = Timer.new()
	_minuteur.wait_time = DUREE_IMAGE_S
	_minuteur.timeout.connect(_suivante)
	add_child(_minuteur)
	_horloge = Timer.new()
	_horloge.wait_time = 1.0
	_horloge.timeout.connect(_actualiser_heure)
	add_child(_horloge)


func _libelle(police: Font, taille: float, couleur: Color) -> Label:
	var l := Label.new()
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if police != null:
		l.add_theme_font_override("font", police)
	l.add_theme_font_size_override("font_size", roundi(taille))
	l.add_theme_color_override("font_color", couleur)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l


## Démarre si la collection a des images ; faux sinon (rien à montrer).
func demarrer() -> bool:
	_jeux = _tirer()
	if _jeux.is_empty():
		return false
	_index = -1
	for image: TextureRect in _images:
		image.texture = null
		image.modulate.a = 0.0
	visible = true
	_actualiser_heure()
	_horloge.start()
	_suivante()
	_minuteur.start()
	return true


func arreter() -> void:
	visible = false
	_minuteur.stop()
	_horloge.stop()
	for image: TextureRect in _images:
		image.texture = null


# Jeux qui ont une image à montrer, tirés au hasard : illustrations et
# captures d'abord ; les jaquettes seulement si elles manquent.
func _tirer() -> Array[Dictionary]:
	var larges: Array[Dictionary] = []
	var jaquettes: Array[Dictionary] = []
	for console: String in Bibliotheque.consoles():
		for fiche: Dictionary in Bibliotheque.jeux(console):
			var cle: String = _cle_image(fiche)
			if cle == "jaquette":
				jaquettes.append(fiche)
			elif not cle.is_empty():
				larges.append(fiche)
	larges.shuffle()
	jaquettes.shuffle()
	return (larges + jaquettes).slice(0, TIRAGE) if larges.size() < TIRAGE / 2 else larges.slice(0, TIRAGE)


static func _cle_image(fiche: Dictionary) -> String:
	var medias: Variant = fiche.get("medias", {})
	if not medias is Dictionary:
		return ""
	for cle: String in ["fanart", "capture", "titre_ecran", "jaquette"]:
		if not String(medias.get(cle, "")).is_empty():
			return cle
	return ""


static func _image_de(fiche: Dictionary) -> String:
	var cle: String = _cle_image(fiche)
	return "" if cle.is_empty() else String(fiche["medias"][cle])

func _suivante() -> void:
	if _jeux.is_empty():
		return
	_index = (_index + 1) % _jeux.size()
	var fiche: Dictionary = _jeux[_index]
	Scraper.texture(_image_de(fiche), func(tex: Texture2D) -> void:
		if tex == null or not visible:
			return
		_courante = 1 - _courante
		var arrivee: TextureRect = _images[_courante]
		var depart: TextureRect = _images[1 - _courante]
		move_child(arrivee, 2)
		arrivee.texture = tex
		# Une jaquette se montre entière ; une illustration remplit l'écran.
		arrivee.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if _cle_image(fiche) == "jaquette" else TextureRect.STRETCH_KEEP_ASPECT_COVERED
		arrivee.pivot_offset = size / 2.0
		arrivee.scale = Vector2.ONE
		var t: Tween = create_tween().set_parallel()
		t.tween_property(arrivee, "modulate:a", 1.0, DUREE_FONDU_S)
		t.tween_property(depart, "modulate:a", 0.0, DUREE_FONDU_S)
		t.tween_property(arrivee, "scale", Vector2.ONE * ZOOM_FIN, DUREE_IMAGE_S + DUREE_FONDU_S)
		_titre.text = String(fiche["titre"])
		_detail.text = Plateformes.nom(Bibliotheque.console_de(fiche["id"]))
	)


func _actualiser_heure() -> void:
	var t: Dictionary = Time.get_time_dict_from_system()
	_heure.text = "%02d:%02d" % [t["hour"], t["minute"]]
