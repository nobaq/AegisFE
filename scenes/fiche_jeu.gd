extends Page
## Fiche d'un jeu : jaquette, informations, actions (jouer, favori, émulateur,
## statut), résumé et statistiques.
# Paramètres : {"id": identifiant du jeu}.

const LARGEUR_JAQUETTE: float = 320.0
const HAUTEUR_JAQUETTE: float = 430.0
const STATUTS: Array[String] = ["jamais", "en-cours", "termine"]

var _fiche: Dictionary = {}
var _console: String = ""
var _bouton_jouer: Button
var _bouton_favori: Button
var _bouton_coeur: Button
var _bouton_statut: Button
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
		colonne.add_child(bouton(tr("Retour"), "retour", "retour", demander.bind("retour", {})))
		return

	var e: float = echelle()
	_console = Bibliotheque.console_de(_fiche["id"])

	var corps := HBoxContainer.new()
	corps.add_theme_constant_override("separation", roundi(44 * e))
	colonne.add_child(corps)

	var jaquette: PanelContainer = Affichage.jaquette_repli(_fiche["titre"], _console,
		Vector2(LARGEUR_JAQUETTE, HAUTEUR_JAQUETTE) * e, e)
	jaquette.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	corps.add_child(jaquette)

	var infos := VBoxContainer.new()
	infos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	infos.add_theme_constant_override("separation", roundi(14 * e))
	corps.add_child(infos)

	var nom_console := Label.new()
	nom_console.theme_type_variation = "Surtitre"
	nom_console.text = Plateformes.nom(_console).to_upper()
	nom_console.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	nom_console.add_theme_color_override("font_color", Plateformes.couleur(_console).lightened(0.2))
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
	if not details.is_empty():
		var ligne_details := Label.new()
		ligne_details.theme_type_variation = "TexteSecondaire"
		ligne_details.text = " · ".join(details)
		ligne_details.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		infos.add_child(ligne_details)

	infos.add_child(_actions(e))

	_message = Label.new()
	_message.theme_type_variation = "TexteAccent"
	_message.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	infos.add_child(_message)
	_verifier_emulateur()

	if not String(_fiche["resume"]).is_empty():
		var resume := Label.new()
		resume.text = _fiche["resume"]
		resume.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		resume.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		resume.custom_minimum_size = Vector2(320, 0) * e
		infos.add_child(resume)

	statistiques(infos, [
		["recents", tr("Temps de jeu"), Affichage.duree(_fiche["temps_jeu_s"]), ""],
		["accueil", tr("Dernière session"), Affichage.date(_fiche["derniere_session"]), ""],
	])

	var fichier := Label.new()
	fichier.theme_type_variation = "TexteSecondaire"
	fichier.text = tr("Fichier : %s") % _fiche["fichier"]
	fichier.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	fichier.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	infos.add_child(fichier)


func _actions(e: float) -> Control:
	var ligne := HFlowContainer.new()
	ligne.add_theme_constant_override("h_separation", roundi(12 * e))
	ligne.add_theme_constant_override("v_separation", roundi(12 * e))

	_bouton_jouer = bouton(tr("Jouer"), "jouer", "jouer", _jouer)
	_bouton_jouer.theme_type_variation = "BoutonAccent"
	ligne.add_child(_bouton_jouer)

	_bouton_favori = bouton("", "favori", "favoris", _basculer_favori)
	ligne.add_child(_bouton_favori)
	_actualiser_favori()

	_bouton_coeur = bouton("", "coeur", "consoles", _coeur_suivant)
	ligne.add_child(_bouton_coeur)
	_actualiser_coeur()

	if not Lanceur.profils(_console).is_empty():
		ligne.add_child(bouton(tr("Choisir l'exécutable…"), "executable", "dossier", _choisir_executable))

	_bouton_statut = bouton("", "statut", "termine", _statut_suivant)
	ligne.add_child(_bouton_statut)
	_actualiser_statut()

	ligne.add_child(bouton(tr("Retour"), "retour", "retour", demander.bind("retour", {})))
	return ligne


