extends Page
## Paramètres, en onglets : bibliothèque, médias (jaquettes, vidéos),
## ScreenScraper, émulateurs, apparence (thème, format), à propos.
# Seul l'onglet ouvert est construit : les étiquettes des autres n'existent pas,
# d'où les is_instance_valid() dans les réactions aux signaux.

var _colonne: VBoxContainer
var _etat_scan: Label
var _message: Label
var _etat_jaquettes: Label
var _bouton_importer: Button
var _etat_videos: Label
var _etat_ss: Label
var _champ_ss_identifiant: LineEdit
var _champ_ss_mot_de_passe: LineEdit
var _champ_ra_utilisateur: LineEdit
var _champ_ra_cle: LineEdit
var _message_ra: Label
var _barre_ss: ProgressBar
var _detail_ss: Label
var _erreurs_ss: VBoxContainer
## Récupération ScreenScraper : console visée ("" = toutes) et jeux déjà cherchés refaits ou non.
var _ss_refaire: bool = false


func titre_page() -> String:
	return tr("Paramètres")


func _ready() -> void:
	if parametres.has("onglet"):
		_onglet = String(parametres["onglet"])
	_colonne = creer_colonne()
	Profils.profils_modifies.connect(_sur_profils)
	Profils.profil_change.connect(_sur_profils)
	Bibliotheque.scan_progression.connect(_sur_progression)
	Bibliotheque.scan_termine.connect(_sur_scan_termine)
	Installation.etat_change.connect(_sur_etat_installation)
	Artbox.import_progression.connect(_sur_import_progression)
	Artbox.import_termine.connect(_sur_import_termine)
	Scraper.ss_progression.connect(_sur_ss_progression)
	Scraper.ss_termine.connect(_sur_ss_termine)
	ConversionVideos.conversion_progression.connect(_sur_conversion_progression)
	ConversionVideos.conversion_terminee.connect(_sur_conversion_terminee)
	_construire()


func _construire() -> void:
	vider(_colonne)
	entete(_colonne, tr("Paramètres"))
	_onglets()
	# Messages communs à tous les onglets (dossier ajouté, exécutable enregistré…).
	_message = _texte("", "TexteAccent")
	_colonne.add_child(_message)
	match _onglet:
		"bibliotheque":
			_bibliotheque()
		"profils":
			_profils()
		"medias":
			_jaquettes()
			_videos()
			_import_frontend()
			_entretien_medias()
		"screenscraper":
			_screenscraper()
		"emulateurs":
			_emulateurs_consoles()
		"apparence":
			_section(tr("Thème"), tr("Couleurs et taille du texte. Le Mode Canapé agrandit tout pour jouer de loin."),
				[["musee", tr("Bleu Nuit")], ["oled", tr("OLED Noir Pur")], ["canape", tr("Mode Canapé")]],
				Config.theme_nom, Config.definir_theme, "theme_")
			_section(tr("Format d'affichage"), tr("Automatique choisit selon l'écran. F11 bascule entre plein écran et fenêtre."),
				[["auto", tr("Automatique")], ["bureau", tr("Bureau / TV")], ["portable", tr("Console portable")], ["tactile", tr("Tactile")]],
				Config.format, Config.definir_format, "format_")
			_section(tr("Économiseur d'écran"), tr("Après quelques minutes sans rien toucher, les illustrations de la collection défilent. Une touche le referme."),
				[["0", tr("Jamais")], ["3", tr("3 min")], ["5", tr("5 min")], ["10", tr("10 min")], ["20", tr("20 min")]],
				str(Config.veille_minutes), func(v: String) -> void: Config.definir_veille(v.to_int()), "veille_")
			_section(tr("Aperçu vidéo"), tr("Quand le focus ou la souris reste une seconde sur un jeu, sa vidéo démarre à la place de la jaquette (vidéos récupérées et converties dans Médias). Avec le son, la musique d'ambiance se met en pause."),
				[["son", tr("Avec le son")], ["muet", tr("Sans le son")], ["non", tr("Désactivé")]],
				("non" if not Config.apercu_video else ("son" if Config.son_apercu else "muet")), func(v: String) -> void:
					if v != "non":
						Config.definir_son_apercu(v == "son")
					Config.definir_apercu_video(v != "non"), "apercu_")
			_section(tr("Thèmes de console"), tr("En parcourant une console, le fond prend sa couleur et son image. Vos propres thèmes (couleur, image, musique si vous en ajoutez une) se rangent dans un dossier par console, ou « menu » pour les menus : le fichier LISEZ-MOI explique tout."),
				[["oui", tr("Musique d'ambiance activée")], ["non", tr("Sans musique")]],
				"oui" if Config.musique_ambiance else "non", func(v: String) -> void: Config.definir_musique_ambiance(v == "oui"), "musique_")
			if not Config.dossier_donnees.is_empty() and not Config.mode_demo:
				var ouvrir: Button = bouton(tr("Ouvrir le dossier des thèmes"), "themes_dossier", "dossier", func() -> void:
					OS.shell_open(ProjectSettings.globalize_path(Ambiance.preparer_dossier())))
				_rangee(_colonne.get_child(_colonne.get_child_count() - 1) as VBoxContainer, echelle()).add_child(ouvrir)
			if DemarrageWindows.disponible():
				_section(tr("Démarrage"), tr("AegisFE s'ouvre tout seul, en plein écran, à l'ouverture de votre session Windows : comme une console, il suffit de prendre la manette."),
					[["oui", tr("Lancer avec Windows")], ["non", tr("Seulement à la demande")]],
					"oui" if DemarrageWindows.actif() else "non", func(v: String) -> void:
						if not DemarrageWindows.definir(v == "oui"):
							_message.text = tr("Réglage impossible : voir le journal."), "demarrage_")
			_section(tr("Sons de l'interface"), tr("Un petit son quand on se déplace, valide ou revient en arrière. Pour les remplacer, déposez vos fichiers deplacement, valider, retour et erreur (.ogg ou .wav) dans le dossier « sons » des données."),
				[["oui", tr("Activés")], ["non", tr("Désactivés")]],
				"oui" if Config.sons_interface else "non", func(v: String) -> void: Config.definir_sons_interface(v == "oui"), "sons_")
		_:
			_a_propos()


func _reconstruire(cle_focus: String) -> void:
	_construire()
	focaliser.call_deferred(cle_focus)


# --- Onglets ---
# Une rubrique à la fois : la page reste courte et la manette n'a pas à tout traverser.

## Onglet ouvert, gardé d'une visite à l'autre.
static var _onglet: String = "bibliotheque"


func _onglets() -> void:
	var e: float = echelle()
	var rangee := HFlowContainer.new()
	rangee.add_theme_constant_override("h_separation", roundi(10 * e))
	rangee.add_theme_constant_override("v_separation", roundi(10 * e))
	_colonne.add_child(rangee)
	var groupe := ButtonGroup.new()
	for onglet: Array in [
		["bibliotheque", tr("Bibliothèque")], ["profils", tr("Profils")], ["medias", tr("Médias")], ["screenscraper", tr("ScreenScraper")],
		["emulateurs", tr("Émulateurs")], ["apparence", tr("Apparence")], ["a_propos", tr("À propos")],
	]:
		var b: Button = _puce(onglet[1], "onglet_" + onglet[0], onglet[0] == _onglet, _choisir_onglet.bind(onglet[0]))
		b.button_group = groupe
		rangee.add_child(b)


func _choisir_onglet(onglet: String) -> void:
	if onglet == _onglet:
		return
	_onglet = onglet
	_reconstruire("onglet_" + onglet)


## Puce à bascule (onglet, option, choix) ; « action » est appelée à l'appui.
func _puce(texte: String, cle: String, active: bool, action: Callable) -> Button:
	var b := Button.new()
	b.theme_type_variation = "Puce"
	b.text = texte
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.toggle_mode = true
	b.button_pressed = active
	b.focus_mode = Control.FOCUS_ALL
	b.set_meta("cle", cle)
	b.pressed.connect(action)
	Affichage.focus_au_survol(b)
	return b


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
	_section(tr("Au démarrage"), tr("AegisFE cherche en arrière-plan les jeux ajoutés ou retirés depuis la dernière fois. Vos dossiers ne sont que lus."),
		[["oui", tr("Chercher les nouveaux jeux")], ["non", tr("Ne rien chercher")]],
		"oui" if Config.scan_demarrage else "non", func(v: String) -> void: Config.definir_scan_demarrage(v == "oui"), "scan_demarrage_")
	_collections_intelligentes(e)
	_controle_collection(e)


func _resume_bibliotheque() -> String:
	if Bibliotheque.scan_en_cours():
		return tr("Recherche des jeux en cours…")
	return "%s %s." % [Affichage.nombre(Bibliotheque.nombre_total(), "%d jeu", "%d jeux"), Affichage.nombre(Bibliotheque.consoles().size(), "sur %d console", "sur %d consoles")]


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
	if not console.is_empty() and is_instance_valid(_etat_scan):
		_etat_scan.text = tr("Analyse : %s (%d sur %d)") % [Plateformes.nom(console), fait + 1, total]


