class_name BarreLaterale
extends PanelContainer
## Barre de navigation en sections (Espace, Ma collection, Plateformes) avec
## compteurs : complète (bureau/TV), réduite aux icônes (portable), ou placée
## dans le tiroir (tactile). Dessin de la maquette : 228 px, entrées de 40 px.
# Entrées : accueil, rechercher, consoles, favoris, recents, a_terminer,
# console:<id>, parametres, quitter.

signal entree_choisie(entree: String)

## Largeur de la maquette à 1536 px ; 180 px sous 1110 px de large.
const LARGEUR: float = 228.0
const LARGEUR_ETROITE: float = 180.0
const LARGEUR_COMPACTE: float = 88.0
const HAUTEUR_ENTREE: float = 40.0

var active: String = "accueil"
var _compact: bool = false
var _etroite: bool = false
var _boutons: Dictionary = {}
var _compteurs: Dictionary = {}


func _ready() -> void:
	Bibliotheque.jeu_modifie.connect(func(_id: String) -> void: actualiser_compteurs())


func definir_compact(compact: bool) -> void:
	_compact = compact


## Fenêtre étroite (moins de 1110 px) : la barre passe à 180 px.
func definir_etroite(etroite: bool) -> void:
	_etroite = etroite
	_appliquer_largeur()


func _appliquer_largeur() -> void:
	var largeur: float = LARGEUR_COMPACTE if _compact else (LARGEUR_ETROITE if _etroite else LARGEUR)
	custom_minimum_size = Vector2(largeur * Config.palette().echelle, 0)


func definir_active(entree: String) -> void:
	active = entree
	var visible_actif: String = _entree_visible(entree)
	for cle: String in _boutons:
		var b: Button = _boutons[cle]
		var actif: bool = cle == visible_actif
		b.theme_type_variation = "EntreeBarreActive" if actif else "EntreeBarre"
		# L'icône de l'entrée active prend la teinte cuivrée du texte.
		var image: Variant = b.get_meta("icone") if b.has_meta("icone") else null
		if image is TextureRect:
			(image as TextureRect).modulate = Config.palette().accent_doux() if actif else Config.palette().texte_secondaire
		var libelle: Variant = b.get_meta("libelle") if b.has_meta("libelle") else null
		if libelle is Label:
			(libelle as Label).add_theme_color_override("font_color", Config.palette().accent_doux() if actif else Config.palette().texte_clair())


## Bouton d'une entrée (repli : l'entrée active).
func bouton(entree: String) -> Button:
	return _boutons.get(entree, bouton_actif())


func bouton_actif() -> Button:
	return _boutons.get(_entree_visible(active), _boutons.get("accueil"))


# Sans entrée pour la console (format réduit), « Toutes les consoles » la représente.
func _entree_visible(entree: String) -> String:
	if not _boutons.has(entree) and entree.begins_with("console:"):
		return "consoles"
	return entree


# Filet clair à droite, par-dessus le dégradé du fond.
func _draw() -> void:
	var p: Palette = Config.palette()
	draw_line(Vector2(size.x - 0.5, 0), Vector2(size.x - 0.5, size.y), Color(p.texte_secondaire.lightened(0.3), 0.15), 1.0)


