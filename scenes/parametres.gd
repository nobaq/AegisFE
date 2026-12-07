extends Page
## Paramètres : bibliothèque, thème, format d'affichage, à propos.

var _colonne: VBoxContainer
var _etat_scan: Label
var _message: Label
var _etat_jaquettes: Label
var _bouton_importer: Button


func titre_page() -> String:
	return tr("Paramètres")


func _ready() -> void:
	_colonne = creer_colonne()
	Bibliotheque.scan_progression.connect(_sur_progression)
	Bibliotheque.scan_termine.connect(_sur_scan_termine)
	Scraper.import_progression.connect(_sur_import_progression)
	Scraper.import_termine.connect(_sur_import_termine)
	_construire()


func _construire() -> void:
	vider(_colonne)
	entete(_colonne, tr("Paramètres"))
	_bibliotheque()
	_emulateurs()
	_jaquettes()
	_emulateurs_consoles()

	_section(tr("Thème"), tr("Couleurs et taille du texte. Le Mode Canapé agrandit tout pour jouer de loin."),
		[["musee", tr("Sombre Musée")], ["oled", tr("OLED Noir Pur")], ["canape", tr("Mode Canapé")]],
		Config.theme_nom, Config.definir_theme, "theme_")

	_section(tr("Format d'affichage"), tr("Automatique choisit selon l'écran. F11 bascule entre plein écran et fenêtre."),
		[["auto", tr("Automatique")], ["bureau", tr("Bureau / TV")], ["portable", tr("Console portable")], ["tactile", tr("Tactile")]],
		Config.format, Config.definir_format, "format_")

	_a_propos()


func _reconstruire(cle_focus: String) -> void:
	_construire()
	focaliser.call_deferred(cle_focus)


# --- Bibliothèque ---

func _bibliotheque() -> void:
	var bloc: VBoxContainer = _bloc(tr("Bibliothèque"),
		tr("AegisFE lit vos dossiers de ROMs sans jamais les modifier."))
	var e: float = echelle()

	var donnees: String = Config.dossier_donnees if not Config.dossier_donnees.is_empty() else tr("non choisi")
	bloc.add_child(_texte(tr("Dossier de données : %s") % donnees, "TexteSecondaire"))

	for i: int in Config.dossiers_roms.size():
		var chemin: String = Config.dossiers_roms[i]
		var ligne := HBoxContainer.new()
		ligne.add_theme_constant_override("separation", roundi(14 * e))
		var libelle: Label = _texte(tr("ROMs : %s") % chemin, "")
		libelle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# Bouton d'abord : aligné à gauche, il reste dans l'axe des autres boutons pour la manette.
		ligne.add_child(bouton(tr("Retirer"), "retirer_%d" % i, "fermer", _retirer.bind(chemin)))
		ligne.add_child(libelle)
		bloc.add_child(ligne)

	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", roundi(14 * e))
	actions.add_theme_constant_override("v_separation", roundi(14 * e))
	var rescanner: Button = bouton(tr("Rechercher les jeux"), "rescanner", "actualiser", _rescanner)
	rescanner.disabled = Bibliotheque.scan_en_cours()
	actions.add_child(rescanner)
	actions.add_child(bouton(tr("Ajouter un dossier de ROMs…"), "ajouter_roms", "dossier", _parcourir))
	actions.add_child(bouton(tr("Relancer l'assistant"), "assistant", "parametres", demander.bind("assistant", {})))
	bloc.add_child(actions)

	_etat_scan = _texte(_resume_bibliotheque(), "TexteSecondaire")
	bloc.add_child(_etat_scan)
	_message = _texte("", "TexteAccent")
	bloc.add_child(_message)


func _resume_bibliotheque() -> String:
	if Bibliotheque.scan_en_cours():
		return tr("Recherche des jeux en cours…")
	return tr("%d jeux sur %d consoles.") % [Bibliotheque.nombre_total(), Bibliotheque.consoles().size()]


func _rescanner() -> void:
	if Bibliotheque.scanner():
		_etat_scan.text = tr("Recherche des jeux en cours…")
	else:
		_message.text = tr("Ajoutez d'abord un dossier de ROMs.")


func _parcourir() -> void:
	choisir_dossier(tr("Dossier de ROMs"), "", _ajouter)


func _ajouter(chemin: String) -> void:
	var erreur: String = Config.ajouter_dossier_roms(chemin)
	_reconstruire("rescanner")
	if erreur.is_empty():
		_message.text = tr("Dossier ajouté. Lancez « Rechercher les jeux » pour mettre la bibliothèque à jour.")
	else:
		_message.text = erreur