func _jouer() -> void:
	_message.text = ""
	if Lanceur.lancer(_fiche["id"]):
		_message.text = tr("Lancement…")


func _basculer_favori() -> void:
	Bibliotheque.basculer_favori(_fiche["id"])
	_actualiser_favori()


func _actualiser_favori() -> void:
	var favori: bool = _fiche["favori"]
	_bouton_favori.text = tr("Retirer des favoris") if favori else tr("Ajouter aux favoris")
	_bouton_favori.icon = load("res://icones/favori_plein.svg" if favori else "res://icones/favoris.svg")


# Le choix tourne entre « par défaut » puis chaque profil de la console.
func _coeur_suivant() -> void:
	var choix: Array[String] = [""]
	choix.append_array(Array(Lanceur.profils(_console)))
	var actuel: String = "" if _fiche["coeur"] == null else String(_fiche["coeur"])
	var i: int = maxi(choix.find(actuel), 0)
	Bibliotheque.definir_coeur(_fiche["id"], choix[(i + 1) % choix.size()])
	_actualiser_coeur()
	_verifier_emulateur()


func _actualiser_coeur() -> void:
	var profils: PackedStringArray = Lanceur.profils(_console)
	_bouton_coeur.disabled = profils.size() <= 1
	if profils.is_empty():
		_bouton_coeur.text = tr("Aucun émulateur prévu")
		return
	var nom: String = Lanceur.nom_profil(_console, Lanceur.profil_du_jeu(_fiche))
	if _fiche["coeur"] == null:
		_bouton_coeur.text = tr("Émulateur : %s (par défaut)") % nom
	else:
		_bouton_coeur.text = tr("Émulateur : %s") % nom


func _statut_suivant() -> void:
	var i: int = STATUTS.find(String(_fiche["statut"]))
	Bibliotheque.definir_statut(_fiche["id"], STATUTS[(i + 1) % STATUTS.size()])
	_actualiser_statut()


func _actualiser_statut() -> void:
	_bouton_statut.text = tr("Statut : %s") % Affichage.statut(_fiche["statut"])


func _choisir_executable() -> void:
	var profil: String = Lanceur.profil_du_jeu(_fiche)
	var actuel: String = Lanceur.trouver_executable(_console, profil)
	var depart: String = actuel.get_base_dir() if not actuel.is_empty() else (Config.dossiers_emulateurs[0] if not Config.dossiers_emulateurs.is_empty() else "")
	var filtres: PackedStringArray = ["*.exe ; " + tr("Programmes")] if Lanceur.systeme() == "windows" else []
	choisir_fichier(tr("Exécutable de %s") % Lanceur.nom_profil(_console, profil), depart, filtres, _definir_executable.bind(profil))


func _definir_executable(chemin: String, profil: String) -> void:
	Config.definir_executable(_console, profil, chemin)
	_verifier_emulateur()
	if _message.text.is_empty():
		_message.text = tr("Exécutable enregistré pour %s.") % Lanceur.nom_profil(_console, profil)


# Prévient dès l'ouverture de la fiche si le jeu ne pourra pas se lancer.
func _verifier_emulateur() -> void:
	var profil: String = Lanceur.profil_du_jeu(_fiche)
	if profil.is_empty():
		_message.text = tr("Aucun émulateur n'est prévu pour cette console.")
	elif Config.mode_demo:
		_message.text = ""
	elif Lanceur.trouver_executable(_console, profil).is_empty():
		_message.text = tr("%s est introuvable : ajoutez son dossier dans les Paramètres (Émulateurs), ou indiquez l'exécutable avec « Choisir l'exécutable… ».") % Lanceur.nom_profil(_console, profil)
	else:
		_message.text = ""
