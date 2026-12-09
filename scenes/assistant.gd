extends Page
## Assistant de premier lancement : dossiers de ROMs, dossier de données, scan.
# Le cadre masque la barre latérale tant que l'assistant est ouvert.

enum Etape { BIENVENUE, ROMS, DONNEES, SCAN }

var _etape: Etape = Etape.BIENVENUE
var _colonne: VBoxContainer
var _message: Label
var _champ_donnees: LineEdit
var _progression: ProgressBar
var _etat: Label
var _suggestions: PackedStringArray = []
var _scan_fini: bool = false


func titre_page() -> String:
	return tr("Premier lancement")


func _ready() -> void:
	_colonne = creer_colonne()
	_suggestions = Bibliotheque.detecter_dossiers_roms()
	# Dossier par défaut : « Emulateurs\Roms » (sur n'importe quel lecteur) est
	# déjà choisi s'il existe ; on peut le retirer ou en ajouter d'autres.
	if Config.dossiers_roms.is_empty():
		for chemin: String in _suggestions:
			if chemin.to_lower().ends_with("emulateurs/roms"):
				Config.ajouter_dossier_roms(chemin)
				break
	Bibliotheque.scan_progression.connect(_sur_progression)
	Bibliotheque.scan_termine.connect(_sur_scan_termine)
	_afficher("")


func gerer_retour() -> bool:
	# B revient à l'étape précédente ; on ne quitte pas l'assistant par là.
	if _etape == Etape.ROMS or _etape == Etape.DONNEES:
		_etape = (_etape - 1) as Etape
		_afficher("")
	return true


func _afficher(cle_focus: String) -> void:
	vider(_colonne)
	match _etape:
		Etape.BIENVENUE:
			_bienvenue()
		Etape.ROMS:
			_roms()
		Etape.DONNEES:
			_donnees()
		Etape.SCAN:
			_scan()
	focaliser.call_deferred(cle_focus)


func _bienvenue() -> void:
	entete(_colonne, tr("Bienvenue dans AegisFE"), tr("Votre collection de jeux, à portée de manette"))
	_paragraphe(tr("AegisFE range vos jeux par console et les lance à la manette, au clavier ou au toucher. Trois étapes pour commencer : vos dossiers de ROMs, le dossier où AegisFE garde ses données, puis la recherche de vos jeux."))
	_paragraphe(tr("Vos ROMs ne sont jamais modifiées : AegisFE se contente de les lire."))
	var suivant: Button = bouton(tr("Commencer"), "suivant", "jouer", _aller.bind(Etape.ROMS))
	suivant.theme_type_variation = "BoutonAccent"
	# Réinstallation ou nouvelle copie : on reprend les données d'avant telles quelles.
	var reprendre: Button = bouton(tr("J'ai déjà un dossier de données AegisFE…"), "reprendre_donnees", "dossier", func() -> void:
		choisir_dossier(tr("Dossier de données AegisFE existant"), "", _reprendre_donnees))
	_ligne([suivant, reprendre])
	_message = _etiquette("")
	_message.theme_type_variation = "TexteAccent"
	_colonne.add_child(_message)