func _retirer(chemin: String) -> void:
	Config.retirer_dossier_roms(chemin)
	_reconstruire("ajouter_roms")
	_message.text = tr("Dossier retiré. Lancez « Rechercher les jeux » pour mettre la bibliothèque à jour.")


func _sur_progression(fait: int, total: int, console: String) -> void:
	if not console.is_empty():
		_etat_scan.text = tr("Analyse : %s (%d sur %d)") % [Plateformes.nom(console), fait + 1, total]


func _sur_scan_termine(_nb_jeux: int, _nb_consoles: int) -> void:
	_reconstruire("rescanner")


# --- Émulateurs ---

func _emulateurs() -> void:
	var bloc: VBoxContainer = _bloc(tr("Émulateurs"),
		tr("AegisFE cherche vos émulateurs dans chacun de ces dossiers (et sous-dossiers). Les commandes de lancement sont décrites dans data/emulateurs_%s.json.") % Lanceur.systeme())
	var e: float = echelle()
	if Config.dossiers_emulateurs.is_empty():
		bloc.add_child(_texte(tr("Aucun dossier d'émulateurs pour l'instant."), "TexteSecondaire"))
	for i: int in Config.dossiers_emulateurs.size():
		var chemin: String = Config.dossiers_emulateurs[i]
		var ligne := HBoxContainer.new()
		ligne.add_theme_constant_override("separation", roundi(14 * e))
		var libelle: Label = _texte(tr("Émulateurs : %s") % chemin, "")
		libelle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# Bouton d'abord : aligné à gauche, il reste dans l'axe des autres boutons pour la manette.
		ligne.add_child(bouton(tr("Retirer"), "retirer_emus_%d" % i, "fermer", _retirer_emulateurs.bind(chemin)))
		ligne.add_child(libelle)
		bloc.add_child(ligne)
	var ajouter: Button = bouton(tr("Ajouter un dossier d'émulateurs…"), "ajouter_emus", "dossier", _parcourir_emulateurs)
	ajouter.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	bloc.add_child(ajouter)

	var ligne_bios := HBoxContainer.new()
	ligne_bios.add_theme_constant_override("separation", roundi(14 * e))
	var bios: String = Config.dossier_bios if not Config.dossier_bios.is_empty() else tr("non choisi")
	var libelle_bios: Label = _texte(tr("Dossier des BIOS : %s") % bios, "")
	libelle_bios.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ligne_bios.add_child(bouton(tr("Choisir…"), "outils_bios", "dossier", _choisir_bios))
	ligne_bios.add_child(libelle_bios)
	bloc.add_child(ligne_bios)


func _parcourir_emulateurs() -> void:
	var depart: String = Config.dossiers_emulateurs[0] if not Config.dossiers_emulateurs.is_empty() else ""
	choisir_dossier(tr("Dossier d'émulateurs"), depart, _ajouter_emulateurs)


func _ajouter_emulateurs(chemin: String) -> void:
	var erreur: String = Config.ajouter_dossier_emulateurs(chemin)
	_reconstruire("ajouter_emus")
	_message.text = erreur if not erreur.is_empty() else tr("Dossier d'émulateurs ajouté.")


func _retirer_emulateurs(chemin: String) -> void:
	Config.retirer_dossier_emulateurs(chemin)
	_reconstruire("ajouter_emus")
	_message.text = tr("Dossier d'émulateurs retiré.")


func _choisir_bios() -> void:
	choisir_dossier(tr("Dossier des BIOS"), Config.dossier_bios, _definir_bios)


func _definir_bios(chemin: String) -> void:
	var erreur: String = Config.definir_dossier_bios(chemin)
	_reconstruire("outils_bios")
	_message.text = erreur if not erreur.is_empty() else tr("Dossier enregistré.")


# --- Jaquettes locales ---

