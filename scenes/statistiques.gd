extends Page
## Statistiques du profil actif : temps de jeu par semaine et par console, jeux
## les plus joués, séries de jours, et le bilan de l'année.


func titre_page() -> String:
	return tr("Statistiques")


func _ready() -> void:
	var colonne: VBoxContainer = creer_colonne()
	var nom: String = String(Profils.actif().get("nom", ""))
	entete(colonne, tr("Statistiques"), tr("Le temps de jeu de %s.") % nom if not nom.is_empty() else "")
	var fiches: Array = []
	for console: String in Bibliotheque.consoles():
		fiches.append_array(Bibliotheque.jeux(console))
	var s: Dictionary = Statistiques.calculer(Profils.sessions(Profils.id_actif()), fiches, Time.get_datetime_string_from_system())
	if int(s["total_s"]) == 0:
		message(colonne, tr("Pas encore de partie : les statistiques apparaîtront après votre premier jeu."))
		colonne.add_child(bouton(tr("Retour à l'accueil"), "accueil", "accueil", demander.bind("accueil", {})))
		return

	statistiques(colonne, [
		["recents", tr("Temps de jeu"), tr("%d h") % floori(int(s["total_s"]) / 3600.0), tr("au total")],
		["jouer", tr("Cette semaine"), Affichage.duree(int(s["cette_semaine_s"])) if int(s["cette_semaine_s"]) > 0 else "0", tr("de jeu")],
		["decouvrir", tr("Série en cours"), str(s["serie"]), Affichage.nombre(int(s["serie"]), "jour d'affilée", "jours d'affilée")],
		["termine", tr("Meilleure série"), str(s["meilleure_serie"]), Affichage.nombre(int(s["meilleure_serie"]), "jour", "jours")],
	])

	titre_section(colonne, tr("Les %d dernières semaines") % Statistiques.SEMAINES)
	colonne.add_child(_histogramme(s["semaines"]))

	titre_section(colonne, tr("Par console"))
	colonne.add_child(_barres_consoles(s["par_console"], int(s["total_s"])))

	var plus_joues: Array[Dictionary] = []
	for paire: Array in s["plus_joues"]:
		var fiche: Dictionary = Bibliotheque.jeu(paire[0])
		if not fiche.is_empty():
			plus_joues.append(fiche)
	etagere(colonne, tr("Les plus joués"), cartes_jeux(plus_joues))

	_bilan(colonne, s["annee"])
	# La manette doit pouvoir atteindre le bas de la page.
	colonne.add_child(bouton(tr("Retour à l'accueil"), "accueil", "accueil", demander.bind("accueil", {})))


# Barres verticales, une par semaine ; la semaine en cours en cuivre.
func _histogramme(semaines: Array) -> Control:
	var e: float = echelle()
	var p: Palette = Config.palette()
	var maximum: int = 1
	for v: int in semaines:
		maximum = maxi(maximum, v)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(14 * e))
	for i: int in semaines.size():
		var v: int = semaines[i]
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.alignment = BoxContainer.ALIGNMENT_END
		col.custom_minimum_size.y = 170 * e
		var valeur := Label.new()
		valeur.text = Affichage.duree(v) if v > 0 else "—"
		valeur.theme_type_variation = "TexteSecondaire"
		valeur.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		valeur.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		col.add_child(valeur)
		var barre := Panel.new()
		var style := StyleBoxFlat.new()
		style.bg_color = p.accent if i == semaines.size() - 1 else p.surface_2.lerp(p.texte_secondaire, 0.35)
		style.set_corner_radius_all(roundi(4 * e))
		barre.add_theme_stylebox_override("panel", style)
		barre.custom_minimum_size.y = maxf(4.0, 120.0 * v / maximum) * e
		col.add_child(barre)
		var legende := Label.new()
		legende.text = tr("Cette semaine") if i == semaines.size() - 1 else tr("il y a %d sem.") % (semaines.size() - 1 - i)
		legende.theme_type_variation = "TexteSecondaire"
		legende.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		legende.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		col.add_child(legende)
		ligne.add_child(col)
	return ligne


# Une barre horizontale par console, à sa couleur, triée par temps de jeu.
func _barres_consoles(par_console: Dictionary, total: int) -> Control:
	var e: float = echelle()
	var p: Palette = Config.palette()
	var liste := VBoxContainer.new()
	liste.add_theme_constant_override("separation", roundi(8 * e))
	var consoles: Array = par_console.keys()
	consoles.sort_custom(func(a: String, b: String) -> bool: return par_console[a] > par_console[b])
	var maximum: int = maxi(1, int(par_console[consoles[0]])) if not consoles.is_empty() else 1
	for console: String in consoles:
		var ligne := HBoxContainer.new()
		ligne.add_theme_constant_override("separation", roundi(12 * e))
		var nom := Label.new()
		nom.text = Plateformes.nom(console)
		nom.custom_minimum_size.x = 220 * e
		nom.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		ligne.add_child(nom)
		var piste := Control.new()
		piste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		piste.custom_minimum_size.y = 14 * e
		var fond := Panel.new()
		var sf := StyleBoxFlat.new()
		sf.bg_color = p.surface_2
		sf.set_corner_radius_all(roundi(7 * e))
		fond.add_theme_stylebox_override("panel", sf)
		fond.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		piste.add_child(fond)
		var plein := Panel.new()
		var sp := StyleBoxFlat.new()
		sp.bg_color = Plateformes.couleur(console)
		sp.set_corner_radius_all(roundi(7 * e))
		plein.add_theme_stylebox_override("panel", sp)
		plein.anchor_bottom = 1.0
		plein.anchor_right = float(par_console[console]) / maximum
		piste.add_child(plein)
		ligne.add_child(piste)
		var valeur := Label.new()
		valeur.text = "%s · %d %%" % [Affichage.duree(int(par_console[console])), roundi(100.0 * par_console[console] / maxi(total, 1))]
		valeur.theme_type_variation = "TexteSecondaire"
		valeur.custom_minimum_size.x = 160 * e
		valeur.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		valeur.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		ligne.add_child(valeur)
		liste.add_child(ligne)
	return liste


# Rétrospective de l'année en cours, à partir des sessions notées.
func _bilan(colonne: VBoxContainer, a: Dictionary) -> void:
	titre_section(colonne, tr("Votre année %d") % int(a["annee"]))
	if int(a["sessions"]) == 0:
		message(colonne, tr("Le bilan de l'année se remplit au fil des parties."))
		return
	var lignes: PackedStringArray = [
		tr("%s de jeu en %d parties, sur %d jeux différents.") % [Affichage.duree(int(a["secondes"])), int(a["sessions"]), int(a["jeux"])],
	]
	var prefere: Dictionary = Bibliotheque.jeu(String(a["jeu_prefere"]))
	if not prefere.is_empty():
		lignes.append(tr("Jeu de l'année : %s.") % prefere["titre"])
	if int(a["mois"]) > 0:
		lignes.append(tr("Mois le plus joué : %s.") % tr(Statistiques.MOIS[int(a["mois"]) - 1]))
	for texte: String in lignes:
		var l := Label.new()
		l.text = texte
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		colonne.add_child(l)
