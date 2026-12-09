class_name Affichage
extends RefCounted
## Petits outils de mise en forme partagés par les écrans et les composants.


static func annee(valeur: Variant) -> String:
	if valeur == null or int(valeur) == 0:
		return "—"
	return str(int(valeur))


static func duree(secondes: int) -> String:
	if secondes <= 0:
		return _t("Jamais joué")
	var heures: int = floori(secondes / 3600.0)
	var minutes: int = floori((secondes % 3600) / 60.0)
	if heures == 0:
		return _t("%d min") % minutes
	return _t("%d h %02d") % [heures, minutes]


## Date ISO (2026-12-06T20:45:00) vers le format français 06/12/2026.
static func date(valeur: Variant) -> String:
	if valeur == null or String(valeur).length() < 10:
		return "—"
	var iso: String = String(valeur)
	return "%s/%s/%s" % [iso.substr(8, 2), iso.substr(5, 2), iso.substr(0, 4)]


static func statut(valeur: String) -> String:
	match valeur:
		"en-cours":
			return _t("En cours")
		"termine":
			return _t("Terminé")
		_:
			return _t("Jamais lancé")


static func joueurs(valeur: String) -> String:
	if valeur.is_empty():
		return ""
	if valeur == "1":
		return _t("1 joueur")
	return _t("%s joueurs") % valeur


## Jaquette de repli tant qu'aucune image n'est disponible :
## un aplat aux couleurs de la console, avec le titre et le nom de la console.
static func jaquette_repli(titre: String, console: String, taille: Vector2, e: float) -> PanelContainer:
	var couleur: Color = Plateformes.couleur(console)
	var cadre := PanelContainer.new()
	cadre.custom_minimum_size = taille
	var fond := StyleBoxFlat.new()
	fond.bg_color = couleur.darkened(0.6)
	fond.set_corner_radius_all(roundi(10 * e))
	fond.border_width_top = roundi(6 * e)
	fond.border_color = couleur
	fond.set_content_margin_all(14 * e)
	fond.anti_aliasing = true
	cadre.add_theme_stylebox_override("panel", fond)

	var colonne := VBoxContainer.new()
	colonne.alignment = BoxContainer.ALIGNMENT_CENTER
	cadre.add_child(colonne)

	var nom := Label.new()
	nom.theme_type_variation = "SousTitre"
	nom.text = titre
	nom.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	nom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nom.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nom.add_theme_font_size_override("font_size", roundi(taille.x / 9.0))
	nom.add_theme_color_override("font_color", couleur.lightened(0.45))
	colonne.add_child(nom)

	var plateforme := Label.new()
	plateforme.theme_type_variation = "TexteSecondaire"
	plateforme.text = Plateformes.obtenir(console).get("court", console)
	plateforme.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	plateforme.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(plateforme)

	ignorer_souris(cadre)
	return cadre


## Jaquette d'un jeu : l'aplat de repli s'affiche aussitôt, puis l'image le
## remplace dès qu'elle est décodée (en arrière-plan).
## « sur_ratio » reçoit la forme de l'image quand elle n'était pas encore connue,
## pour que la carte s'ajuste à la jaquette.
static func jaquette(fiche: Dictionary, console: String, taille: Vector2, e: float, sur_ratio: Callable = Callable()) -> PanelContainer:
	var cadre: PanelContainer = jaquette_repli(fiche["titre"], console, taille, e)
	var medias: Variant = fiche.get("medias", {})
	var relatif: String = String(medias.get("jaquette", "")) if medias is Dictionary else ""
	if relatif.is_empty():
		return cadre
	# Image déjà en mémoire : posée telle quelle ; sinon elle arrive en fondu.
	var attente: Array[bool] = [false]
	# Référence faible : la carte peut être libérée avant l'arrivée de l'image.
	var ref: WeakRef = weakref(cadre)
	Scraper.vignette(relatif, taille.y, func(tex: Texture2D) -> void:
		# La carte a pu être détruite entre-temps (filtre changé, page quittée).
		var c: PanelContainer = ref.get_ref() as PanelContainer
		if tex == null or c == null:
			return
		if not (medias as Dictionary).has("ratio"):
			var ratio: float = float(tex.get_width()) / tex.get_height()
			Bibliotheque.memoriser_ratio(fiche["id"], ratio)
			if sur_ratio.is_valid():
				sur_ratio.call(ratio)
		for enfant: Node in c.get_children():
			(enfant as Control).hide()
		var fond := StyleBoxFlat.new()
		fond.bg_color = Plateformes.couleur(console).darkened(0.78)
		fond.set_corner_radius_all(roundi(10 * e))
		fond.anti_aliasing = true
		c.add_theme_stylebox_override("panel", fond)
		var image := TextureRect.new()
		image.texture = tex
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		# La carte a la forme de la jaquette : l'image la remplit, sans bandes vides.
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(image)
		if attente[0]:
			image.modulate.a = 0.0
			image.create_tween().tween_property(image, "modulate:a", 1.0, 0.18)
	)
	attente[0] = true
	return cadre