func _sur_scan_termine(_nb_jeux: int, _nb_consoles: int) -> void:
	_reconstruire(_cle_focus())


# --- BIOS ---

# --- État des BIOS (onglet Émulateurs) ---
# Empreintes calculées hors du fil principal ; chaque console affiche ensuite
# « reconnu », « présent » ou « manquant » avec ce qu'il faut ajouter.

## Libellé d'état par console, rempli à la fin de la vérification.
var _etats_bios: Dictionary = {}
var _tache_bios: int = -1


func _verifier_bios_en_fond(consoles: Array[String]) -> void:
	var concernees: Array[String] = VerifBios.consoles_concernees(consoles)
	if concernees.is_empty():
		return
	var dossier: String = Config.dossier_bios
	VerifBios.catalogue()
	if _tache_bios >= 0:
		WorkerThreadPool.wait_for_task_completion(_tache_bios)
	_tache_bios = WorkerThreadPool.add_task(func() -> void:
		var etats: Dictionary = {}
		for c: String in concernees:
			etats[c] = VerifBios.verifier(c, dossier)
		_afficher_bios.call_deferred(etats)
	, false, "Vérification des BIOS")


func _afficher_bios(etats: Dictionary) -> void:
	if _tache_bios >= 0:
		WorkerThreadPool.wait_for_task_completion(_tache_bios)
		_tache_bios = -1
	for console: String in etats:
		var libelle: Label = _etats_bios.get(console)
		if libelle == null or not is_instance_valid(libelle):
			continue
		var r: Dictionary = etats[console]
		match String(r["etat"]):
			"reconnu":
				libelle.text = tr("BIOS reconnu : %s") % r["detail"]
				libelle.theme_type_variation = "TexteSecondaire"
			"present":
				libelle.text = tr("BIOS trouvé (%s), empreinte non vérifiée.") % r["detail"]
				libelle.theme_type_variation = "TexteSecondaire"
			_:
				if bool(r["obligatoire"]):
					libelle.text = tr("BIOS manquant : les jeux ne démarreront pas. %s") % r["aide"]
					libelle.theme_type_variation = "TexteAccent"
				else:
					libelle.text = tr("Pas de BIOS (facultatif). %s") % r["aide"]
					libelle.theme_type_variation = "TexteSecondaire"


func _exit_tree() -> void:
	if _tache_bios >= 0:
		WorkerThreadPool.wait_for_task_completion(_tache_bios)
		_tache_bios = -1
	if _tache_controle >= 0:
		WorkerThreadPool.wait_for_task_completion(_tache_controle)
		_tache_controle = -1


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
	var detecte: String = Artbox.detecte()
	if Config.dossier_artbox.is_empty() and not detecte.is_empty():
		actions.add_child(bouton(tr("Utiliser %s") % detecte, "artbox_detecte", "dossier", _definir_artbox.bind(detecte)))
	_bouton_importer = bouton(tr("Importer les jaquettes"), "artbox_importer", "actualiser", _importer_jaquettes)
	_bouton_importer.disabled = Config.dossier_artbox.is_empty() or Artbox.import_en_cours()
	actions.add_child(_bouton_importer)

	_etat_jaquettes = _texte(_resume_jaquettes(), "TexteSecondaire")
	bloc.add_child(_etat_jaquettes)

	# Jaquettes recadrées (portrait au milieu de boîtes carrées…) : elles
	# paraissent rognées à côté des autres ; ScreenScraper a la boîte entière.
	var inhabituelles: Array[String] = Bibliotheque.jaquettes_inhabituelles()
	if not inhabituelles.is_empty():
		var exemples: PackedStringArray = []
		for id: String in inhabituelles.slice(0, 3):
			exemples.append(String(Bibliotheque.jeu(id).get("titre", "")))
		bloc.add_child(_texte(Affichage.nombre(inhabituelles.size(),
			"%d jaquette a une forme inhabituelle pour sa console (" , "%d jaquettes ont une forme inhabituelle pour leur console (") \
			+ ", ".join(exemples) + (", …" if inhabituelles.size() > 3 else "") + ").", "TexteSecondaire"))
		var refaire: Button = bouton(tr("Les reprendre sur ScreenScraper"), "jaquettes_inhabituelles", "actualiser", _refaire_inhabituelles)
		refaire.disabled = not Scraper.ss_pret().is_empty()
		var rangee: HFlowContainer = _rangee(bloc, e)
		rangee.add_child(refaire)


func _refaire_inhabituelles() -> void:
	var erreur: String = Scraper.ss_refaire_jaquettes(Bibliotheque.jaquettes_inhabituelles())
	_message.text = erreur if not erreur.is_empty() else tr("Jaquettes demandées à ScreenScraper : suivez l'avancement dans l'onglet ScreenScraper.")


func _resume_jaquettes() -> String:
	if Artbox.import_en_cours():
		return tr("Import des jaquettes en cours…")
	return tr("%d jeux sur %d ont une jaquette.") % [Bibliotheque.compter_medias("jaquette"), Bibliotheque.nombre_total()]


func _choisir_artbox() -> void:
	var depart: String = Config.dossier_artbox if not Config.dossier_artbox.is_empty() else Artbox.detecte()
	choisir_dossier(tr("Dossier Artbox"), depart, _definir_artbox)


func _definir_artbox(chemin: String) -> void:
	var erreur: String = Config.definir_dossier_artbox(chemin)
	if erreur.is_empty():
		Artbox.importer()
	_reconstruire("artbox_importer")
	if not erreur.is_empty():
		_message.text = erreur


func _importer_jaquettes() -> void:
	if not Artbox.importer():
		_etat_jaquettes.text = _resume_jaquettes() + " " + tr("Rien de nouveau à importer.")
		return
	_etat_jaquettes.text = _resume_jaquettes()


func _sur_import_progression(fait: int, total: int) -> void:
	if _etat_jaquettes != null and is_instance_valid(_etat_jaquettes):
		_etat_jaquettes.text = tr("Import des jaquettes : %d sur %d") % [fait, total]


func _sur_import_termine(trouvees: int, total: int) -> void:
	# Pas de reconstruction : le focus de la manette reste où il est.
	if not is_instance_valid(_bouton_importer) or not is_instance_valid(_etat_jaquettes):
		return
	_bouton_importer.disabled = Config.dossier_artbox.is_empty()
	_etat_jaquettes.text = _resume_jaquettes() + " " + tr("(%d nouvelles sur %d cherchées)") % [trouvees, total]


# --- Émulateur de chaque console ---