func _jaquettes() -> void:
	var bloc: VBoxContainer = _bloc(tr("Jaquettes"),
		tr("AegisFE reprend les jaquettes de votre dossier Artbox (un dossier par console, comme pour les ROMs) et en garde une copie réduite. L'Artbox n'est jamais modifié."))
	var e: float = echelle()
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(14 * e))
	var valeur: String = Config.dossier_artbox if not Config.dossier_artbox.is_empty() else tr("non choisi")
	var libelle: Label = _texte(tr("Dossier Artbox : %s") % valeur, "")
	libelle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ligne.add_child(bouton(tr("Choisir…"), "artbox_choisir", "dossier", _choisir_artbox))
	ligne.add_child(libelle)
	bloc.add_child(ligne)

	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", roundi(14 * e))
	actions.add_theme_constant_override("v_separation", roundi(14 * e))
	bloc.add_child(actions)
	var detecte: String = Scraper.artbox_detecte()
	if Config.dossier_artbox.is_empty() and not detecte.is_empty():
		actions.add_child(bouton(tr("Utiliser %s") % detecte, "artbox_detecte", "dossier", _definir_artbox.bind(detecte)))
	_bouton_importer = bouton(tr("Importer les jaquettes"), "artbox_importer", "actualiser", _importer_jaquettes)
	_bouton_importer.disabled = Config.dossier_artbox.is_empty() or Scraper.import_en_cours()
	actions.add_child(_bouton_importer)

	_etat_jaquettes = _texte(_resume_jaquettes(), "TexteSecondaire")
	bloc.add_child(_etat_jaquettes)


func _resume_jaquettes() -> String:
	if Scraper.import_en_cours():
		return tr("Import des jaquettes en cours…")
	return tr("%d jeux sur %d ont une jaquette.") % [Bibliotheque.compter_medias("jaquette"), Bibliotheque.nombre_total()]


func _choisir_artbox() -> void:
	var depart: String = Config.dossier_artbox if not Config.dossier_artbox.is_empty() else Scraper.artbox_detecte()
	choisir_dossier(tr("Dossier Artbox"), depart, _definir_artbox)


func _definir_artbox(chemin: String) -> void:
	var erreur: String = Config.definir_dossier_artbox(chemin)
	if erreur.is_empty():
		Scraper.importer_artbox()
	_reconstruire("artbox_importer")
	if not erreur.is_empty():
		_message.text = erreur


func _importer_jaquettes() -> void:
	if not Scraper.importer_artbox():
		_etat_jaquettes.text = _resume_jaquettes() + " " + tr("Rien de nouveau à importer.")
		return
	_etat_jaquettes.text = _resume_jaquettes()


func _sur_import_progression(fait: int, total: int) -> void:
	if _etat_jaquettes != null and is_instance_valid(_etat_jaquettes):
		_etat_jaquettes.text = tr("Import des jaquettes : %d sur %d") % [fait, total]


func _sur_import_termine(trouvees: int, total: int) -> void:
	# Pas de reconstruction : le focus de la manette reste où il est.
	_bouton_importer.disabled = Config.dossier_artbox.is_empty()
	_etat_jaquettes.text = _resume_jaquettes() + " " + tr("(%d nouvelles sur %d cherchées)") % [trouvees, total]


# --- Émulateur de chaque console ---

func _emulateurs_consoles() -> void:
	var consoles: Array[String] = Bibliotheque.consoles()
	if consoles.is_empty():
		return
	var bloc: VBoxContainer = _bloc(tr("Émulateur de chaque console"),
		tr("Choisissez l'émulateur utilisé par défaut ; chaque jeu peut encore en changer depuis sa fiche."))
	var e: float = echelle()
	for console: String in consoles:
		var cadre := PanelContainer.new()
		cadre.theme_type_variation = "Encadre"
		bloc.add_child(cadre)
		var contenu := VBoxContainer.new()
		contenu.add_theme_constant_override("separation", roundi(10 * e))
		cadre.add_child(contenu)

		var nom: Label = _texte(Plateformes.nom(console), "Gras")
		nom.add_theme_color_override("font_color", Plateformes.couleur(console).lightened(0.25))
		contenu.add_child(nom)

		var profils: PackedStringArray = Lanceur.profils(console)
		if profils.is_empty():
			contenu.add_child(_texte(tr("Aucun émulateur prévu pour cette console."), "TexteSecondaire"))
			continue
		var actuel: String = Lanceur.profil_par_defaut(console)
		var puces := HFlowContainer.new()
		puces.add_theme_constant_override("h_separation", roundi(10 * e))
		puces.add_theme_constant_override("v_separation", roundi(10 * e))
		contenu.add_child(puces)
		var groupe := ButtonGroup.new()
		for profil: String in profils:
			var b := Button.new()
			b.theme_type_variation = "Puce"
			b.text = Lanceur.nom_profil(console, profil)
			b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			b.toggle_mode = true
			b.button_group = groupe
			b.button_pressed = profil == actuel
			b.focus_mode = Control.FOCUS_ALL
			b.set_meta("cle", "emu_%s_%s" % [console, profil])
			b.pressed.connect(_choisir_emulateur.bind(console, profil))
			Affichage.focus_au_survol(b)
			puces.add_child(b)

		# Où se trouve l'émulateur choisi ; bouton d'abord, pour rester dans l'axe à la manette.
		var ligne := HBoxContainer.new()
		ligne.add_theme_constant_override("separation", roundi(14 * e))
		contenu.add_child(ligne)
		ligne.add_child(bouton(tr("Choisir l'exécutable…"), "exe_" + console, "dossier", _choisir_exe.bind(console, actuel)))
		var exe: String = Lanceur.trouver_executable(console, actuel)
		var etat: Label
		if exe.is_empty():
			etat = _texte(tr("Introuvable : ajoutez son dossier ci-dessus ou choisissez l'exécutable."), "TexteAccent")
		else:
			etat = _texte(exe, "TexteSecondaire")
		etat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		etat.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ligne.add_child(etat)