func _roms() -> void:
	entete(_colonne, tr("Vos dossiers de ROMs"), tr("Étape 1 sur 3"))
	_paragraphe(tr("Choisissez le dossier qui contient un sous-dossier par console (snes, megadrive, psx…)."))

	_sous_titre(tr("Dossiers choisis"))
	if Config.dossiers_roms.is_empty():
		_paragraphe(tr("Aucun dossier pour l'instant."), true)
	for i: int in Config.dossiers_roms.size():
		var chemin: String = Config.dossiers_roms[i]
		var info: String = Affichage.nombre(Bibliotheque.compter_consoles(chemin), "%d console reconnue", "%d consoles reconnues")
		_ligne([_etiquette("%s · %s" % [chemin, info]), bouton(tr("Retirer"), "retirer_%d" % i, "fermer", _retirer_roms.bind(chemin))])

	var proposes: Array[Control] = []
	for i: int in _suggestions.size():
		var chemin: String = _suggestions[i]
		if Config.dossiers_roms.has(chemin):
			continue
		var n: int = Bibliotheque.compter_consoles(chemin)
		proposes.append(bouton(tr("Ajouter %s (%s)") % [chemin, Affichage.nombre(n, "%d console", "%d consoles")], "suggestion_%d" % i, "dossier", _ajouter_roms.bind(chemin)))
	if not proposes.is_empty():
		_sous_titre(tr("Trouvés sur cet ordinateur"))
		for b: Control in proposes:
			_ligne([b])

	var parcourir := func() -> void:
		choisir_dossier(tr("Dossier de ROMs"), "", _ajouter_roms)
	_ligne([bouton(tr("Parcourir…"), "parcourir", "dossier", parcourir)])
	_message = _etiquette("")
	_message.theme_type_variation = "TexteAccent"
	_colonne.add_child(_message)

	var suivant: Button = bouton(tr("Suivant"), "suivant", "", _aller.bind(Etape.DONNEES))
	suivant.theme_type_variation = "BoutonAccent"
	suivant.disabled = Config.dossiers_roms.is_empty()
	_ligne([bouton(tr("Retour"), "retour", "retour", _aller.bind(Etape.BIENVENUE)), suivant])


func _donnees() -> void:
	entete(_colonne, tr("Dossier de données"), tr("Étape 2 sur 3"))
	_paragraphe(tr("AegisFE y range sa liste de jeux, les jaquettes et vidéos (plusieurs Go à terme), vos réglages et son journal. Ce dossier ne doit pas être dans un dossier de ROMs."))
	_champ_donnees = LineEdit.new()
	_champ_donnees.text = Config.dossier_donnees if not Config.dossier_donnees.is_empty() else _dossier_propose()
	_champ_donnees.placeholder_text = tr("Chemin complet, par exemple D:/AegisFE")
	_champ_donnees.custom_minimum_size = Vector2(640, 0) * echelle()
	_champ_donnees.set_meta("cle", "champ_donnees")
	if Config.portable:
		_paragraphe(tr("Mode portable : les données vont dans le dossier « data » à côté de l'appli."), true)
		_champ_donnees.text = Config.dossier_donnees
		_champ_donnees.editable = false
	var remplir := func(dossier: String) -> void:
		_champ_donnees.text = Fichiers.normaliser_chemin(dossier)
	var parcourir := func() -> void:
		choisir_dossier(tr("Dossier de données"), "", remplir)
	_ligne([_champ_donnees, bouton(tr("Parcourir…"), "parcourir", "dossier", parcourir)])
	_message = _etiquette("")
	_message.theme_type_variation = "TexteAccent"
	_colonne.add_child(_message)

	var suivant: Button = bouton(tr("Rechercher mes jeux"), "suivant", "rechercher", _valider_donnees)
	suivant.theme_type_variation = "BoutonAccent"
	_ligne([bouton(tr("Retour"), "retour", "retour", _aller.bind(Etape.ROMS)), suivant])


func _scan() -> void:
	entete(_colonne, tr("Recherche de vos jeux"), tr("Étape 3 sur 3"))
	_progression = ProgressBar.new()
	_progression.custom_minimum_size = Vector2(640, 28) * echelle()
	_progression.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_colonne.add_child(_progression)
	_etat = _etiquette(tr("Analyse des dossiers…"))
	_colonne.add_child(_etat)
	if _scan_fini:
		_progression.value = 100
		_etat.text = "%s %s." % [Affichage.nombre(Bibliotheque.nombre_total(), "%d jeu trouvé", "%d jeux trouvés"), Affichage.nombre(Bibliotheque.consoles().size(), "sur %d console", "sur %d consoles")]
		var fin: Button = bouton(tr("Découvrir ma bibliothèque"), "terminer", "jouer", func() -> void: demander("assistant_termine"))
		fin.theme_type_variation = "BoutonAccent"
		_ligne([fin])
	else:
		# Un élément focalisable pendant l'attente : le focus n'est jamais perdu.
		_ligne([bouton(tr("Analyse en cours…"), "attente", "", func() -> void: pass)])