func _emulateurs_consoles() -> void:
	var consoles: Array[String] = Bibliotheque.consoles()
	var bloc: VBoxContainer = _bloc(tr("Émulateurs"),
		tr("Pour chaque console, choisissez l'émulateur utilisé par défaut (chaque jeu peut encore en changer depuis sa fiche). AegisFE le retrouve tout seul ; sinon, indiquez son exécutable.") )
	var e: float = echelle()
	var ligne_bios := HBoxContainer.new()
	ligne_bios.add_theme_constant_override("separation", roundi(14 * e))
	var bios: String = Config.dossier_bios if not Config.dossier_bios.is_empty() else tr("non choisi")
	var libelle_bios: Label = _texte(tr("Dossier des BIOS : %s") % bios, "")
	libelle_bios.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ligne_bios.add_child(bouton(tr("Choisir…"), "outils_bios", "dossier", _choisir_bios))
	ligne_bios.add_child(libelle_bios)
	bloc.add_child(ligne_bios)
	# Émulateurs installés n'importe où : un parcours du dossier choisi remplit les chemins manquants.
	if Lanceur.systeme() == "windows" and not Config.mode_demo:
		var detecter: Button = bouton(tr("Rechercher les émulateurs sur un disque…") if not Lanceur.detection_en_cours() else tr("Recherche des émulateurs en cours…"), "detecter_emulateurs", "rechercher", func() -> void:
			choisir_dossier(tr("Disque ou dossier où chercher les émulateurs"), "", func(dossier: String) -> void:
				if Lanceur.detecter_emulateurs(dossier):
					_reconstruire("detecter_emulateurs")))
		detecter.disabled = Lanceur.detection_en_cours()
		_rangee(bloc, e).add_child(detecter)
		if not Lanceur.detection_terminee.is_connected(_sur_detection_emulateurs):
			Lanceur.detection_terminee.connect(_sur_detection_emulateurs)
	_etats_bios.clear()
	_verifier_bios_en_fond(consoles)
	_bloc_manette(e)
	_bloc_copies_sauvegardes(e)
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
		# État du BIOS (rempli dès que la vérification en fond est finie).
		if VerifBios.catalogue().has(console):
			var etat_bios: Label = _texte(tr("BIOS : vérification…"), "TexteSecondaire")
			contenu.add_child(etat_bios)
			_etats_bios[console] = etat_bios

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

		# Android : l'émulateur est une application, il n'y a pas d'exécutable à choisir.
		if Lanceur.par_intent(console, actuel):
			var paquet: String = Lanceur.paquet_installe(console, actuel)
			contenu.add_child(_texte(tr("Application installée : %s") % paquet, "TexteSecondaire") if not paquet.is_empty()
				else _texte(tr("Application non installée sur cet appareil."), "TexteAccent"))
			continue
		# Où se trouve l'émulateur choisi ; bouton d'abord, pour rester dans l'axe à la manette.
		var ligne := HBoxContainer.new()
		ligne.add_theme_constant_override("separation", roundi(14 * e))
		contenu.add_child(ligne)
		ligne.add_child(bouton(tr("Choisir l'exécutable…"), "exe_" + console, "dossier", _choisir_exe.bind(console, actuel)))
		var exe: String = Lanceur.trouver_executable(console, actuel)
		var etat: Label
		# RetroArch : filtre d'écran (shader) pour cette console, d'un appui qui passe au suivant.
		if Lanceur.est_retroarch(String(Lanceur.regle(console, actuel, "exe")) if Lanceur.regle(console, actuel, "exe") != null else ""):
			var filtre: String = String(Config.filtres_ecran.get(console, ""))
			var noms: Dictionary = {"": tr("d'origine"), "crt": tr("téléviseur cathodique"), "lisse": tr("lissé"), "net": tr("pixels nets")}
			ligne.add_child(bouton(tr("Écran : %s") % noms[filtre], "filtre_" + console, "theme", func() -> void:
				var ordre: Array = ["", "crt", "lisse", "net"]
				Config.definir_filtre_ecran(console, ordre[(ordre.find(filtre) + 1) % ordre.size()])
				_reconstruire("filtre_" + console)))
		if exe.is_empty():
			etat = _texte(tr("Introuvable : indiquez son exécutable avec « Choisir l'exécutable… »."), "TexteAccent")
		else:
			etat = _texte(exe, "TexteSecondaire")
		etat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		etat.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ligne.add_child(etat)
		# Émulateur absent : installation guidée (version officielle, portable, sur le disque des émulateurs).
		if exe.is_empty() and not Installation.fiche(actuel).is_empty():
			_bloc_installation(contenu, console, actuel, e)
		# Émulateur installé par AegisFE : vérification des mises à jour, sur demande.
		elif not exe.is_empty() and Installation.peut_mettre_a_jour(console, actuel):
			_bloc_installation(contenu, console, actuel, e, true)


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


# --- Médias : vidéos ---

func _videos() -> void:
	var bloc: VBoxContainer = _bloc(tr("Vidéos"),
		tr("Godot ne lit que le format .ogv : avec ffmpeg, AegisFE convertit chaque vidéo pour la lire dans l'appli. Sans lui, les vidéos s'ouvrent dans le lecteur du système."))
	var e: float = echelle()
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(14 * e))
	var ffmpeg: String = Config.chemin_ffmpeg()
	var libelle: Label = _texte(tr("Programme ffmpeg : %s") % (ffmpeg if not ffmpeg.is_empty() else tr("non trouvé")), "")
	libelle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ligne.add_child(bouton(tr("Choisir…"), "ffmpeg_choisir", "dossier", _choisir_ffmpeg))
	ligne.add_child(libelle)
	bloc.add_child(ligne)

	var a_convertir: int = ConversionVideos.videos_a_convertir()
	var convertir: Button = bouton(tr("Convertir les vidéos (%d)") % a_convertir, "videos_convertir", "actualiser", _convertir_videos)
	convertir.disabled = ffmpeg.is_empty() or a_convertir == 0 or ConversionVideos.conversion_en_cours()
	_rangee(bloc, e).add_child(convertir)
	_etat_videos = _texte(tr("Conversion des vidéos en cours…") if ConversionVideos.conversion_en_cours()
		else tr("%d vidéos à convertir en .ogv.") % a_convertir, "TexteSecondaire")
	bloc.add_child(_etat_videos)


func _choisir_ffmpeg() -> void:
	var filtres: PackedStringArray = ["ffmpeg.exe ; ffmpeg"] if OS.get_name() == "Windows" else []
	choisir_fichier(tr("Programme ffmpeg"), Config.chemin_ffmpeg().get_base_dir(), filtres, func(chemin: String) -> void:
		var erreur: String = Config.definir_ffmpeg(chemin)
		_reconstruire("ffmpeg_choisir")
		_message.text = erreur if not erreur.is_empty() else tr("Programme enregistré."))


func _convertir_videos() -> void:
	var erreur: String = ConversionVideos.convertir_videos()
	_etat_videos.text = erreur if not erreur.is_empty() else tr("Conversion des vidéos en cours…")


func _sur_conversion_progression(fait: int, total: int) -> void:
	if is_instance_valid(_etat_videos):
		_etat_videos.text = tr("Conversion : %d sur %d") % [fait, total]


func _sur_conversion_terminee(converties: int, total: int) -> void:
	_reconstruire(_cle_focus())
	_message.text = tr("%d vidéos converties sur %d.") % [converties, total]


# --- ScreenScraper ---

func _screenscraper() -> void:
	var e: float = echelle()
	# Compte.
	var bloc: VBoxContainer = _bloc(tr("Compte"),
		tr("Titres, résumés en français, jaquettes, captures et vidéos des jeux, récupérés sur ScreenScraper.fr."))
	var secrets_ok: bool = not String(Config.secrets_screenscraper()["devid"]).is_empty()
	bloc.add_child(_texte(tr("Identifiants développeur : trouvés dans secrets.cfg.") if secrets_ok
		else tr("Identifiants développeur manquants : placez secrets.cfg (modèle : secrets.cfg.exemple) à côté de l'appli ou dans le dossier de données."),
		"TexteSecondaire" if secrets_ok else "TexteAccent"))
	var compte: HFlowContainer = _rangee(bloc, e)
	_champ_ss_identifiant = _champ(tr("Identifiant ScreenScraper"), Config.ss_identifiant, "ss_identifiant", false)
	_champ_ss_mot_de_passe = _champ(tr("Mot de passe"), Config.ss_mot_de_passe, "ss_mot_de_passe", true)
	compte.add_child(_champ_ss_identifiant)
	compte.add_child(_champ_ss_mot_de_passe)
	compte.add_child(bouton(tr("Enregistrer le compte"), "ss_enregistrer", "termine", _enregistrer_compte_ss))

	# Que récupérer ?
	bloc = _bloc(tr("Que récupérer ?"),
		tr("Activez ce que ScreenScraper doit fournir. Une jaquette déjà présente (Artbox ou choisie) et une description écrite à la main sont toujours gardées."))
	var infos: HFlowContainer = _rangee(bloc, e)
	var medias: HFlowContainer = _rangee(bloc, e)
	for element: Array in [
		[infos, "titre", tr("Titre")], [infos, "resume", tr("Résumé")], [infos, "infos", tr("Année, studio, genre, joueurs")],
		[medias, "jaquette", tr("Jaquette")], [medias, "capture", tr("Capture d'écran")], [medias, "titre_ecran", tr("Écran titre")], [medias, "logo", tr("Logo")],
		[medias, "fanart", tr("Illustration")], [medias, "manuel", tr("Manuel (PDF)")], [medias, "video", tr("Vidéo (lourde)")],
	]:
		var cle: String = element[1]
		(element[0] as HFlowContainer).add_child(_puce(element[2], "ss_el_" + cle, Config.ss_element(cle), _basculer_element_ss.bind(cle)))

	# Quels jeux ?
	bloc = _bloc(tr("Quels jeux ?"), tr("Toute la collection, ou seulement les consoles cochées (plusieurs possibles). Les jeux déjà cherchés sont passés, sauf si vous demandez de les refaire."))
	var consoles: HFlowContainer = _rangee(bloc, e)
	var choix: Array = [["", tr("Toutes les consoles")]]
	for console: String in Bibliotheque.consoles():
		if Plateformes.obtenir(console).get("id_screenscraper") != null:
			var n: int = Bibliotheque.jeux(console).size()
			choix.append([console, "%s (%d)" % [Plateformes.nom(console), n]])
	for c: Array in choix:
		var active: bool = Config.ss_consoles.is_empty() if c[0].is_empty() else Config.ss_consoles.has(c[0])
		consoles.add_child(_puce(c[1], "ss_console_" + (c[0] if not c[0].is_empty() else "toutes"), active, _choisir_console_ss.bind(c[0])))
	var actions: HFlowContainer = _rangee(bloc, e)
	var lancer: Button = bouton(tr("Lancer la récupération"), "ss_lancer", "actualiser", _lancer_ss)
	lancer.disabled = Scraper.ss_en_cours()
	actions.add_child(lancer)
	actions.add_child(_puce(tr("Refaire les jeux déjà cherchés"), "ss_refaire", _ss_refaire, func() -> void: _ss_refaire = not _ss_refaire))
	# Jeux déjà reconnus : seuls les médias qui leur manquent sont demandés.
	var completer: Button = bouton(tr("Compléter les médias manquants"), "ss_completer", "ajouter", func() -> void:
		var erreur: String = Scraper.ss_completer_medias(Config.ss_consoles)
		if not erreur.is_empty():
			_etat_ss.text = erreur
			return
		_reconstruire("ss_arreter"))
	completer.disabled = Scraper.ss_en_cours()
	actions.add_child(completer)

	_file_ss(e)
	_bilan_ss(e)


