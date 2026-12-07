extends Page
## Fiche d'un jeu : jaquette, informations, résumé, actions.
# Paramètres : {"id": identifiant du jeu}.

const LARGEUR_JAQUETTE: float = 340.0
const HAUTEUR_JAQUETTE: float = 460.0

var _fiche: Dictionary = {}
var _bouton_jouer: Button
var _bouton_favori: Button
var _message: Label


func titre_page() -> String:
	return _fiche.get("titre", "")


func controle_initial() -> Control:
	if _bouton_jouer != null:
		return _bouton_jouer
	return super()


func _ready() -> void:
	_fiche = Bibliotheque.jeu(parametres.get("id", ""))
	var colonne: VBoxContainer = creer_colonne()
	if _fiche.is_empty():
		entete(colonne, tr("Jeu introuvable"))
		colonne.add_child(_bouton(tr("Retour"), "retour", "retour"))
		return

	var e: float = echelle()
	var console: String = Bibliotheque.console_de(_fiche["id"])

	var corps := HBoxContainer.new()
	corps.add_theme_constant_override("separation", roundi(48 * e))
	colonne.add_child(corps)

	var jaquette: PanelContainer = Affichage.jaquette_repli(_fiche["titre"], console,
		Vector2(LARGEUR_JAQUETTE, HAUTEUR_JAQUETTE) * e, e)
	jaquette.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	corps.add_child(jaquette)

	var infos := VBoxContainer.new()
	infos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	infos.add_theme_constant_override("separation", roundi(14 * e))
	corps.add_child(infos)

	var nom_console := Label.new()
	nom_console.theme_type_variation = "TexteAccent"
	nom_console.text = Plateformes.nom(console)
	nom_console.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	infos.add_child(nom_console)

	var titre := Label.new()
	titre.theme_type_variation = "Titre"
	titre.text = _fiche["titre"]
	titre.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	titre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	infos.add_child(titre)

	var details: PackedStringArray = []
	for morceau: String in [Affichage.annee(_fiche["annee"]), _fiche["studio"], _fiche["genre"], Affichage.joueurs(_fiche["joueurs"])]:
		if not morceau.is_empty() and morceau != "—":
			details.append(morceau)
	var ligne_details := Label.new()
	ligne_details.theme_type_variation = "TexteSecondaire"
	ligne_details.text = " · ".join(details)
	ligne_details.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	infos.add_child(ligne_details)

	infos.add_child(_actions(e))

	_message = Label.new()
	_message.theme_type_variation = "TexteAccent"
	_message.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_message.visible = false
	infos.add_child(_message)

	if not String(_fiche["resume"]).is_empty():
		var resume := Label.new()
		resume.text = _fiche["resume"]
		resume.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		resume.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		resume.custom_minimum_size = Vector2(320, 0) * e
		infos.add_child(resume)

	infos.add_child(_statistiques(e))


func _actions(e: float) -> Control:
	var ligne := HFlowContainer.new()
	ligne.add_theme_constant_override("h_separation", roundi(14 * e))
	ligne.add_theme_constant_override("v_separation", roundi(14 * e))

	_bouton_jouer = _bouton(tr("Jouer"), "jouer", "jouer")
	_bouton_jouer.theme_type_variation = "BoutonAccent"
	ligne.add_child(_bouton_jouer)

	_bouton_favori = _bouton("", "favori", "favoris")
	_actualiser_favori()
	ligne.add_child(_bouton_favori)

	ligne.add_child(_bouton(tr("Retour"), "retour", "retour"))
	return ligne


func _statistiques(e: float) -> Control:
	var grille_stats := GridContainer.new()
	grille_stats.columns = 2
	grille_stats.add_theme_constant_override("h_separation", roundi(24 * e))
	grille_stats.add_theme_constant_override("v_separation", roundi(6 * e))
	var lignes: Array = [
		[tr("Temps de jeu"), Affichage.duree(_fiche["temps_jeu_s"])],
		[tr("Statut"), Affichage.statut(_fiche["statut"])],
		[tr("Dernière session"), Affichage.date(_fiche["derniere_session"])],
		[tr("Fichier"), _fiche["fichier"]],
	]
	for ligne: Array in lignes:
		var cle := Label.new()
		cle.theme_type_variation = "TexteSecondaire"
		cle.text = ligne[0]
		cle.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		grille_stats.add_child(cle)
		var valeur := Label.new()
		valeur.text = ligne[1]
		valeur.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		valeur.add_theme_font_size_override("font_size", roundi(18 * e))
		grille_stats.add_child(valeur)
	return grille_stats


func _bouton(texte: String, action: String, icone: String) -> Button:
	var b := Button.new()
	b.text = texte
	b.icon = load("res://icones/%s.svg" % icone)
	b.focus_mode = Control.FOCUS_ALL
	b.set_meta("cle", action)
	b.pressed.connect(_sur_action.bind(action))
	Affichage.focus_au_survol(b)
	return b


func _sur_action(action: String) -> void:
	match action:
		"jouer":
			# Le lanceur arrive à l'étape V3 : on prévient sans perdre le focus.
			_message.text = tr("Le lancement des jeux arrive à l'étape V3.")
			_message.visible = true
		"favori":
			Bibliotheque.basculer_favori(_fiche["id"])
			_actualiser_favori()
		"retour":
			demander("retour")


func _actualiser_favori() -> void:
	var favori: bool = _fiche["favori"]
	_bouton_favori.text = tr("Retirer des favoris") if favori else tr("Ajouter aux favoris")
	_bouton_favori.icon = load("res://icones/favori_plein.svg" if favori else "res://icones/favoris.svg")