## Les enfants décoratifs d'un bouton ne doivent pas intercepter la souris.
static func ignorer_souris(noeud: Node) -> void:
	if noeud is Control:
		(noeud as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for enfant: Node in noeud.get_children():
		ignorer_souris(enfant)


## Le survol à la souris déplace le focus : un seul élément mis en avant à la fois.
static func focus_au_survol(c: Control) -> void:
	c.mouse_entered.connect(func() -> void:
		# Un élément qui glisse sous une souris immobile (défilement à la manette)
		# ne vole pas la sélection : seul un vrai mouvement de la souris compte.
		if Time.get_ticks_msec() - _dernier_mouvement_souris_ms > 150:
			return
		if c.focus_mode != Control.FOCUS_NONE and c.is_visible_in_tree():
			c.grab_focus()
	)


## Instant (ms) du dernier vrai mouvement de la souris.
static var _dernier_mouvement_souris_ms: int = -100000


static func noter_mouvement_souris() -> void:
	_dernier_mouvement_souris_ms = Time.get_ticks_msec()


## Léger agrandissement de l'élément qui a le focus, en plus de l'anneau.
static func animer_focus(c: Control, facteur: float = 1.05) -> void:
	c.resized.connect(func() -> void: c.pivot_offset = c.size / 2.0)
	c.focus_entered.connect(func() -> void: _zoomer(c, facteur))
	c.focus_exited.connect(func() -> void: _zoomer(c, 1.0))
	focus_au_survol(c)


static func _zoomer(c: Control, facteur: float) -> void:
	# Passe devant ses voisins pour que l'anneau ne soit pas recouvert.
	c.z_index = 1 if facteur > 1.0 else 0
	if c.has_meta("tween_focus"):
		var ancien: Variant = c.get_meta("tween_focus")
		if ancien is Tween:
			(ancien as Tween).kill()
	var tween: Tween = c.create_tween()
	tween.tween_property(c, "scale", Vector2.ONE * facteur, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	c.set_meta("tween_focus", tween)


static func _t(texte: String) -> String:
	return String(TranslationServer.translate(texte))


## Nombre accordé : en français, 0 et 1 prennent le singulier. (tr_n ne sert à
## rien ici : un fichier de traduction CSV ne connaît pas les pluriels.)
static func nombre(n: int, singulier: String, pluriel: String) -> String:
	var modele: String = singulier if absi(n) <= 1 else pluriel
	return TranslationServer.translate(modele) % n


## Cadre arrondi capable de porter un dégradé ou une image (ce que StyleBoxFlat
## ne sait pas faire) : le conteneur extérieur porte l'ombre et le liseré, le
## contenu de cadre.get_meta("interieur") est découpé aux coins arrondis.
## On y ajoute dans l'ordre le fond (dégradé, image) puis le contenu.
static func cadre_arrondi(rayon: float, bordure: Color = Color.TRANSPARENT, ombre: Color = Color.TRANSPARENT,
		ombre_taille: float = 0.0, ombre_decalage: Vector2 = Vector2.ZERO) -> PanelContainer:
	var exterieur := PanelContainer.new()
	var porte_ombre := StyleBoxFlat.new()
	porte_ombre.bg_color = Color(0, 0, 0, 0)
	porte_ombre.set_corner_radius_all(roundi(rayon))
	porte_ombre.shadow_color = ombre
	porte_ombre.shadow_size = roundi(ombre_taille)
	porte_ombre.shadow_offset = ombre_decalage
	porte_ombre.anti_aliasing = true
	exterieur.add_theme_stylebox_override("panel", porte_ombre)

	var interieur := PanelContainer.new()
	var masque := StyleBoxFlat.new()
	masque.bg_color = Color.WHITE
	masque.set_corner_radius_all(roundi(rayon))
	masque.anti_aliasing = true
	interieur.add_theme_stylebox_override("panel", masque)
	# Le fond blanc ne sert que de pochoir : seuls les enfants sont dessinés.
	interieur.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	interieur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	exterieur.add_child(interieur)
	exterieur.set_meta("interieur", interieur)

	if bordure.a > 0.0:
		var contour := Panel.new()
		var trace := StyleBoxFlat.new()
		trace.draw_center = false
		trace.border_color = bordure
		trace.set_border_width_all(1)
		trace.set_corner_radius_all(roundi(rayon))
		trace.anti_aliasing = true
		contour.add_theme_stylebox_override("panel", trace)
		contour.mouse_filter = Control.MOUSE_FILTER_IGNORE
		exterieur.add_child(contour)
		exterieur.set_meta("contour", contour)
	return exterieur


## Rectangle de dégradé qui remplit son parent (voir FabriqueTheme.degrade).
static func rect_degrade(couleurs: PackedColorArray, positions: PackedFloat32Array, angle: float) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = FabriqueTheme.degrade(couleurs, positions, angle)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return rect


## Pose un contenu au-dessus du fond d'un cadre_arrondi, hors de la zone
## découpée (sous le liseré) : les découpes imbriquées ne s'affichent pas,
## le contenu qui porte lui-même un cadre_arrondi doit donc passer par ici.
static func poser_dessus(cadre: PanelContainer, contenu: Control) -> void:
	var interieur: Control = cadre.get_meta("interieur")
	cadre.add_child(contenu)
	cadre.move_child(contenu, interieur.get_index() + 1)


## Taille de fichier lisible : « 850 Ko », « 42,5 Mo », « 1,2 Go ».
static func taille(octets: int) -> String:
	if octets < 1024 * 1024:
		return _t("%d Ko") % maxi(1, roundi(octets / 1024.0))
	if octets < 1024 * 1024 * 1024:
		return (_t("%.1f Mo") % (octets / 1048576.0)).replace(".", ",")
	return (_t("%.1f Go") % (octets / 1073741824.0)).replace(".", ",")