# File d'attente : jeu en cours, avancement, quota, pause / reprise, erreurs récentes.
func _file_ss(e: float) -> void:
	var bloc: VBoxContainer = _bloc(tr("File d'attente"),
		tr("La file est enregistrée à chaque jeu : une pause, un arrêt de l'appli ou le quota du jour ne font rien perdre."))
	_etat_ss = _texte(_resume_ss(), "Gras")
	bloc.add_child(_etat_ss)
	_barre_ss = ProgressBar.new()
	_barre_ss.show_percentage = false
	_barre_ss.custom_minimum_size.y = 10 * e
	_barre_ss.visible = Scraper.ss_en_cours() or Scraper.ss_en_pause()
	bloc.add_child(_barre_ss)
	_detail_ss = _texte("", "TexteSecondaire")
	bloc.add_child(_detail_ss)
	_actualiser_file_ss()

	var actions: HFlowContainer = _rangee(bloc, e)
	if Scraper.ss_en_cours():
		actions.add_child(bouton(tr("Passer ce jeu"), "ss_passer", "chevron_droite", _passer_ss))
		actions.add_child(bouton(tr("Pause"), "ss_pause", "recents", _pause_ss))
		actions.add_child(bouton(tr("Arrêter"), "ss_arreter", "fermer", _arreter_ss))
	elif Scraper.ss_en_pause():
		actions.add_child(bouton(tr("Reprendre"), "ss_reprendre", "actualiser", _reprendre_ss))
		actions.add_child(bouton(tr("Vider la file"), "ss_vider", "fermer", _vider_ss))

	_erreurs_ss = VBoxContainer.new()
	_erreurs_ss.add_theme_constant_override("separation", roundi(6 * e))
	bloc.add_child(_erreurs_ss)
	_remplir_erreurs_ss()


func _actualiser_file_ss() -> void:
	if not is_instance_valid(_detail_ss):
		return
	var a: Dictionary = Scraper.ss_avancement()
	var morceaux: PackedStringArray = []
	if Scraper.ss_en_cours() or Scraper.ss_en_pause():
		morceaux.append(tr("%d sur %d traités") % [a["fait"], a["total"]])
		morceaux.append(Affichage.nombre(int(a["reconnus"]), "%d reconnu", "%d reconnus"))
		morceaux.append(tr("%d en attente") % Scraper.ss_restants())
		if Scraper.ss_en_cours() and Scraper.ss_postes() > 1:
			morceaux.append(tr("%d jeux à la fois") % Scraper.ss_postes())
	var q: Dictionary = Scraper.ss_quotas()
	if q.get("max", 0) > 0:
		morceaux.append(tr("Quota du jour : %d / %d") % [q["faites"], q["max"]])
	_detail_ss.text = "  ·  ".join(morceaux)
	_detail_ss.visible = not morceaux.is_empty()
	if is_instance_valid(_barre_ss):
		_barre_ss.max_value = maxi(1, int(a["total"]))
		_barre_ss.value = int(a["fait"])


# Jeux non reconnus ou en erreur pendant cette session : un appui ouvre la fiche
# (Options › Choisir dans une liste… pour corriger).
func _remplir_erreurs_ss() -> void:
	if not is_instance_valid(_erreurs_ss):
		return
	vider(_erreurs_ss)
	var erreurs: Array[Dictionary] = Scraper.ss_erreurs()
	if erreurs.is_empty():
		return
	_erreurs_ss.add_child(_texte(tr("Derniers jeux non reconnus"), "Gras"))
	for i: int in mini(erreurs.size(), 8):
		var err: Dictionary = erreurs[i]
		var b: Button = bouton("%s — %s" % [err["titre"], err["erreur"]], "ss_erreur_%d" % i, "",
			demander.bind("fiche_jeu", {"id": err["id"]}))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_erreurs_ss.add_child(b)


# Bilan par console : de quoi vérifier « 9 jeux sur 10 reconnus, résumés en français ».
func _bilan_ss(e: float) -> void:
	var bloc: VBoxContainer = _bloc(tr("Bilan par console"),
		tr("Reconnus, non trouvés, exclus (depuis la fiche du jeu) et résumés restés en anglais. « Revoir » ouvre la liste des jeux non trouvés pour les choisir à la main."))
	var grille := GridContainer.new()
	grille.columns = 7
	grille.add_theme_constant_override("h_separation", roundi(22 * e))
	grille.add_theme_constant_override("v_separation", roundi(8 * e))
	bloc.add_child(grille)
	for entete_colonne: String in [tr("Console"), tr("Reconnus"), tr("Non trouvés"), tr("À chercher"), tr("Exclus"), tr("Résumé non français"), ""]:
		grille.add_child(_cellule(entete_colonne, "TexteSecondaire"))
	var total: Dictionary = {"total": 0, "reconnus": 0, "introuvables": 0, "a_chercher": 0, "exclus": 0, "sans_resume_fr": 0}
	for console: String in Bibliotheque.consoles():
		if Plateformes.obtenir(console).get("id_screenscraper") == null:
			continue
		var b: Dictionary = Bibliotheque.bilan_screenscraper(console)
		for cle: String in total:
			total[cle] += b[cle]
		_ligne_bilan(grille, Plateformes.nom(console), b, console)
	_ligne_bilan(grille, tr("Toute la collection"), total, "")


func _ligne_bilan(grille: GridContainer, nom: String, b: Dictionary, console: String) -> void:
	var gras: String = "Gras" if console.is_empty() else ""
	grille.add_child(_cellule(nom, gras))
	var taux: int = roundi(100.0 * b["reconnus"] / b["total"]) if b["total"] > 0 else 0
	grille.add_child(_cellule("%d / %d (%d %%)" % [b["reconnus"], b["total"], taux], gras))
	grille.add_child(_cellule(str(b["introuvables"]), "TexteAccent" if b["introuvables"] > 0 else gras))
	grille.add_child(_cellule(str(b["a_chercher"]), gras))
	grille.add_child(_cellule(str(b["exclus"]), gras))
	grille.add_child(_cellule(str(b["sans_resume_fr"]), gras))
	if b["introuvables"] > 0:
		var params: Dictionary = {"collection": "introuvables"}
		if not console.is_empty():
			params["console_ss"] = console
		grille.add_child(bouton(tr("Revoir"), "ss_revoir_" + (console if not console.is_empty() else "tout"), "liste",
			demander.bind("liste_jeux", params)))
	else:
		grille.add_child(Control.new())


func _rangee(parent: Control, e: float) -> HFlowContainer:
	var rangee := HFlowContainer.new()
	rangee.add_theme_constant_override("h_separation", roundi(12 * e))
	rangee.add_theme_constant_override("v_separation", roundi(12 * e))
	parent.add_child(rangee)
	return rangee


func _champ(indication: String, valeur: String, cle: String, secret: bool) -> LineEdit:
	var champ := LineEdit.new()
	champ.text = valeur
	champ.placeholder_text = indication
	champ.tooltip_text = indication
	champ.secret = secret
	champ.custom_minimum_size = Vector2(320, 0) * echelle()
	champ.focus_mode = Control.FOCUS_ALL
	champ.set_meta("cle", cle)
	return champ


func _resume_ss() -> String:
	if Scraper.ss_en_cours():
		var titre: String = Scraper.ss_titre_courant()
		return tr("En cours : %s") % titre if not titre.is_empty() else tr("Recherche sur ScreenScraper en cours…")
	if Scraper.ss_en_pause():
		return Affichage.nombre(Scraper.ss_restants(), "En pause : %d jeu en attente.", "En pause : %d jeux en attente.")
	return tr("Aucune recherche en cours.")


func _enregistrer_compte_ss() -> void:
	Config.definir_compte_screenscraper(_champ_ss_identifiant.text, _champ_ss_mot_de_passe.text)
	_etat_ss.text = tr("Compte enregistré.")


func _basculer_element_ss(cle: String) -> void:
	Config.definir_ss_element(cle, not Config.ss_element(cle))