## Recrée le contenu, après un changement de thème, de format ou de bibliothèque.
func reconstruire() -> void:
	for enfant: Node in get_children():
		remove_child(enfant)
		enfant.queue_free()
	_boutons.clear()
	_compteurs.clear()

	var e: float = Config.palette().echelle
	theme_type_variation = "BarreLaterale"
	_appliquer_largeur()
	queue_redraw()

	var marge := MarginContainer.new()
	var m: int = roundi((10 if _compact else 15) * e)
	marge.add_theme_constant_override("margin_left", m)
	marge.add_theme_constant_override("margin_right", m)
	marge.add_theme_constant_override("margin_top", roundi(24 * e))
	marge.add_theme_constant_override("margin_bottom", roundi(18 * e))
	add_child(marge)

	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 0)
	marge.add_child(colonne)
	colonne.add_child(_entete(e))

	# Les plateformes peuvent être nombreuses : la partie centrale défile.
	var defilement := ScrollContainer.new()
	defilement.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defilement.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	defilement.follow_focus = true
	colonne.add_child(defilement)
	var liste := VBoxContainer.new()
	liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	liste.add_theme_constant_override("separation", 0)
	defilement.add_child(liste)

	var ordre: Array[Button] = []
	_section(liste, tr("Espace"), e, true)
	# Profil actif en tête : un appui ouvre « Qui joue ? ».
	var profil: Button = _entree(liste, "profil", String(Profils.actif().get("nom", "")), "", e)
	profil.tooltip_text = tr("Changer de profil")
	ordre.append(profil)
	ordre.append(_entree(liste, "accueil", tr("Accueil"), "accueil", e))
	ordre.append(_entree(liste, "rechercher", tr("Rechercher"), "rechercher", e))
	ordre.append(_entree(liste, "statistiques", tr("Statistiques"), "statistiques", e))

	_section(liste, tr("Ma collection"), e)
	ordre.append(_entree(liste, "consoles", tr("Toutes les consoles"), "consoles", e))
	ordre.append(_entree(liste, "favoris", tr("Favoris"), "favoris", e))
	ordre.append(_entree(liste, "recents", tr("Récemment joués"), "recents", e))
	ordre.append(_entree(liste, "a_terminer", tr("À terminer"), "a_terminer", e))
	# Collections personnelles, sous les collections automatiques.
	for c: Dictionary in Bibliotheque.collections():
		ordre.append(_entree(liste, "collection:" + String(c["id"]), String(c["nom"]), "decouvrir" if c.get("regles") is Dictionary else "collection", e))

	# En format réduit, les plateformes restent accessibles par « Toutes les consoles ».
	var consoles: Array[String] = Bibliotheque.consoles()
	if not _compact and not consoles.is_empty():
		_section(liste, tr("Plateformes"), e)
		for id: String in consoles:
			ordre.append(_entree(liste, "console:" + id, Plateformes.nom(id), "", e, Plateformes.couleur(id)))

	# Pied : réglages, et la sortie en petit bouton carré à côté.
	var espace := Control.new()
	espace.custom_minimum_size.y = 22 * e
	colonne.add_child(espace)
	var filet := ColorRect.new()
	filet.color = Config.palette().filet()
	filet.custom_minimum_size = Vector2(0, 1)
	colonne.add_child(filet)
	var pied: BoxContainer = VBoxContainer.new() if _compact else HBoxContainer.new()
	pied.add_theme_constant_override("separation", roundi(4 * e))
	colonne.add_child(pied)
	var parametres: Button = _entree(pied, "parametres", tr("Paramètres"), "parametres", e)
	parametres.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ordre.append(parametres)
	var quitter: Button = _entree(pied, "quitter", tr("Quitter"), "quitter", e, Color.TRANSPARENT, true)
	ordre.append(quitter)

	actualiser_compteurs()
	_chainer(ordre)
	definir_active(active)


func actualiser_compteurs() -> void:
	var valeurs: Dictionary = {
		"consoles": Bibliotheque.nombre_total(),
		"favoris": Bibliotheque.compter_favoris(),
		"a_terminer": Bibliotheque.compter_statut("en-cours"),
	}
	for cle: String in _compteurs:
		var libelle: Label = _compteurs[cle]
		if not is_instance_valid(libelle):
			continue
		var n: int = 0
		if valeurs.has(cle):
			n = valeurs[cle]
		elif cle.begins_with("collection:"):
			n = Bibliotheque.compter_collection(cle.trim_prefix("collection:"))
		else:
			n = Bibliotheque.nombre_jeux(cle.trim_prefix("console:"))
		libelle.text = _milliers(n) if n > 0 else ""


# « 1 261 » : milliers séparés par une espace fine insécable, à la française.
static func _milliers(n: int) -> String:
	var chiffres: String = str(n)
	var resultat: String = ""
	while chiffres.length() > 3:
		resultat = " " + chiffres.right(3) + resultat
		chiffres = chiffres.left(chiffres.length() - 3)
	return chiffres + resultat


