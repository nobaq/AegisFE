class_name DecorConsole
extends Control
## Bandeau d'une carte de console : dégradé de la couleur de la console vers
## le sombre, grand disque translucide, coins du haut arrondis.
# Tout est dessiné en polygones : pas de shader ni de découpe des enfants,
# pour rester identique avec le moteur de rendu Compatibilité (Pi 5, Android).

var couleur: Color = Color.GRAY
var rayon_coins: float = 14.0
var fond: Color = Color.BLACK
## Image de l'utilisateur ; sans elle, dégradé et disque décoratif.
var image: Texture2D = null


func _ready() -> void:
	resized.connect(queue_redraw)


func _draw() -> void:
	var l: float = size.x
	var h: float = size.y
	if l <= 0.0 or h <= 0.0:
		return
	var contour: PackedVector2Array = _contour(l, h)

	if image != null:
		_dessiner_image(contour, l, h)
		return

	# Dégradé : vif en haut à gauche, fondu vers la surface de la carte en bas à droite.
	var couleurs: PackedColorArray = []
	for point: Vector2 in contour:
		couleurs.append(_teinte(point.x / l, point.y / h))
	draw_polygon(contour, couleurs)

	# Disque décoratif, rogné aux bords du bandeau.
	var disque: PackedVector2Array = []
	var centre := Vector2(l * 0.58, h * 0.02)
	var r: float = l * 0.35
	for i: int in 64:
		disque.append(centre + Vector2.from_angle(TAU * i / 64.0) * r)
	var teinte_disque: Color = couleur.lightened(0.12)
	teinte_disque.a = 0.55
	for morceau: PackedVector2Array in Geometry2D.intersect_polygons(disque, contour):
		draw_colored_polygon(morceau, teinte_disque)


# Image choisie par l'utilisateur : elle remplit le bandeau (recadrée, sans
# déformation), assombrie vers le bas pour que le sigle reste lisible.
func _dessiner_image(contour: PackedVector2Array, l: float, h: float) -> void:
	var taille_image: Vector2 = image.get_size()
	var echelle: float = maxf(l / taille_image.x, h / taille_image.y)
	var affiche: Vector2 = taille_image * echelle
	var decalage: Vector2 = (affiche - Vector2(l, h)) / 2.0
	var uvs: PackedVector2Array = []
	var blancs: PackedColorArray = []
	var voile: PackedColorArray = []
	for point: Vector2 in contour:
		uvs.append((point + decalage) / affiche)
		blancs.append(Color.WHITE)
		voile.append(Color(0, 0, 0, 0.6 * clampf(point.y / h, 0.0, 1.0) ** 1.5))
	draw_polygon(contour, blancs, uvs, image)
	draw_polygon(contour, voile)
	# Liseré de la couleur de la console, en bas du bandeau.
	draw_rect(Rect2(0, h - 3, l, 3), couleur)


func _teinte(x: float, y: float) -> Color:
	var vif: Color = couleur.darkened(0.05)
	var sombre: Color = couleur.lerp(fond, 0.82)
	return vif.lerp(sombre, clampf(x * 0.75 + y * 0.35, 0.0, 1.0))


# Rectangle aux coins supérieurs arrondis, sens horaire.
func _contour(l: float, h: float) -> PackedVector2Array:
	var r: float = minf(rayon_coins, minf(l, h) / 2.0)
	var points: PackedVector2Array = []
	for i: int in 9:
		points.append(Vector2(r, r) + Vector2.from_angle(PI + PI / 2.0 * i / 8.0) * r)
	for i: int in 9:
		points.append(Vector2(l - r, r) + Vector2.from_angle(-PI / 2.0 + PI / 2.0 * i / 8.0) * r)
	points.append(Vector2(l, h))
	points.append(Vector2(0, h))
	return points