func _choisir_console_ss(console: String) -> void:
	Config.basculer_ss_console(console)
	# Les puces se redessinent : « Toutes » et les consoles s'excluent.
	_reconstruire("ss_console_" + (console if not console.is_empty() else "toutes"))


func _lancer_ss() -> void:
	# Le compte saisi sans « Enregistrer » est pris en compte quand même.
	if _champ_ss_identifiant.text.strip_edges() != Config.ss_identifiant or _champ_ss_mot_de_passe.text != Config.ss_mot_de_passe:
		Config.definir_compte_screenscraper(_champ_ss_identifiant.text, _champ_ss_mot_de_passe.text)
	var erreur: String = Scraper.ss_lancer_collection(Config.ss_consoles, _ss_refaire)
	if not erreur.is_empty():
		_etat_ss.text = erreur
		return
	_reconstruire("ss_arreter")


func _arreter_ss() -> void:
	Scraper.ss_arreter()


# Le jeu en cours est laissé de côté (sans être marqué) : il sera repris à la
# prochaine série. Utile quand une ROM énorme ou un serveur lent bloque la file.
func _passer_ss() -> void:
	Scraper.ss_passer()


func _pause_ss() -> void:
	Scraper.ss_mettre_en_pause()


func _reprendre_ss() -> void:
	var erreur: String = Scraper.ss_reprendre()
	if not erreur.is_empty():
		_etat_ss.text = erreur
		return
	_reconstruire("ss_pause")


func _vider_ss() -> void:
	Scraper.ss_vider_file()
	_reconstruire("ss_lancer")


func _sur_ss_progression(_fait: int, _total: int, _titre: String) -> void:
	if not is_instance_valid(_etat_ss):
		return
	_etat_ss.text = _resume_ss()
	_actualiser_file_ss()
	# Une nouvelle erreur s'ajoute à la liste, sans voler le focus.
	var focus: Control = get_viewport().gui_get_focus_owner()
	if is_instance_valid(_erreurs_ss) and (focus == null or not _erreurs_ss.is_ancestor_of(focus)):
		var nombre: int = mini(Scraper.ss_erreurs().size(), 8)
		if _erreurs_ss.get_child_count() != (0 if nombre == 0 else nombre + 1):
			_remplir_erreurs_ss()


func _sur_ss_termine(message: String) -> void:
	# Le focus reste où il était, sauf sur les boutons qui disparaissent.
	var cle: String = _cle_focus()
	if cle in ["ss_arreter", "ss_pause"]:
		cle = "ss_reprendre" if Scraper.ss_en_pause() else "ss_lancer"
	_reconstruire(cle)
	if is_instance_valid(_etat_ss) and _onglet == "screenscraper":
		_etat_ss.text = message


## Clé du contrôle qui a le focus, pour le lui rendre après reconstruction.
func _cle_focus() -> String:
	var focus: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	return String(focus.get_meta("cle", "")) if focus != null and is_ancestor_of(focus) else ""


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
		tr("AegisFE · version %s") % version,
		tr("Données et médias : ScreenScraper.fr"),
		tr("Polices : Fraunces et Inter (licence SIL Open Font License)"),
	]:
		bloc.add_child(_texte(texte, ""))

	_rapport_depannage(e)

	# Mises à jour : vérifiées une fois par jour, installées sur un appui.
	var maj: VBoxContainer = _bloc(tr("Mises à jour"),
		tr("AegisFE cherche chaque jour une nouvelle version. Sous Windows, elle s'installe en un appui et l'appli redémarre ; sur Android, la page de téléchargement s'ouvre."))
	var dispo: Dictionary = MiseAJour.disponible()
	var etat: String = MiseAJour.message()
	if not dispo.is_empty():
		etat = tr("Version %s disponible (vous avez la %s).") % [dispo["version"], MiseAJour.version_actuelle()]
	elif etat.is_empty():
		etat = tr("Version installée : %s.") % MiseAJour.version_actuelle()
	maj.add_child(_texte(etat, "TexteAccent" if not dispo.is_empty() else "TexteSecondaire"))
	# Avancement ou erreur de l'installation : avant, il était masqué par « Version disponible ».
	if not dispo.is_empty() and not MiseAJour.message_installation().is_empty():
		maj.add_child(_texte(MiseAJour.message_installation(), "TexteAccent"))
	if not dispo.is_empty() and not String(dispo["notes"]).is_empty():
		maj.add_child(_texte(String(dispo["notes"]), "TexteSecondaire"))
	var actions: HFlowContainer = _rangee(maj, e)
	if not dispo.is_empty():
		var installer: Button = bouton(tr("Installer la version %s") % dispo["version"] if MiseAJour.installable() else tr("Ouvrir la page de la version %s") % dispo["version"],
			"maj_installer", "jouer", MiseAJour.installer)
		installer.theme_type_variation = "BoutonAccent"
		installer.disabled = MiseAJour.en_cours()
		actions.add_child(installer)
	var verifier: Button = bouton(tr("Vérifier maintenant"), "maj_verifier", "actualiser", MiseAJour.verifier)
	verifier.disabled = MiseAJour.en_cours()
	actions.add_child(verifier)
	if not MiseAJour.etat_change.is_connected(_sur_etat_maj):
		MiseAJour.etat_change.connect(_sur_etat_maj)


func _sur_etat_maj() -> void:
	if _onglet == "a_propos":
		_reconstruire(_cle_focus())


# --- Profils ---
# Un profil par personne : nom et avatar (initiale sur une couleur, ou image),
# sans mot de passe. Favoris, temps de jeu, statut et récents sont propres à chacun.

const FILTRES_IMAGE: PackedStringArray = ["*.png, *.jpg, *.jpeg, *.webp ; Images"]

## Profil dont la suppression attend confirmation (second appui).
var _a_supprimer: String = ""
var _message_profils: Label


func _profils() -> void:
	var bloc: VBoxContainer = _bloc(tr("Profils"),
		tr("Un profil par personne, sans mot de passe : favoris, temps de jeu, statut et récents sont propres à chacun. La collection, les médias et les réglages restent communs. Le premier profil garde les sauvegardes existantes ; les autres ont leurs propres cartes mémoire (PCSX2)."))
	var e: float = echelle()
	if not Profils.gere():
		bloc.add_child(_texte(tr("Les réglages de démonstration ne sont pas enregistrés."), "TexteSecondaire"))
	for profil: Dictionary in Profils.profils():
		bloc.add_child(_carte_profil(profil, e))
	var ajouter: Button = bouton(tr("Ajouter un profil"), "profil_ajouter", "ajouter", _ajouter_profil)
	ajouter.disabled = not Profils.gere()
	var actions: HFlowContainer = _rangee(bloc, e)
	actions.add_child(ajouter)
	_message_profils = _texte(tr("Avec plusieurs profils, AegisFE demande « Qui joue ? » au démarrage."), "TexteSecondaire")
	bloc.add_child(_message_profils)

	# Compte RetroAchievements : la progression s'affiche sur la fiche des jeux,
	# pour les profils dont les succès sont activés.
	bloc = _bloc(tr("Compte RetroAchievements"),
		tr("Pour voir vos succès sur la fiche des jeux. Saisissez votre nom d'utilisateur et votre clé d'API web (retroachievements.org, Paramètres du compte, rubrique « Clé d'API web »). Les succès s'affichent pour les profils où ils sont activés."))
	var compte: HFlowContainer = _rangee(bloc, e)
	_champ_ra_utilisateur = _champ(tr("Nom d'utilisateur"), Config.ra_utilisateur, "ra_utilisateur", false)
	_champ_ra_cle = _champ(tr("Clé d'API web"), Config.ra_cle, "ra_cle", true)
	compte.add_child(_champ_ra_utilisateur)
	compte.add_child(_champ_ra_cle)
	compte.add_child(bouton(tr("Enregistrer le compte"), "ra_enregistrer", "termine", func() -> void:
		Config.definir_compte_retroachievements(_champ_ra_utilisateur.text, _champ_ra_cle.text)
		_message_ra.text = tr("Compte enregistré.") if Succes.compte_ok() else tr("Compte effacé : les succès ne s'affichent plus.")))
	_message_ra = _texte(tr("Compte renseigné.") if Succes.compte_ok() else tr("Aucun compte : les succès ne s'affichent pas."), "TexteSecondaire")
	bloc.add_child(_message_ra)

	# Synchronisation PC ↔ Android par un dossier que les deux appareils voient.
	bloc = _bloc(tr("Synchronisation entre appareils"),
		tr("Profils, favoris, statuts et temps de jeu partagés entre le PC et la tablette ou le téléphone. Choisissez sur chaque appareil le même dossier synchronisé (OneDrive, Google Drive, Syncthing…). AegisFE s'y synchronise au démarrage et après chaque partie ; le temps de jeu de chaque appareil n'est compté qu'une fois."))
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(14 * e))
	ligne.add_child(bouton(tr("Choisir…"), "synchro_dossier", "dossier", func() -> void:
		choisir_dossier(tr("Dossier partagé"), Config.dossier_synchro, func(chemin: String) -> void:
			Config.definir_dossier_synchro(chemin)
			_reconstruire("synchro_maintenant"))))
	var dossier: String = Config.dossier_synchro if not Config.dossier_synchro.is_empty() else tr("non choisi")
	var libelle: Label = _texte(tr("Dossier partagé : %s") % dossier, "")
	libelle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ligne.add_child(libelle)
	bloc.add_child(ligne)
	var maintenant: Button = bouton(tr("Synchroniser maintenant"), "synchro_maintenant", "actualiser", func() -> void:
		var resultat: String = Synchro.synchroniser()
		_reconstruire("synchro_maintenant")
		_message.text = resultat)
	maintenant.disabled = Config.dossier_synchro.is_empty()
	var rangee: HFlowContainer = _rangee(bloc, e)
	rangee.add_child(maintenant)
	var derniere: String = Synchro.derniere()
	if not derniere.is_empty():
		bloc.add_child(_texte(tr("Dernière synchronisation : %s") % Affichage.date(derniere), "TexteSecondaire"))


