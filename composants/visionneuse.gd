class_name Visionneuse
extends Control
## Visionneuse plein cadre de la fiche de jeu : images de la galerie (gauche /
## droite pour passer de l'une à l'autre) et vidéo .ogv.
# Boutons en colonne : gauche / droite restent libres pour changer d'image.

## Fermée ; « video » dit si c'était la vidéo, « index » l'image affichée.
signal fermee(video: bool, index: int)
## L'utilisateur retire de la fiche l'image affichée (chemin relatif aux données).
signal image_retiree(relatif: String)

var _galerie: Array[Dictionary] = []
var _index: int = 0
var _vue: TextureRect
var _lecteur: VideoStreamPlayer
var _legende: Label
var _bouton_fermer: Button
var _bouton_retirer: Button


func _ready() -> void:
	var e: float = Config.palette().echelle
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	var fond := ColorRect.new()
	fond.color = Color(Config.palette().ombre, 0.94)
	fond.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fond)

	var marge := MarginContainer.new()
	marge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for cote: String in ["left", "top", "right", "bottom"]:
		marge.add_theme_constant_override("margin_" + cote, roundi(28 * e))
	add_child(marge)
	var rangee := HBoxContainer.new()
	rangee.add_theme_constant_override("separation", roundi(24 * e))
	marge.add_child(rangee)

	var centre := VBoxContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.add_theme_constant_override("separation", roundi(12 * e))
	rangee.add_child(centre)
	_vue = TextureRect.new()
	_vue.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vue.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_vue.size_flags_vertical = Control.SIZE_EXPAND_FILL
	centre.add_child(_vue)
	_lecteur = VideoStreamPlayer.new()
	_lecteur.add_to_group("video_sonore")
	_lecteur.expand = true
	_lecteur.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lecteur.hide()
	centre.add_child(_lecteur)
	_legende = ElementsFiche.texte("", "TexteSecondaire")
	_legende.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	centre.add_child(_legende)

	var boutons := VBoxContainer.new()
	boutons.add_theme_constant_override("separation", roundi(12 * e))
	boutons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rangee.add_child(boutons)
	_bouton_fermer = Page.bouton(tr("Fermer"), "vue_fermer", "fermer", fermer)
	boutons.add_child(_bouton_fermer)
	boutons.add_child(Page.bouton(tr("Précédente"), "vue_precedente", "retour", _image_voisine.bind(-1)))
	boutons.add_child(Page.bouton(tr("Suivante"), "vue_suivante", "jouer", _image_voisine.bind(1)))
	_bouton_retirer = Page.bouton(tr("Retirer cette image"), "vue_retirer", "fermer", _retirer_image)
	boutons.add_child(_bouton_retirer)


func _input(event: InputEvent) -> void:
	if not visible or _lecteur.visible:
		return
	if event.is_action_pressed("ui_left"):
		_image_voisine(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_right"):
		_image_voisine(1)
		get_viewport().set_input_as_handled()


## Ouvre l'image i de la galerie ({chemin, relatif, legende}).
func ouvrir_image(galerie: Array[Dictionary], i: int) -> void:
	_galerie = galerie
	_lecteur.stop()
	_lecteur.hide()
	_vue.show()
	show()
	_afficher_image(i)
	_bouton_fermer.grab_focus()


## Lit une vidéo .ogv (Godot ne lit nativement que l'Ogg Theora).
func regarder(chemin: String, titre: String) -> void:
	var flux := VideoStreamTheora.new()
	flux.file = chemin
	_lecteur.stream = flux
	_vue.hide()
	_lecteur.show()
	_bouton_retirer.hide()
	_legende.text = titre
	show()
	_lecteur.play()
	_bouton_fermer.grab_focus()


func fermer() -> void:
	var video: bool = _lecteur.visible
	_lecteur.stop()
	_lecteur.hide()
	hide()
	fermee.emit(video, _index)


func _afficher_image(i: int) -> void:
	_index = posmod(i, _galerie.size())
	var element: Dictionary = _galerie[_index]
	_legende.text = "%d / %d · %s" % [_index + 1, _galerie.size(), element["legende"]]
	_bouton_retirer.visible = not String(element["relatif"]).is_empty()
	_vue.texture = null
	var index: int = _index
	Scraper.texture_fichier(element["chemin"], 2160, func(tex: Texture2D) -> void:
		if is_instance_valid(_vue) and index == _index:
			_vue.texture = tex
	)


func _image_voisine(sens: int) -> void:
	if not _galerie.is_empty() and not _lecteur.visible:
		_afficher_image(_index + sens)


func _retirer_image() -> void:
	var relatif: String = _galerie[_index]["relatif"]
	fermer()
	image_retiree.emit(relatif)