func _choisir_emulateur(console: String, profil: String) -> void:
	Config.definir_emulateur_console(console, profil)
	_reconstruire("emu_%s_%s" % [console, profil])


func _choisir_exe(console: String, profil: String) -> void:
	var actuel: String = Lanceur.trouver_executable(console, profil)
	var depart: String = actuel.get_base_dir() if not actuel.is_empty() \
		else (Config.dossiers_emulateurs[0] if not Config.dossiers_emulateurs.is_empty() else "")
	var filtres: PackedStringArray = ["*.exe ; " + tr("Programmes")] if Lanceur.systeme() == "windows" else []
	choisir_fichier(tr("Exécutable de %s") % Lanceur.nom_profil(console, profil), depart, filtres, _definir_exe.bind(console, profil))


func _definir_exe(chemin: String, console: String, profil: String) -> void:
	Config.definir_executable(console, profil, chemin)
	_reconstruire("exe_" + console)
	_message.text = tr("Exécutable enregistré pour %s.") % Lanceur.nom_profil(console, profil)


# --- Thème, format, à propos ---

func _section(titre: String, aide: String, options: Array, actuelle: String, appliquer: Callable, prefixe: String) -> void:
	var bloc: VBoxContainer = _bloc(titre, aide)
	var e: float = echelle()
	var puces := HFlowContainer.new()
	puces.add_theme_constant_override("h_separation", roundi(14 * e))
	puces.add_theme_constant_override("v_separation", roundi(14 * e))
	bloc.add_child(puces)

	var groupe := ButtonGroup.new()
	for option: Array in options:
		var valeur: String = option[0]
		var b := Button.new()
		b.theme_type_variation = "Puce"
		b.text = option[1]
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.toggle_mode = true
		b.button_group = groupe
		b.button_pressed = valeur == actuelle
		b.focus_mode = Control.FOCUS_ALL
		b.set_meta("cle", prefixe + valeur)
		b.pressed.connect(appliquer.bind(valeur))
		Affichage.focus_au_survol(b)
		puces.add_child(b)


func _a_propos() -> void:
	var e: float = echelle()
	var encadre := PanelContainer.new()
	encadre.theme_type_variation = "Encadre"
	_colonne.add_child(encadre)

	var bloc := VBoxContainer.new()
	bloc.add_theme_constant_override("separation", roundi(6 * e))
	encadre.add_child(bloc)

	var titre: Label = _texte(tr("À propos"), "SousTitre")
	titre.add_theme_font_size_override("font_size", roundi(26 * e))
	bloc.add_child(titre)

	var version: String = ProjectSettings.get_setting("application/config/version", "")
	for texte: String in [
		tr("AegisFE · Votre Musée du Jeu · version %s") % version,
		tr("Données et médias : ScreenScraper.fr"),
		tr("Polices : Fraunces et Inter (licence SIL Open Font License)"),
	]:
		bloc.add_child(_texte(texte, ""))


func _bloc(titre: String, aide: String) -> VBoxContainer:
	var e: float = echelle()
	var bloc := VBoxContainer.new()
	bloc.add_theme_constant_override("separation", roundi(10 * e))
	_colonne.add_child(bloc)
	var libelle: Label = _texte(titre, "SousTitre")
	libelle.add_theme_font_size_override("font_size", roundi(26 * e))
	bloc.add_child(libelle)
	if not aide.is_empty():
		bloc.add_child(_texte(aide, "TexteSecondaire"))
	return bloc


func _texte(texte: String, variation: String) -> Label:
	var l := Label.new()
	l.text = texte
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not variation.is_empty():
		l.theme_type_variation = variation
	return l