func _carte_profil(profil: Dictionary, e: float) -> PanelContainer:
	var id: String = profil["id"]
	var actif: bool = id == Profils.id_actif()
	var cadre := PanelContainer.new()
	cadre.theme_type_variation = "Encadre"
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(22 * e))
	cadre.add_child(ligne)
	var avatar: Avatar = Avatar.creer(profil, 88 * e)
	avatar.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	ligne.add_child(avatar)

	var reglages := VBoxContainer.new()
	reglages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reglages.add_theme_constant_override("separation", roundi(12 * e))
	ligne.add_child(reglages)

	var tete: HFlowContainer = _rangee(reglages, e)
	var nom: LineEdit = _champ(tr("Nom du profil"), String(profil["nom"]), "profil_nom_" + id, false)
	nom.max_length = Profils.NOM_MAX
	nom.editable = Profils.gere()
	# Enregistré à la validation ou en quittant le champ (manette : flèche bas).
	nom.text_submitted.connect(func(texte: String) -> void: Profils.renommer(id, texte))
	nom.focus_exited.connect(func() -> void:
		if is_instance_valid(nom):
			Profils.renommer(id, nom.text)
	)
	tete.add_child(nom)
	if actif:
		var etiquette: Label = _texte(tr("Profil actif"), "TexteAccent")
		etiquette.autowrap_mode = TextServer.AUTOWRAP_OFF
		etiquette.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tete.add_child(etiquette)

	var couleurs: HFlowContainer = _rangee(reglages, e)
	for hex: String in Profils.COULEURS:
		couleurs.add_child(_pastille_profil(id, hex, hex == String(profil.get("couleur", "")), e))

	# Succès : le compte RetroAchievements enregistré dans l'émulateur n'est
	# utilisé que pour les profils qui y ont droit.
	var succes: HFlowContainer = _rangee(reglages, e)
	var a_succes: bool = Profils.succes(id)
	var bascule: Button = _puce(tr("Succès RetroAchievements : oui") if a_succes else tr("Succès RetroAchievements : non"),
		"profil_succes_" + id, a_succes, func() -> void: Profils.definir_succes(id, not a_succes))
	bascule.disabled = not Profils.gere()
	bascule.tooltip_text = tr("Avec « non », les succès sont coupés le temps des parties de ce profil, pour ne pas compter sur le compte de l'émulateur.")
	succes.add_child(bascule)

	var actions: HFlowContainer = _rangee(reglages, e)
	var image: Button = bouton(tr("Choisir une image…"), "profil_image_" + id, "dossier", _choisir_avatar.bind(id))
	image.disabled = not Profils.gere()
	actions.add_child(image)
	if profil.has("image"):
		actions.add_child(bouton(tr("Retirer l'image"), "profil_retirer_image_" + id, "", Profils.retirer_image.bind(id)))
	if not actif:
		actions.add_child(bouton(tr("Utiliser ce profil"), "profil_utiliser_" + id, "jouer", Profils.choisir.bind(id)))
	if Profils.nombre() > 1:
		var texte: String = tr("Confirmer la suppression") if _a_supprimer == id else tr("Supprimer")
		var supprimer: Button = bouton(texte, "profil_supprimer_" + id, "fermer", _supprimer_profil.bind(id))
		actions.add_child(supprimer)
	return cadre


# Pastille ronde de couleur ; l'anneau de focus du thème reste visible autour.
func _pastille_profil(id: String, hex: String, choisie: bool, e: float) -> Button:
	var b: Button = bouton("", "profil_couleur_%s_%s" % [id, hex.trim_prefix("#")], "", Profils.definir_couleur.bind(id, hex))
	b.tooltip_text = tr("Couleur de l'avatar")
	b.custom_minimum_size = Vector2(44, 44) * e
	b.disabled = not Profils.gere()
	for etat: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(hex).lightened(0.12) if etat.begins_with("hover") else Color(hex)
		style.set_corner_radius_all(roundi(22 * e))
		if choisie:
			style.set_border_width_all(roundi(4 * e))
			style.border_color = Config.palette().texte
		b.add_theme_stylebox_override(etat, style)
	return b


func _ajouter_profil() -> void:
	var id: String = Profils.creer()
	if not id.is_empty():
		_reconstruire("profil_nom_" + id)


func _supprimer_profil(id: String) -> void:
	# Premier appui : le bouton demande confirmation ; second appui : suppression.
	if _a_supprimer != id:
		_a_supprimer = id
		_reconstruire("profil_supprimer_" + id)
		return
	_a_supprimer = ""
	Profils.supprimer(id)
	_reconstruire.call_deferred("profil_ajouter")


func _choisir_avatar(id: String) -> void:
	choisir_fichier(tr("Image pour %s") % String(Profils.obtenir(id).get("nom", "")), "", FILTRES_IMAGE, _avatar_choisi.bind(id))


func _avatar_choisi(chemin: String, id: String) -> void:
	var erreur: String = Profils.definir_image(id, chemin)
	if not erreur.is_empty() and is_instance_valid(_message_profils):
		_message_profils.text = erreur


# Profil modifié ou changé : l'onglet se redessine, différé pour garder le focus
# là où il vient d'aller (sortie du champ de nom à la manette).
func _sur_profils() -> void:
	if _onglet == "profils":
		_reconstruire_garder_focus.call_deferred()


func _reconstruire_garder_focus() -> void:
	if not is_inside_tree():
		return
	var focus: Control = get_viewport().gui_get_focus_owner()
	var cle: String = ""
	var noeud: Node = focus
	while noeud != null and noeud != self:
		if noeud.has_meta("cle"):
			cle = String(noeud.get_meta("cle"))
			break
		noeud = noeud.get_parent()
	_reconstruire(cle)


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


# Cellule de tableau : sur une ligne, centrée verticalement (pas de retour à la
# ligne, qui casserait chaque mot dans une colonne étroite).
func _cellule(texte: String, variation: String) -> Label:
	var l: Label = _texte(texte, variation)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


# --- Manette commune ---
# Manette du joueur 1 et style des boutons : un seul réglage, appliqué à AegisFE
# et aux émulateurs qui le permettent (règle « manette » du JSON).

func _bloc_manette(e: float) -> void:
	var bloc: VBoxContainer = _bloc(tr("Manette"),
		tr("Choisissez la manette du joueur 1 et la façon de nommer les boutons. « Appliquer aux émulateurs » règle PCSX2 et DuckStation sur cette manette : plus besoin de la configurer dans chacun."))
	var branchees: Array[Dictionary] = Manette.branchees()
	if branchees.is_empty():
		bloc.add_child(_texte(tr("Aucune manette branchée."), "TexteSecondaire"))
	else:
		var choix: Array = []
		for m: Dictionary in branchees:
			choix.append([str(m["index"]), "%d · %s" % [int(m["index"]) + 1, m["nom"]]])
		_section_dans(bloc, choix, str(Manette.joueur1()), func(v: String) -> void: Config.definir_manette(v.to_int()), "manette_")
	bloc.add_child(_texte(tr("Noms des boutons"), ""))
	_section_dans(bloc, [["auto", tr("Selon la manette")], ["xbox", "Xbox (A B Y)"], ["playstation", "PlayStation (✕ ○ △)"], ["nintendo", "Nintendo (B A X)"]],
		Config.style_boutons, func(v: String) -> void: Config.definir_style_boutons(v), "boutons_")
	var actions: HFlowContainer = _rangee(bloc, e)
	var appliquer: Button = bouton(tr("Appliquer aux émulateurs"), "manette_appliquer", "termine", func() -> void:
		_message.text = Manette.appliquer_aux_emulateurs())
	appliquer.disabled = branchees.is_empty()
	actions.add_child(appliquer)


