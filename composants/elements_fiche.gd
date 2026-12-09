class_name ElementsFiche
extends RefCounted
## Petits éléments d'affichage de la fiche de jeu (textes, titres de section,
## pastilles, cadres…), partagés par la page et ses composants (succès,
## visionneuse). Tout est statique : rien à instancier.

const CODE_FILTRE: String = """
shader_type canvas_item;
uniform float saturation = 1.0;
uniform float luminosite = 1.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float l = dot(c.rgb, vec3(0.2126, 0.7152, 0.0722));
	c.rgb = clamp(mix(vec3(l), c.rgb, saturation) * luminosite, 0.0, 1.0);
	COLOR = c * COLOR;
}
"""

static var _filtre: Shader


static func texte(contenu: String, variation: String) -> Label:
	var l := Label.new()
	l.text = contenu
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not variation.is_empty():
		l.theme_type_variation = variation
	return l


static func rangee(e: float) -> HFlowContainer:
	var r := HFlowContainer.new()
	r.add_theme_constant_override("h_separation", roundi(12 * e))
	r.add_theme_constant_override("v_separation", roundi(12 * e))
	return r


static func espace(hauteur: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = hauteur
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func pastille(couleur: Color, cote: float, lueur: float = 0.0) -> Panel:
	var point := Panel.new()
	var rond := StyleBoxFlat.new()
	rond.bg_color = couleur
	rond.set_corner_radius_all(99)
	rond.anti_aliasing = true
	if lueur > 0.0:
		rond.shadow_color = Color(couleur, 0.8)
		rond.shadow_size = roundi(lueur)
	point.add_theme_stylebox_override("panel", rond)
	point.custom_minimum_size = Vector2(cote, cote)
	point.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	point.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return point


static func icone(chemin: String, cote: float, couleur: Color) -> TextureRect:
	var image := TextureRect.new()
	image.texture = load(chemin)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2(cote, cote)
	image.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	image.modulate = couleur
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return image


## Filtre saturation / luminosité des visuels (styles.css : filter).
static func materiau(saturation: float, luminosite: float) -> ShaderMaterial:
	if _filtre == null:
		_filtre = Shader.new()
		_filtre.code = CODE_FILTRE
	var m := ShaderMaterial.new()
	m.shader = _filtre
	m.set_shader_parameter("saturation", saturation)
	m.set_shader_parameter("luminosite", luminosite)
	return m


## Titre de section : filet cuivré de 3 × 20 px puis le titre en Segoe UI Black.
static func titre_section(contenu: String, e: float, taille: float = 25.0, filet: bool = true) -> HBoxContainer:
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(10 * e))
	if filet:
		var barre := Panel.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Config.palette().accent
		style.set_corner_radius_all(2)
		style.shadow_color = Color(Config.palette().accent, 0.5)
		style.shadow_size = roundi(6 * e)
		barre.add_theme_stylebox_override("panel", style)
		barre.custom_minimum_size = Vector2(3, 20) * e
		barre.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ligne.add_child(barre)
	var titre: Label = texte(contenu, "TitreSection")
	titre.autowrap_mode = TextServer.AUTOWRAP_OFF
	titre.add_theme_font_size_override("font_size", roundi(taille * e))
	ligne.add_child(interligne_css(titre, 1.16))
	return ligne


## Interligne façon CSS : rogne le débord vertical de la police autour du texte.
static func interligne_css(label: Label, facteur: float) -> MarginContainer:
	var police: Font = label.get_theme_font("font")
	var px: int = label.get_theme_font_size("font_size")
	var debord: int = roundi((police.get_height(px) - facteur * px) / 2.0)
	var marge := MarginContainer.new()
	marge.add_theme_constant_override("margin_top", -debord)
	marge.add_theme_constant_override("margin_bottom", -debord)
	marge.add_child(label)
	return marge


## Cadre de section (Mon avis, Succès, Défis) ; renvoie la colonne à remplir.
static func cadre_section(parent: Container, e: float) -> VBoxContainer:
	var p: Palette = Config.palette()
	var cadre := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(p.surface.lerp(p.surface_2, 0.25), 0.6)
	style.set_border_width_all(1)
	style.border_color = Color(p.texte_secondaire.lightened(0.1), 0.17)
	style.set_corner_radius_all(roundi(9 * e))
	style.set_content_margin_all(15 * e)
	style.anti_aliasing = true
	cadre.add_theme_stylebox_override("panel", style)
	parent.add_child(cadre)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", roundi(8 * e))
	cadre.add_child(colonne)
	return colonne
