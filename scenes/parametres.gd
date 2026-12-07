extends Page
## Paramètres : bibliothèque, thème, format d'affichage, à propos.

var _colonne: VBoxContainer
var _etat_scan: Label
var _message: Label


func titre_page() -> String:
	return tr("Paramètres")


func _ready() -> void:
	_colonne = creer_colonne()
	Bibliotheque.scan_progression.connect(_sur_progression)
	Bibliotheque.scan_termine.connect(_sur_scan_termine)
	_construire()


func _construire() -> void:
	vider(_colonne)
	entete(_colonne, tr("Paramètres"))
	_bibliotheque()
	_emulateurs()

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
		tr("Les commandes de lancement sont décrites dans data/emulateurs_%s.json ; {emus} y désigne le dossier ci-dessous.") % Lanceur.systeme())
	var e: float = echelle()
	for d: Array in [
		["emulateurs", tr("Dossier des émulateurs : %s"), Config.dossier_emulateurs],
		["bios", tr("Dossier des BIOS : %s"), Config.dossier_bios],
	]:
		var ligne := HBoxContainer.new()
		ligne.add_theme_constant_override("separation", roundi(14 * e))
		var valeur: String = d[2] if not String(d[2]).is_empty() else tr("non choisi")
		var libelle: Label = _texte(String(d[1]) % valeur, "")
		libelle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# Bouton d'abord : aligné à gauche, il reste dans l'axe des autres boutons pour la manette.
		ligne.add_child(bouton(tr("Choisir…"), "outils_" + d[0], "dossier", _choisir_outils.bind(d[0])))
		ligne.add_child(libelle)
		bloc.add_child(ligne)


func _choisir_outils(type: String) -> void:
	var titre: String = tr("Dossier des émulateurs") if type == "emulateurs" else tr("Dossier des BIOS")
	var depart: String = Config.dossier_emulateurs if type == "emulateurs" else Config.dossier_bios
	choisir_dossier(titre, depart, _definir_outils.bind(type))


func _definir_outils(chemin: String, type: String) -> void:
	var erreur: String = Config.definir_dossier_outils(type, chemin)
	_reconstruire("outils_" + type)
	_message.text = erreur if not erreur.is_empty() else tr("Dossier enregistré.")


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