# --- Actions ---

func _aller(etape: Etape) -> void:
	_etape = etape
	# Dossier de données : le chemin proposé suffit le plus souvent ; le focus va
	# sur « Rechercher mes jeux » plutôt que sur le champ (qui ouvrirait le clavier).
	_afficher("suivant" if etape == Etape.DONNEES else "")


func _ajouter_roms(chemin: String) -> void:
	var erreur: String = Config.ajouter_dossier_roms(chemin)
	_afficher("suivant" if erreur.is_empty() else "parcourir")
	if not erreur.is_empty():
		_message.text = erreur


func _retirer_roms(chemin: String) -> void:
	Config.retirer_dossier_roms(chemin)
	_afficher("parcourir")


func _valider_donnees() -> void:
	# Dossier qui contient déjà des données : reprise, jamais écrasement.
	if not Config.portable and Config.est_dossier_aegisfe(_champ_donnees.text):
		_reprendre_donnees(_champ_donnees.text)
		return
	var erreur: String = Config.definir_dossier_donnees(_champ_donnees.text)
	if not erreur.is_empty():
		_message.text = erreur
		return
	Config.enregistrer()
	_etape = Etape.SCAN
	_scan_fini = false
	_afficher("")
	if not Bibliotheque.scanner():
		_message = _etiquette(tr("Le scan n'a pas pu démarrer."))
		_colonne.add_child(_message)


func _sur_progression(fait: int, total: int, console: String) -> void:
	if _etape != Etape.SCAN or _progression == null:
		return
	_progression.value = 100.0 * fait / maxi(total, 1)
	if not console.is_empty():
		_etat.text = tr("Analyse : %s (%d sur %d)") % [Plateformes.nom(console), fait + 1, total]


func _sur_scan_termine(_nb_jeux: int, _nb_consoles: int) -> void:
	if _etape != Etape.SCAN:
		return
	_scan_fini = true
	_afficher("terminer")


# Dossier proposé : « AegisFE » à la racine du lecteur du premier dossier de ROMs.
func _dossier_propose() -> String:
	if not Config.dossiers_roms.is_empty():
		var roms: String = Config.dossiers_roms[0]
		if roms.length() >= 2 and roms[1] == ":":
			return roms.left(2) + "/AegisFE"
	# Android : stockage partagé, visible dans « Mes fichiers » et conservé si
	# l'appli est réinstallée.
	if OS.get_name() == "Android":
		return OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).get_base_dir().path_join("AegisFE")
	return OS.get_environment("HOME").path_join("AegisFE")


# --- Mise en page ---

func _paragraphe(texte: String, secondaire: bool = false) -> void:
	var l: Label = _etiquette(texte)
	if secondaire:
		l.theme_type_variation = "TexteSecondaire"
	_colonne.add_child(l)


func _sous_titre(texte: String) -> void:
	var l: Label = _etiquette(texte)
	l.theme_type_variation = "SousTitre"
	l.add_theme_font_size_override("font_size", roundi(24 * echelle()))
	_colonne.add_child(l)


func _etiquette(texte: String) -> Label:
	var l := Label.new()
	l.text = texte
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(200, 0)
	return l


func _ligne(elements: Array) -> void:
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", roundi(14 * echelle()))
	for e: Control in elements:
		# Les textes prennent la place libre ; les boutons gardent leur taille.
		if e is Label:
			e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ligne.add_child(e)
	_colonne.add_child(ligne)


func _reprendre_donnees(dossier: String) -> void:
	var erreur: String = Config.reprendre_dossier_donnees(dossier)
	if not erreur.is_empty():
		_message.text = erreur
		return
	_message.text = tr("Données retrouvées : AegisFE redémarre pour les charger…")
	# Redémarrage : réglages, profils et bibliothèque relus d'un coup, proprement.
	await get_tree().create_timer(1.2).timeout
	OS.set_restart_on_exit(true)
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
