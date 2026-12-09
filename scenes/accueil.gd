extends Page
## Accueil : reprise rapide du dernier jeu, chiffres de la collection, favoris, consoles.

var _bouton_reprendre: Button


func titre_page() -> String:
	return tr("Accueil")


## À l'ouverture, A relance directement le dernier jeu.
func controle_initial() -> Control:
	if is_instance_valid(_bouton_reprendre):
		return _bouton_reprendre
	return super()


func _ready() -> void:
	var colonne: VBoxContainer = creer_colonne()
	var consoles: Array[String] = Bibliotheque.consoles()
	var total: int = Bibliotheque.nombre_total()
	var sous_titre: String = tr("Reprenez là où vous vous étiez arrêté.")
	if Config.mode_demo:
		sous_titre += " · " + tr("données d'exemple")
	# Accueil personnel : le nom du profil plutôt qu'une devise.
	var nom_profil: String = String(Profils.actif().get("nom", ""))
	entete(colonne, tr("Bon retour, %s") % nom_profil if not nom_profil.is_empty() else tr("Accueil"), sous_titre)
	# Nouvelle version : un rappel discret, l'installation se fait dans À propos.
	var maj: Dictionary = MiseAJour.disponible()
	if not maj.is_empty():
		var rappel := HBoxContainer.new()
		var b: Button = bouton(tr("Version %s disponible : voir la mise à jour") % maj["version"], "maj_accueil", "actualiser",
			demander.bind("parametres", {"onglet": "a_propos"}))
		b.theme_type_variation = "BoutonDoux"
		rappel.add_child(b)
		colonne.add_child(rappel)

	if total == 0:
		message(colonne, tr("Aucun jeu trouvé. Vérifiez vos dossiers de ROMs dans les Paramètres, puis relancez la recherche des jeux."))
		colonne.add_child(bouton(tr("Ouvrir les paramètres"), "parametres", "parametres", demander.bind("parametres", {})))
		return

	var dernier: Dictionary = Bibliotheque.dernier_joue()
	if not dernier.is_empty():
		colonne.add_child(_reprise(dernier))
	else:
		# Nouveau profil : pas de partie à reprendre, mais de quoi commencer.
		var depart := HBoxContainer.new()
		depart.add_child(_bouton_hasard())
		colonne.add_child(depart)
	statistiques_collection(colonne)
	# Le dernier jeu est déjà mis en avant : l'étagère montre les suivants.
	var recents: Array[Dictionary] = Bibliotheque.recents(13)
	etagere(colonne, tr("Récemment joués"), cartes_jeux(recents.slice(1)))
	etagere(colonne, tr("Favoris"), cartes_jeux(Bibliotheque.favoris()))
	# Les consoles en briques, sur plusieurs rangées : plus lisible qu'un long défilement.
	titre_section(colonne, tr("Vos consoles"))
	grille(colonne, cartes_consoles(consoles))


# --- Reprise rapide ---
# Bandeau du dernier jeu lancé : illustration en fond, titre, temps de jeu,
# dernière session, et le bouton Reprendre qui a le focus à l'ouverture.

const HAUTEUR_REPRISE: float = 230.0


