extends Page
## Paramètres : thème, format d'affichage, à propos.


func titre_page() -> String:
	return tr("Paramètres")


func _ready() -> void:
	var colonne: VBoxContainer = creer_colonne()
	entete(colonne, tr("Paramètres"))

	_section(colonne, tr("Thème"), tr("Couleurs et taille du texte. Le Mode Canapé agrandit tout pour jouer de loin."),
		[["musee", tr("Sombre Musée")], ["oled", tr("OLED Noir Pur")], ["canape", tr("Mode Canapé")]],
		Config.theme_nom, Config.definir_theme, "theme_")

	_section(colonne, tr("Format d'affichage"), tr("Automatique choisit selon l'écran. F11 bascule entre plein écran et fenêtre."),
		[["auto", tr("Automatique")], ["bureau", tr("Bureau / TV")], ["portable", tr("Console portable")], ["tactile", tr("Tactile")]],
		Config.format, Config.definir_format, "format_")

	_a_propos(colonne)


func _section(colonne: VBoxContainer, titre: String, aide: String, options: Array, actuelle: String, appliquer: Callable, prefixe: String) -> void:
	var e: float = echelle()
	var bloc := VBoxContainer.new()
	bloc.add_theme_constant_override("separation", roundi(10 * e))
	colonne.add_child(bloc)

	var libelle := Label.new()
	libelle.theme_type_variation = "SousTitre"
	libelle.text = titre
	libelle.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	libelle.add_theme_font_size_override("font_size", roundi(26 * e))
	bloc.add_child(libelle)

	var explication := Label.new()
	explication.theme_type_variation = "TexteSecondaire"
	explication.text = aide
	explication.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	explication.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bloc.add_child(explication)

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
		b.pressed.connect(func() -> void: appliquer.call(valeur))
		Affichage.focus_au_survol(b)
		puces.add_child(b)


func _a_propos(colonne: VBoxContainer) -> void:
	var e: float = echelle()
	var encadre := PanelContainer.new()
	encadre.theme_type_variation = "Encadre"
	colonne.add_child(encadre)

	var bloc := VBoxContainer.new()
	bloc.add_theme_constant_override("separation", roundi(6 * e))
	encadre.add_child(bloc)

	var titre := Label.new()
	titre.theme_type_variation = "SousTitre"
	titre.text = tr("À propos")
	titre.add_theme_font_size_override("font_size", roundi(26 * e))
	bloc.add_child(titre)

	var version: String = ProjectSettings.get_setting("application/config/version", "")
	var lignes: Array = [
		tr("AegisFE · Votre Musée du Jeu · version %s") % version,
		tr("Données et médias : ScreenScraper.fr"),
		tr("Polices : Fraunces et Inter (licence SIL Open Font License)"),
		tr("Bibliothèque de démonstration : le scan de vos ROMs arrive à l'étape V2."),
	]
	for texte: String in lignes:
		var libelle := Label.new()
		libelle.text = texte
		libelle.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		libelle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bloc.add_child(libelle)
