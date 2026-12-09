extends Page
## « Qui joue ? » : choix du profil, au démarrage quand il y en a plusieurs, ou
## depuis la barre latérale. Pas de mot de passe : un appui suffit.
# Le cadre masque la barre latérale tant que cet écran est ouvert.

const TAILLE_CARTE: Vector2 = Vector2(210, 250)
const DIAMETRE: float = 132.0


func titre_page() -> String:
	return tr("Qui joue ?")


func _ready() -> void:
	var colonne: VBoxContainer = creer_colonne()
	entete(colonne, tr("Qui joue ?"), tr("Favoris, temps de jeu et parties en cours sont propres à chaque profil."))
	var cartes: Array[Control] = []
	for profil: Dictionary in Profils.profils():
		cartes.append(_carte(profil))
	if Profils.gere():
		cartes.append(_carte_ajout())
	grille(colonne, cartes)


func controle_initial() -> Control:
	var actif: Control = controle_pour_cle("profil_" + Profils.id_actif())
	return actif if actif != null else super()


## B / Échap : retour à la page d'avant si l'écran a été ouvert depuis la barre latérale.
func gerer_retour() -> bool:
	if parametres.get("retour", false):
		demander("profil_choisi")
	return true


func _carte(profil: Dictionary) -> Button:
	var id: String = profil["id"]
	var carte: Button = _cadre_carte("profil_" + id, String(profil["nom"]))
	var colonne: VBoxContainer = carte.get_meta("colonne")
	colonne.add_child(Avatar.creer(profil, DIAMETRE * echelle()))
	colonne.add_child(_nom(String(profil["nom"]), "Gras"))
	carte.pressed.connect(func() -> void:
		Profils.choisir(id)
		demander("profil_choisi")
	)
	return carte


# Nouveau profil : il devient actif, et ses réglages (nom, avatar) s'ouvrent.
func _carte_ajout() -> Button:
	var e: float = echelle()
	var p: Palette = Config.palette()
	var carte: Button = _cadre_carte("profil_ajouter", tr("Ajouter un profil"))
	var colonne: VBoxContainer = carte.get_meta("colonne")
	var rond := PanelContainer.new()
	rond.custom_minimum_size = Vector2(DIAMETRE, DIAMETRE) * e
	rond.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var style := StyleBoxFlat.new()
	style.bg_color = p.surface_2
	style.set_corner_radius_all(roundi(DIAMETRE * e / 2.0))
	style.set_border_width_all(maxi(1, roundi(2 * e)))
	style.border_color = p.bordure
	style.anti_aliasing = true
	rond.add_theme_stylebox_override("panel", style)
	var icone := TextureRect.new()
	icone.texture = preload("res://icones/ajouter.svg")
	icone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icone.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icone.custom_minimum_size = Vector2(44, 44) * e
	icone.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icone.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icone.modulate = p.texte_secondaire
	rond.add_child(icone)
	colonne.add_child(rond)
	colonne.add_child(_nom(tr("Ajouter un profil"), "TexteSecondaire"))
	carte.pressed.connect(func() -> void:
		var id: String = Profils.creer()
		if id.is_empty():
			return
		Profils.choisir(id)
		demander("profil_choisi", {"vers": "parametres", "onglet": "profils", "profil": id})
	)
	return carte


func _cadre_carte(cle: String, libelle: String) -> Button:
	var e: float = echelle()
	var carte := Button.new()
	carte.theme_type_variation = "Carte"
	carte.focus_mode = Control.FOCUS_ALL
	carte.custom_minimum_size = TAILLE_CARTE * e
	carte.tooltip_text = libelle
	carte.set_meta("cle", cle)
	var marge := MarginContainer.new()
	marge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for cote: String in ["left", "right", "top", "bottom"]:
		marge.add_theme_constant_override("margin_" + cote, roundi(18 * e))
	carte.add_child(marge)
	var colonne := VBoxContainer.new()
	colonne.alignment = BoxContainer.ALIGNMENT_CENTER
	colonne.add_theme_constant_override("separation", roundi(16 * e))
	marge.add_child(colonne)
	carte.set_meta("colonne", colonne)
	Affichage.focus_au_survol(carte)
	Affichage.animer_focus(carte)
	carte.ready.connect(Affichage.ignorer_souris.bind(marge))
	return carte


func _nom(texte: String, variation: String) -> Label:
	var libelle := Label.new()
	libelle.theme_type_variation = variation
	libelle.text = texte
	libelle.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	libelle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	libelle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	libelle.add_theme_font_size_override("font_size", roundi(18 * echelle()))
	return libelle