# Ordre fixe haut/bas entre les entrées : sans lui, Godot choisit l'élément
# le plus proche à l'écran, et une carte de la page passe avant « Quitter »,
# isolé en bas de la barre. Les extrémités pointent sur elles-mêmes pour que
# le focus ne quitte pas la barre par le haut, le bas ou la gauche.
func _chainer(boutons: Array[Button]) -> void:
	for i: int in boutons.size():
		var b: Button = boutons[i]
		var precedent: Button = boutons[i - 1] if i > 0 else b
		var suivant: Button = boutons[i + 1] if i < boutons.size() - 1 else b
		b.focus_neighbor_top = b.get_path_to(precedent)
		b.focus_neighbor_bottom = b.get_path_to(suivant)
		b.focus_neighbor_left = b.get_path_to(b)
		b.focus_previous = b.focus_neighbor_top
		b.focus_next = b.focus_neighbor_bottom


# Emblème cuivré, « Aegis » + « FE » en accent, devise dessous (marge basse 24 px).
func _entete(e: float) -> Control:
	var p: Palette = Config.palette()
	var marge := MarginContainer.new()
	marge.add_theme_constant_override("margin_left", roundi((0 if _compact else 6) * e))
	marge.add_theme_constant_override("margin_bottom", roundi(24 * e))
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(12 * e))
	ligne.alignment = BoxContainer.ALIGNMENT_CENTER if _compact else BoxContainer.ALIGNMENT_BEGIN
	marge.add_child(ligne)
	ligne.add_child(_embleme(e))

	if not _compact:
		var bloc := VBoxContainer.new()
		bloc.add_theme_constant_override("separation", roundi(1 * e))
		bloc.alignment = BoxContainer.ALIGNMENT_CENTER
		ligne.add_child(bloc)
		var nom := RichTextLabel.new()
		nom.bbcode_enabled = true
		nom.fit_content = true
		nom.autowrap_mode = TextServer.AUTOWRAP_OFF
		nom.scroll_active = false
		nom.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nom.add_theme_font_override("normal_font", FabriqueTheme.police(800, false, -1))
		nom.add_theme_font_size_override("normal_font_size", roundi(25 * e))
		nom.add_theme_color_override("default_color", p.texte)
		nom.text = "Aegis[color=#%s]FE[/color]" % p.accent.to_html(false)
		bloc.add_child(nom)
		var devise := Label.new()
		devise.text = tr("Votre musée du jeu")
		devise.add_theme_font_size_override("font_size", roundi(11 * e))
		devise.add_theme_color_override("font_color", p.texte_secondaire.lightened(0.2))
		bloc.add_child(devise)
	return marge


# Carré arrondi de 34 px en dégradé cuivré, losange sombre dessiné dedans.
func _embleme(e: float) -> Control:
	var p: Palette = Config.palette()
	var cote: float = 34 * e
	var cadre: PanelContainer = Affichage.cadre_arrondi(10 * e, Color.TRANSPARENT, Color(p.logo_halo, 0.27), 13 * e, Vector2(0, 6) * e)
	cadre.custom_minimum_size = Vector2(cote, cote)
	cadre.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var interieur: Control = cadre.get_meta("interieur")
	var fond := TextureRect.new()
	fond.texture = FabriqueTheme.degrade(PackedColorArray([p.logo_clair, p.logo_fonce]), PackedFloat32Array([0.0, 1.0]), 145.0)
	fond.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fond.stretch_mode = TextureRect.STRETCH_SCALE
	interieur.add_child(fond)
	var dessin := Control.new()
	var trait_sombre: Color = p.logo_trait
	dessin.draw.connect(func() -> void:
		var m: Vector2 = dessin.size / 2.0
		var r: float = cote * 0.3
		var ext := PackedVector2Array([m + Vector2(0, -r), m + Vector2(r, 0), m + Vector2(0, r), m + Vector2(-r, 0), m + Vector2(0, -r)])
		dessin.draw_polyline(ext, trait_sombre, maxf(1.2, 1.55 * e), true)
		var ri: float = r * 0.5
		var int_ := PackedVector2Array([m + Vector2(0, -ri), m + Vector2(ri, 0), m + Vector2(0, ri), m + Vector2(-ri, 0), m + Vector2(0, -ri)])
		dessin.draw_polyline(int_, trait_sombre, maxf(1.2, 1.55 * e), true)
	)
	interieur.add_child(dessin)
	Affichage.ignorer_souris(cadre)
	return cadre