func _reprise(fiche: Dictionary) -> Control:
	var e: float = echelle()
	var p: Palette = Config.palette()
	var console: String = Bibliotheque.console_de(fiche["id"])
	var couleur: Color = Plateformes.couleur(console)

	var cadre: PanelContainer = Affichage.cadre_arrondi(16 * e, Color(p.accent, 0.25), Color(p.ombre, 0.35), 18 * e, Vector2(0, 8) * e)
	cadre.custom_minimum_size.y = HAUTEUR_REPRISE * e
	var interieur: Control = cadre.get_meta("interieur")
	# Fond : aux couleurs de la console, puis l'illustration du jeu quand elle arrive.
	interieur.add_child(Affichage.rect_degrade(PackedColorArray([couleur.darkened(0.55), p.surface]), PackedFloat32Array([0.0, 1.0]), 110.0))
	var image := TextureRect.new()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.modulate.a = 0.0
	interieur.add_child(image)
	var medias: Dictionary = fiche["medias"] if fiche["medias"] is Dictionary else {}
	for cle: String in ["fanart", "capture", "titre_ecran", "jaquette"]:
		var relatif: String = String(medias.get(cle, ""))
		if not relatif.is_empty() and FileAccess.file_exists(Config.chemin_donnees(relatif)):
			var ref: WeakRef = weakref(image)
			Scraper.texture(relatif, func(tex: Texture2D) -> void:
				var vivante: TextureRect = ref.get_ref() as TextureRect
				if tex != null and vivante != null:
					vivante.texture = tex
					vivante.create_tween().tween_property(vivante, "modulate:a", 0.55, 0.3))
			break
	# Voile sombre à gauche : le texte reste lisible sur n'importe quelle image.
	interieur.add_child(Affichage.rect_degrade(PackedColorArray([Color(p.fond, 0.96), Color(p.fond, 0.75), Color(p.fond, 0.1)]),
		PackedFloat32Array([0.0, 0.45, 1.0]), 90.0))

	var marge := MarginContainer.new()
	for cote: String in ["left", "right"]:
		marge.add_theme_constant_override("margin_" + cote, roundi(30 * e))
	for cote: String in ["top", "bottom"]:
		marge.add_theme_constant_override("margin_" + cote, roundi(24 * e))
	Affichage.poser_dessus(cadre, marge)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(28 * e))
	marge.add_child(ligne)

	var textes := VBoxContainer.new()
	textes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	textes.alignment = BoxContainer.ALIGNMENT_CENTER
	textes.add_theme_constant_override("separation", roundi(6 * e))
	ligne.add_child(textes)
	var surtitre := Label.new()
	surtitre.theme_type_variation = "Surtitre"
	surtitre.text = tr("Reprendre").to_upper()
	surtitre.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	surtitre.add_theme_color_override("font_color", p.accent_doux())
	textes.add_child(surtitre)
	var titre := Label.new()
	titre.text = fiche["titre"]
	titre.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	titre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titre.max_lines_visible = 2
	titre.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	titre.add_theme_font_override("font", FabriqueTheme.police_titre_jeu(0))
	titre.add_theme_font_size_override("font_size", roundi(40 * e))
	textes.add_child(titre)
	var details := Label.new()
	details.theme_type_variation = "TexteSecondaire"
	details.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	details.text = "  ·  ".join(PackedStringArray([
		Plateformes.nom(console),
		tr("%s de jeu") % Affichage.duree(int(fiche["temps_jeu_s"])),
		tr("Dernière session le %s") % Affichage.date(fiche["derniere_session"]),
	] + ([tr("reprise sur la sauvegarde de fin de partie")] if not Lanceur.etat_reprise(fiche).is_empty() else [])))
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	textes.add_child(details)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", roundi(10 * e))
	var espace := Control.new()
	espace.custom_minimum_size.y = 8 * e
	textes.add_child(espace)
	textes.add_child(actions)
	_bouton_reprendre = bouton(tr("Reprendre la partie"), "reprendre", "jouer", _relancer.bind(fiche["id"]))
	_bouton_reprendre.theme_type_variation = "BoutonAccent"
	actions.add_child(_bouton_reprendre)
	var voir: Button = bouton(tr("Voir la fiche"), "reprendre_fiche", "", demander.bind("fiche_jeu", {"id": fiche["id"]}))
	voir.theme_type_variation = "BoutonDoux"
	actions.add_child(voir)
	actions.add_child(_bouton_hasard())

	# Jaquette à droite, sauf au format étroit.
	if Config.format_effectif() != "tactile" and get_viewport_rect().size.x > 900.0:
		var ratio: float = Bibliotheque.ratio_jaquette(fiche)
		var hauteur: float = (HAUTEUR_REPRISE - 48.0) * e
		var jaquette: PanelContainer = Affichage.jaquette(fiche, console, Vector2(hauteur * ratio, hauteur), e)
		jaquette.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ligne.add_child(jaquette)
	return cadre


func _relancer(id: String) -> void:
	# Sur la dernière sauvegarde de l'émulateur quand elle existe.
	Lanceur.lancer(id, true)


# Un jeu tiré au sort (jamais lancé de préférence) : sa fiche s'ouvre.
func _bouton_hasard() -> Button:
	var b: Button = bouton(tr("Un jeu au hasard"), "hasard", "decouvrir", func() -> void:
		var fiche: Dictionary = Bibliotheque.jeu_au_hasard()
		if not fiche.is_empty():
			demander("fiche_jeu", {"id": fiche["id"]}))
	b.theme_type_variation = "BoutonDoux"
	return b