# Puces à choix unique ajoutées dans un bloc existant.
func _section_dans(bloc: VBoxContainer, options: Array, actuelle: String, appliquer: Callable, prefixe: String) -> void:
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


# --- Mes collections ---
# Simple : un nom, et on y range ses jeux depuis leur fiche (« Ajouter à une
# collection »). Elles s'affichent dans la barre latérale.

var _champ_collection: LineEdit


func _collections_intelligentes(e: float) -> void:
	var bloc: VBoxContainer = _bloc(tr("Mes collections"),
		tr("Créez vos propres catégories, puis rangez-y vos jeux depuis leur fiche (« Ajouter à une collection »)."))
	for c: Dictionary in Bibliotheque.collections():
		var ligne := HBoxContainer.new()
		ligne.add_theme_constant_override("separation", roundi(14 * e))
		var id_c: String = c["id"]
		var cle_sup: String = "ci_supprimer_" + id_c
		var sup: Button = bouton(tr("Confirmer la suppression") if _a_supprimer == cle_sup else tr("Supprimer"), cle_sup, "fermer", func() -> void:
			if _a_supprimer == cle_sup:
				_a_supprimer = ""
				Bibliotheque.supprimer_collection(id_c)
				_reconstruire("ci_creer")
			else:
				_a_supprimer = cle_sup
				_reconstruire(cle_sup))
		sup.theme_type_variation = "BoutonDoux"
		ligne.add_child(sup)
		var texte: Label = _texte("%s (%d)" % [c["nom"], Bibliotheque.compter_collection(id_c)], "")
		texte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ligne.add_child(texte)
		bloc.add_child(ligne)
	var saisie: HFlowContainer = _rangee(bloc, e)
	_champ_collection = _champ(tr("Nom de la collection"), "", "ci_nom", false)
	_champ_collection.text_submitted.connect(func(_t: String) -> void: _creer_collection())
	saisie.add_child(_champ_collection)
	saisie.add_child(bouton(tr("Créer la collection"), "ci_creer", "ajouter", _creer_collection))


func _creer_collection() -> void:
	var nom: String = _champ_collection.text.strip_edges()
	if nom.is_empty():
		_message.text = tr("Donnez un nom à la collection.")
		return
	if Bibliotheque.creer_collection(nom).is_empty():
		return
	_message.text = tr("Collection « %s » créée : elle est dans la barre latérale.") % nom
	_reconstruire("ci_creer")


# --- Contrôle de la collection ---
# Doublons (même jeu en plusieurs régions) et fichiers abîmés, cherchés hors du
# fil principal. Les doublons peuvent être masqués : les fichiers restent intacts.

var _controle: Dictionary = {}
var _tache_controle: int = -1


func _controle_collection(e: float) -> void:
	var bloc: VBoxContainer = _bloc(tr("Contrôle de la collection"),
		tr("Repère les jeux en double (plusieurs régions ou versions) et les fichiers abîmés. AegisFE ne touche jamais à vos ROMs : les doublons sont seulement masqués, et réaffichables à tout moment."))
	var actions: HFlowContainer = _rangee(bloc, e)
	var verifier: Button = bouton(tr("Vérification en cours…") if _tache_controle >= 0 else tr("Vérifier la collection"), "controle_lancer", "actualiser", _lancer_controle)
	verifier.disabled = _tache_controle >= 0
	actions.add_child(verifier)
	if Bibliotheque.nombre_masques() > 0:
		actions.add_child(bouton(Affichage.nombre(Bibliotheque.nombre_masques(), "Réafficher %d jeu masqué", "Réafficher les %d jeux masqués"),
			"controle_reafficher", "actualiser", func() -> void:
				Bibliotheque.tout_reafficher()
				_message.text = tr("Tous les jeux sont réaffichés.")
				_reconstruire("controle_lancer")))
	if _controle.is_empty():
		return
	var groupes: Array = _controle["doublons"]
	var abimes: Array = _controle["abimes"]
	if groupes.is_empty() and abimes.is_empty():
		bloc.add_child(_texte(tr("Aucun doublon ni fichier abîmé : la collection est en ordre."), "TexteSecondaire"))
		return
	if not groupes.is_empty():
		var en_trop: int = 0
		for g: Dictionary in groupes:
			en_trop += (g["autres"] as Array).size()
		bloc.add_child(_texte(tr("%d jeux en plusieurs exemplaires (%d fichiers en trop).") % [groupes.size(), en_trop], ""))
		for g: Dictionary in groupes.slice(0, 8):
			var garde: String = String(g["garder"]).get_slice("/", 1)
			bloc.add_child(_texte("· %s (%s) — %s" % [g["titre"], Plateformes.nom(g["console"]), tr("gardé : %s") % garde], "TexteSecondaire"))
		if groupes.size() > 8:
			bloc.add_child(_texte(tr("… et %d autres.") % (groupes.size() - 8), "TexteSecondaire"))
		var masquer: Button = bouton(tr("Masquer les doublons (garder la meilleure version)"), "controle_masquer", "fermer", func() -> void:
			var ids: Array = []
			for g: Dictionary in groupes:
				ids.append_array(g["autres"])
			Bibliotheque.masquer(ids)
			_controle.clear()
			_message.text = Affichage.nombre(ids.size(), "%d jeu masqué.", "%d jeux masqués.")
			_reconstruire("controle_lancer"))
		_rangee(bloc, e).add_child(masquer)
	if not abimes.is_empty():
		bloc.add_child(_texte(Affichage.nombre(abimes.size(), "%d fichier semble abîmé :", "%d fichiers semblent abîmés :"), "TexteAccent"))
		for a: Dictionary in abimes.slice(0, 15):
			bloc.add_child(_texte("· %s (%s) — %s" % [a["titre"], Plateformes.nom(String(a["id"]).get_slice("/", 0)), a["probleme"]], "TexteSecondaire"))
		if abimes.size() > 15:
			bloc.add_child(_texte(tr("… et %d autres (liste complète dans le journal).") % (abimes.size() - 15), "TexteSecondaire"))


func _lancer_controle() -> void:
	if _tache_controle >= 0:
		return
	var copie: Dictionary = Bibliotheque.copie_par_console()
	_tache_controle = WorkerThreadPool.add_task(func() -> void:
		var resultat: Dictionary = {"doublons": ControleCollection.doublons(copie), "abimes": ControleCollection.fichiers_abimes(copie)}
		_fin_controle.call_deferred(resultat), false, "Contrôle de la collection")
	_reconstruire("controle_lancer")


func _fin_controle(resultat: Dictionary) -> void:
	WorkerThreadPool.wait_for_task_completion(_tache_controle)
	_tache_controle = -1
	_controle = resultat
	for a: Dictionary in resultat["abimes"]:
		Journal.info("Fichier abîmé : %s (%s)" % [a["id"], a["probleme"]])
	if is_inside_tree() and _onglet == "bibliotheque":
		_reconstruire("controle_lancer")


# --- Installation guidée des émulateurs ---
# Recherche de la dernière version officielle, puis confirmation (fichier,
# taille, source, dossier) avant tout téléchargement.

func _bloc_installation(contenu: VBoxContainer, console: String, profil: String, e: float, mise_a_jour: bool = false) -> void:
	var f: Dictionary = Installation.fiche(profil)
	var etat: Dictionary = Installation.etat()
	var concerne: bool = etat.get("profil") == profil and etat.get("console") == console
	var rangee: HFlowContainer = _rangee(contenu, e)
	if not concerne or etat.get("etape") in ["erreur", "page", "a_jour"]:
		var libelle: String = tr("Installer %s…") % f["nom"] if f.has("depot") else tr("Télécharger %s (site officiel)") % f["nom"]
		if mise_a_jour:
			libelle = tr("Rechercher une mise à jour de %s") % f["nom"]
		var b: Button = bouton(libelle, "installer_" + console, "actualiser" if mise_a_jour else "ajouter", func() -> void: Installation.preparer(console, profil, mise_a_jour))
		b.disabled = Installation.occupe()
		rangee.add_child(b)
	if not concerne:
		return
	match String(etat["etape"]):
		"confirmation":
			var oui: Button = bouton(tr("Télécharger et mettre à jour") if etat.get("mise_a_jour", false) else tr("Télécharger et installer"), "installer_oui_" + console, "termine", Installation.installer)
			oui.theme_type_variation = "BoutonAccent"
			rangee.add_child(oui)
			rangee.add_child(bouton(tr("Annuler"), "installer_non_" + console, "fermer", Installation.annuler))
		"telechargement":
			rangee.add_child(bouton(tr("Annuler"), "installer_non_" + console, "fermer", Installation.annuler))
	var message: Label = _texte(String(etat.get("message", "")), "TexteAccent" if etat["etape"] == "erreur" else "TexteSecondaire")
	contenu.add_child(message)
	if etat["etape"] == "telechargement":
		_libelle_installation = message
		_suivre_installation()