# Titre de groupe : 10 px en capitales espacées, marges 18 / 10 / 7.
func _section(parent: Control, titre: String, e: float, premier: bool = false) -> void:
	if _compact:
		var espace := Control.new()
		espace.custom_minimum_size = Vector2(0, (0 if premier else 14) * e)
		parent.add_child(espace)
		return
	var marge := MarginContainer.new()
	marge.add_theme_constant_override("margin_left", roundi(10 * e))
	marge.add_theme_constant_override("margin_top", roundi(18 * e))
	marge.add_theme_constant_override("margin_bottom", roundi(7 * e))
	var libelle := Label.new()
	libelle.text = titre.to_upper()
	libelle.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	libelle.add_theme_font_override("font", FabriqueTheme.police(650, false, roundi(1.6 * e)))
	libelle.add_theme_font_size_override("font_size", roundi(10 * e))
	libelle.add_theme_color_override("font_color", Config.palette().texte_secondaire.darkened(0.08))
	marge.add_child(libelle)
	parent.add_child(marge)


## Entrée : icône (ou pastille de couleur pour une console), libellé, compteur.
## « carre » : bouton d'icône seule (Quitter, à côté de Paramètres).
func _entree(parent: Control, entree: String, texte: String, icone: String, e: float, pastille: Color = Color.TRANSPARENT, carre: bool = false) -> Button:
	var p: Palette = Config.palette()
	var b := Button.new()
	b.theme_type_variation = "EntreeBarre"
	b.focus_mode = Control.FOCUS_ALL
	b.tooltip_text = texte
	var tactile: bool = Config.format_effectif() == "tactile"
	var hauteur: float = (56.0 if tactile else HAUTEUR_ENTREE) * e
	b.custom_minimum_size = Vector2(hauteur if carre else 0.0, hauteur)
	var icone_seule: bool = _compact or carre

	var marge := MarginContainer.new()
	marge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	marge.add_theme_constant_override("margin_left", roundi((0 if icone_seule else 10) * e))
	marge.add_theme_constant_override("margin_right", roundi((0 if icone_seule else 10) * e))
	b.add_child(marge)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(10 * e))
	ligne.alignment = BoxContainer.ALIGNMENT_CENTER if icone_seule else BoxContainer.ALIGNMENT_BEGIN
	marge.add_child(ligne)

	# Icône ou pastille dans une case de 19 px : les libellés restent alignés.
	if entree == "profil":
		# Avatar un peu plus grand que les icônes, centré sur la même colonne.
		var case_avatar := CenterContainer.new()
		case_avatar.custom_minimum_size = Vector2(19, 19) * e * (1.2 if _compact else 1.0)
		case_avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		case_avatar.add_child(Avatar.creer(Profils.actif(), (30 if _compact else 26) * e))
		ligne.add_child(case_avatar)
	elif not icone.is_empty():
		var image := TextureRect.new()
		image.texture = load("res://icones/%s.svg" % icone)
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.custom_minimum_size = Vector2(19, 19) * e * (1.2 if _compact else 1.0)
		image.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		image.modulate = p.texte_secondaire
		ligne.add_child(image)
		b.set_meta("icone", image)
	else:
		var case := CenterContainer.new()
		case.custom_minimum_size = Vector2(19, 19) * e
		case.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var point := Panel.new()
		var rond := StyleBoxFlat.new()
		rond.bg_color = pastille
		rond.set_corner_radius_all(99)
		rond.anti_aliasing = true
		point.add_theme_stylebox_override("panel", rond)
		point.custom_minimum_size = Vector2(7, 7) * e
		case.add_child(point)
		ligne.add_child(case)

	if not icone_seule:
		var libelle := Label.new()
		libelle.text = texte
		libelle.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		libelle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		libelle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		libelle.add_theme_font_size_override("font_size", roundi(13 * e))
		ligne.add_child(libelle)
		if entree in ["consoles", "favoris", "a_terminer"] or entree.begins_with("console:") or entree.begins_with("collection:"):
			var compte := Label.new()
			compte.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			compte.add_theme_font_size_override("font_size", roundi(11 * e))
			compte.add_theme_color_override("font_color", p.texte_secondaire)
			ligne.add_child(compte)
			_compteurs[entree] = compte
		b.set_meta("libelle", libelle)

	Affichage.ignorer_souris(marge)
	b.pressed.connect(func() -> void: entree_choisie.emit(entree))
	Affichage.focus_au_survol(b)
	parent.add_child(b)
	_boutons[entree] = b
	return b


