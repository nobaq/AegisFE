class_name Avatar
extends PanelContainer
## Avatar rond d'un profil : son image, sinon son initiale sur sa couleur.
# L'image est recadrée en carré par Profils.image() ; le masque rond est un shader.

const MASQUE_ROND: Shader = preload("res://composants/avatar_rond.gdshader")


## Construit un avatar de « diametre » points (déjà mis à l'échelle).
static func creer(profil: Dictionary, diametre: float) -> Avatar:
	var avatar := Avatar.new()
	avatar.definir(profil, diametre)
	return avatar


func definir(profil: Dictionary, diametre: float) -> void:
	for enfant: Node in get_children():
		remove_child(enfant)
		enfant.queue_free()
	var p: Palette = Config.palette()
	custom_minimum_size = Vector2(diametre, diametre)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rond := StyleBoxFlat.new()
	rond.bg_color = Color(String(profil.get("couleur", Profils.COULEURS[0])))
	rond.set_corner_radius_all(roundi(diametre / 2.0))
	rond.anti_aliasing = true
	add_theme_stylebox_override("panel", rond)

	var image: Texture2D = Profils.image(String(profil.get("id", "")))
	if image != null:
		var vue := TextureRect.new()
		vue.texture = image
		vue.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		vue.stretch_mode = TextureRect.STRETCH_SCALE
		vue.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var masque := ShaderMaterial.new()
		masque.shader = MASQUE_ROND
		vue.material = masque
		add_child(vue)
		return
	var lettre := Label.new()
	lettre.text = Profils.initiale(String(profil.get("nom", "")))
	lettre.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lettre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lettre.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lettre.add_theme_font_override("font", FabriqueTheme.police(700, true))
	lettre.add_theme_font_size_override("font_size", maxi(8, roundi(diametre * 0.46)))
	lettre.add_theme_color_override("font_color", p.texte_sur_accent)
	lettre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lettre)