var _libelle_installation: Label


# Pourcentage du téléchargement, mis à jour chaque demi-seconde.
func _suivre_installation() -> void:
	while is_instance_valid(_libelle_installation) and Installation.etat().get("etape") == "telechargement":
		var p: float = Installation.progression()
		if p >= 0.0:
			_libelle_installation.text = tr("Téléchargement de %s… %d %%") % [Installation.etat()["fichier"], roundi(p * 100.0)]
		await get_tree().create_timer(0.5).timeout


func _sur_etat_installation(profil: String) -> void:
	if not is_inside_tree() or _onglet != "emulateurs":
		return
	var etat: Dictionary = Installation.etat()
	var console: String = String(etat.get("console", ""))
	var cle: String = "installer_oui_" + console if etat.get("etape") == "confirmation" else ("exe_" + console if etat.get("etape") == "fini" else "installer_" + console)
	_reconstruire(cle)
	if etat.get("etape") == "fini":
		_message.text = String(etat["message"])


# --- Copies des sauvegardes ---

func _bloc_copies_sauvegardes(e: float) -> void:
	if Config.dossier_donnees.is_empty() or Config.mode_demo:
		return
	_section(tr("Copies des sauvegardes"),
		tr("Après chaque partie, les cartes mémoire et sauvegardes de l'émulateur sont copiées (archive ZIP) dans le dossier de données. Les 10 dernières copies sont gardées ; les originaux ne sont jamais touchés."),
		[["oui", tr("Copier après chaque partie")], ["non", tr("Ne pas copier")]],
		"oui" if Config.copie_sauvegardes else "non", func(v: String) -> void: Config.definir_copie_sauvegardes(v == "oui"), "copies_")
	var bloc: VBoxContainer = _colonne.get_child(_colonne.get_child_count() - 1) as VBoxContainer
	_rangee(bloc, e).add_child(bouton(tr("Ouvrir le dossier des copies"), "copies_dossier", "dossier", func() -> void:
		var d: String = CopiesSauvegardes.dossier_copies()
		DirAccess.make_dir_recursive_absolute(d)
		OS.shell_open(ProjectSettings.globalize_path(d))))


# --- Entretien des médias ---
# Analyse d'abord (fil secondaire), suppression ensuite sur un second appui :
# rien ne disparaît sans que l'utilisateur ait vu combien et quoi.

var _analyse_medias: Dictionary = {}
var _analyse_en_cours: bool = false
var _orphelins_a_confirmer: bool = false


func _entretien_medias() -> void:
	if Config.dossier_donnees.is_empty() or Config.mode_demo:
		return
	var bloc: VBoxContainer = _bloc(tr("Espace utilisé"),
		tr("Médias orphelins : images et vidéos de jeux qui ne sont plus dans la bibliothèque, ou remplacées. Les vignettes sont des copies réduites des jaquettes, recréées à l'affichage."))
	var e: float = echelle()
	var rangee: HFlowContainer = _rangee(bloc, e)
	var analyser: Button = bouton(tr("Analyser l'espace utilisé"), "entretien_analyser", "statistiques", _lancer_analyse_medias)
	analyser.disabled = _analyse_en_cours
	rangee.add_child(analyser)
	if _analyse_en_cours:
		bloc.add_child(_texte(tr("Analyse en cours…"), "TexteSecondaire"))
		return
	if _analyse_medias.is_empty():
		return
	var a: Dictionary = _analyse_medias
	bloc.add_child(_texte(tr("Médias : %s, dont %s orphelins (%d fichiers). Vignettes et aperçus : %s.") % [
		Affichage.taille(int(a["taille_medias"])), Affichage.taille(int(a["taille_orphelins"])),
		(a["orphelins"] as Array).size(), Affichage.taille(int(a["taille_caches"]))], ""))
	if not (a["orphelins"] as Array).is_empty():
		var libelle: String = tr("Confirmer : supprimer %d fichiers") % (a["orphelins"] as Array).size() if _orphelins_a_confirmer \
			else tr("Supprimer les médias orphelins")
		var b: Button = bouton(libelle, "entretien_orphelins", "fermer", func() -> void:
			if not _orphelins_a_confirmer:
				_orphelins_a_confirmer = true
				_reconstruire("entretien_orphelins")
				return
			var n: int = Entretien.supprimer(_analyse_medias["orphelins"], Config.dossier_donnees)
			Journal.info("Entretien : %d médias orphelins supprimés" % n)
			_orphelins_a_confirmer = false
			_analyse_medias = {}
			_message.text = tr("%d médias orphelins supprimés.") % n
			_reconstruire("entretien_analyser"))
		if _orphelins_a_confirmer:
			b.theme_type_variation = "BoutonAccent"
		rangee.add_child(b)
	if int(a["taille_caches"]) > 0:
		rangee.add_child(bouton(tr("Vider les vignettes"), "entretien_caches", "actualiser", func() -> void:
			Entretien.vider_caches(Config.dossier_donnees)
			_analyse_medias["taille_caches"] = 0
			_message.text = tr("Vignettes vidées : elles se recréeront à l'affichage.")
			_reconstruire("entretien_analyser")))


func _lancer_analyse_medias() -> void:
	if _analyse_en_cours:
		return
	_analyse_en_cours = true
	_orphelins_a_confirmer = false
	_reconstruire("entretien_analyser")
	var donnees: String = Config.dossier_donnees
	var refs: Dictionary = Bibliotheque.medias_references()
	var consoles: PackedStringArray = []
	for p: Dictionary in Plateformes.toutes():
		consoles.append(String(p["id"]))
	WorkerThreadPool.add_task(func() -> void:
		var r: Dictionary = Entretien.analyser(donnees, refs, consoles)
		_fin_analyse_medias.call_deferred(r), false, "Analyse des médias")


func _fin_analyse_medias(resultat: Dictionary) -> void:
	_analyse_en_cours = false
	_analyse_medias = resultat
	if is_inside_tree() and _onglet == "medias":
		_reconstruire("entretien_analyser")


# --- Rapport de dépannage ---

func _rapport_depannage(e: float) -> void:
	if Config.dossier_donnees.is_empty() or Config.mode_demo:
		return
	var bloc: VBoxContainer = _bloc(tr("Dépannage"),
		tr("Rassemble le journal, les réglages et la description de l'appareil dans une archive à joindre à un message. Mots de passe, clés et identifiants sont retirés."))
	_rangee(bloc, e).add_child(bouton(tr("Créer un rapport de dépannage"), "rapport", "dossier", func() -> void:
		var chemin: String = Entretien.rapport(Config.dossier_donnees)
		if chemin.is_empty():
			_message.text = tr("Impossible de créer le rapport.")
			return
		_message.text = tr("Rapport créé : %s") % chemin
		OS.shell_open(ProjectSettings.globalize_path(chemin.get_base_dir()))))


# --- Import depuis un autre frontend ---

func _import_frontend() -> void:
	if Config.dossier_donnees.is_empty() or Config.mode_demo:
		return
	var bloc: VBoxContainer = _bloc(tr("Reprendre un autre frontend"),
		tr("Vous utilisiez ES-DE, Batocera, RetroPie ou LaunchBox ? Choisissez son dossier : résumés, années, genres et médias déjà téléchargés sont repris pour les jeux qui portent le même nom de fichier. Rien n'est modifié chez lui ; seuls les champs vides sont remplis ici."))
	var b: Button = bouton(tr("Importer depuis un dossier…"), "importer_frontend", "dossier", func() -> void:
		choisir_dossier(tr("Dossier d'ES-DE, de LaunchBox ou de ROMs avec gamelist.xml"), "", func(dossier: String) -> void:
			var erreur: String = Bibliotheque.importer(dossier)
			_message.text = erreur if not erreur.is_empty() else tr("Import en cours…")
			_reconstruire("importer_frontend")))
	b.disabled = Bibliotheque.import_en_cours()
	_rangee(bloc, echelle()).add_child(b)
	if not Bibliotheque.import_frontend_termine.is_connected(_sur_import_frontend):
		Bibliotheque.import_frontend_termine.connect(_sur_import_frontend)


func _sur_import_frontend(message_import: String) -> void:
	if not is_inside_tree():
		return
	_message.text = message_import
	if _onglet == "medias":
		_reconstruire(_cle_focus())


func _sur_detection_emulateurs(trouves: int, cherches: int) -> void:
	if not is_inside_tree():
		return
	if cherches == 0:
		_message.text = tr("Tous les émulateurs prévus sont déjà trouvés.")
	else:
		_message.text = tr("Recherche terminée : %d émulateurs trouvés sur %d manquants.") % [trouves, cherches]
	if _onglet == "emulateurs":
		_reconstruire("detecter_emulateurs")
