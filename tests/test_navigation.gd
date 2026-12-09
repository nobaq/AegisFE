extends Node
## Test automatique de la navigation : simule des appuis de manette sur tous les
## écrans, dans les trois thèmes et les trois formats, et vérifie que le focus
## n'est jamais perdu.
# Lancement : Godot --headless --path <projet> res://tests/test_navigation.tscn

const PRINCIPAL: PackedScene = preload("res://scenes/principal.tscn")

var _echecs: int = 0
var _etapes: int = 0


func _ready() -> void:
	# Bibliothèque d'exemple : le test ne dépend ni des ROMs ni du dossier de données.
	Config.activer_demo()
	Bibliotheque.charger_exemple()
	var principal: Node = PRINCIPAL.instantiate()
	add_child(principal)
	await _images(5)
	_verifier("démarrage")
	await _tester_stick(principal)

	for format: String in ["bureau", "portable", "tactile"]:
		Config.definir_format(format)
		await _images(3)
		_verifier("format " + format)
		await _parcours(format)

	for nom: String in Config.THEMES:
		Config.definir_theme(nom)
		await _images(3)
		_verifier("thème " + nom)

	print("--- %d étapes, %d échec(s)" % [_etapes, _echecs])
	get_tree().quit(1 if _echecs > 0 else 0)


func _parcours(format: String) -> void:
	var tactile: bool = format == "tactile"
	# Accueil : « Reprendre la partie » a le focus et relance le dernier jeu (le
	# jeu d'exemple n'a pas de fichier : message d'erreur, focus rendu ensuite).
	_exiger_cle("reprendre", "")
	await _appuyer("ui_accept")
	_exiger_cle("", "Compris")
	await _appuyer("ui_accept")
	_exiger_cle("reprendre", "")
	# Voir la fiche -> Jouer (même message d'erreur) -> favori -> retour.
	await _appuyer("ui_right")
	_exiger_cle("reprendre_fiche", "")
	await _appuyer("ui_accept")
	await _appuyer("ui_accept")
	_exiger_cle("", "Compris")
	await _appuyer("ui_right")
	_exiger_cle("", "Compris")
	await _appuyer("ui_accept")
	_exiger_cle("jouer", "")
	await _appuyer("ui_right")
	await _appuyer("ui_accept")
	# Menu Options : il prend le focus, le garde, et Retour le rend au bouton.
	await _appuyer("ui_right")
	_exiger_cle("options", "")
	await _appuyer("ui_accept")
	_exiger_prefixe("opt_")
	for i: int in 4:
		await _appuyer("ui_down")
	_exiger_prefixe("opt_")
	await _appuyer("ui_cancel")
	_exiger_cle("options", "")
	await _appuyer("ui_cancel")
	# Descente dans les étagères puis sortie vers la barre latérale.
	for i: int in 3:
		await _appuyer("ui_down")
	for i: int in 2:
		await _appuyer("ui_right")
	for i: int in 8:
		await _appuyer("ui_left")
	if tactile:
		await _appuyer("ui_cancel")
	# Toute la barre se descend jusqu'à « Quitter », sans fuir vers la page,
	# puis se remonte jusqu'à « Accueil » sans en sortir.
	for i: int in 20:
		await _appuyer("ui_down")
	_exiger_entree("Quitter")
	for i: int in 20:
		await _appuyer("ui_up")
	_exiger_entree("Changer de profil")
	# « Qui joue ? » : le profil actif a le focus, B ramène là où on était.
	await _appuyer("ui_accept")
	await _images(3)
	_exiger_cle("profil_demo", "")
	await _appuyer("ui_cancel")
	await _images(3)
	if tactile:
		await _appuyer("ui_cancel")
	else:
		_exiger_entree("Changer de profil")
		await _appuyer("ui_down")
	_exiger_entree("Accueil")
	# Rechercher (champ de saisie) -> retour vers la barre.
	await _appuyer("ui_down")
	_exiger_entree("Rechercher")
	await _appuyer("ui_accept")
	await _appuyer("ui_cancel" if tactile else "ui_left")
	_exiger_entree("Rechercher")
	# Statistiques : la page s'ouvre et rend la main à la barre.
	await _appuyer("ui_down")
	_exiger_entree("Statistiques")
	await _appuyer("ui_accept")
	await _images(3)
	await _appuyer("ui_cancel" if tactile else "ui_left")
	_exiger_entree("Statistiques")
	# Consoles -> liste (barre d'outils, filtre) -> fiche -> retours.
	await _appuyer("ui_down")
	_exiger_entree("Toutes les consoles")
	await _appuyer("ui_accept")
	await _appuyer("ui_accept")
	await _appuyer("ui_right")
	await _appuyer("ui_accept")
	# Descente à travers les rangées de filtres (leur nombre dépend de la largeur)
	# jusqu'au premier jeu.
	await _appuyer("ui_down")
	for i: int in 6:
		if _cle_focus().contains("/"):
			break
		await _appuyer("ui_down")
	await _appuyer("ui_accept")
	await _appuyer("ui_cancel")
	await _appuyer("ui_cancel")
	await _appuyer("ui_cancel")
	# Une plateforme de la barre ouvre directement sa liste de jeux.
	if not format == "portable":
		await _aller_vers_entree("Mega Drive")
		await _appuyer("ui_accept")
		await _appuyer("ui_cancel")
	# Paramètres : descente jusqu'aux thèmes, à travers les dossiers et l'émulateur de
	# chaque console, sans appuyer sur les boutons de
	# dossiers (ils ouvriraient le sélecteur de fichiers du système), puis
	# changement de thème à la manette.
	await _aller_vers_entree("Paramètres")
	await _appuyer("ui_accept")
	# La page prend le focus une image après sa mise en page (principal._focaliser_page).
	await _images(3)
	_exiger_prefixe("onglet_")
	# Chaque onglet s'ouvre à la manette et se parcourt sans perdre le focus.
	for onglet: String in ["profils", "medias", "screenscraper", "emulateurs", "a_propos", "apparence"]:
		for i: int in 8:
			if _cle_focus() == "onglet_" + onglet:
				break
			await _appuyer("ui_right")
		_exiger_prefixe("onglet_" + onglet)
		await _appuyer("ui_accept")
		_exiger_prefixe("onglet_" + onglet)
		if onglet != "apparence":
			for i: int in 8:
				await _appuyer("ui_down")
			for i: int in 12:
				if _cle_focus().begins_with("onglet_"):
					break
				await _appuyer("ui_up")
			# Revenir au premier onglet pour reprendre la recherche vers la droite.
			for i: int in 8:
				await _appuyer("ui_left")
	for i: int in 20:
		if _cle_focus().begins_with("theme_"):
			break
		await _appuyer("ui_down")
	_exiger_prefixe("theme_")
	await _appuyer("ui_accept")
	await _appuyer("ui_cancel")
	await _appuyer("ui_cancel")


# Stick droit sur l'accueil : la page défile sans changer la sélection, puis
# la sélection passe sur un élément visible, sans que la vue ne bouge.
func _tester_stick(principal: Node) -> void:
	# Sans manette branchée, le _process de la fenêtre lirait un stick au repos
	# et relâcherait aussitôt : le test pilote seul le défilement.
	principal.set_process(false)
	var avant: String = _cle_focus()
	var zone: ScrollContainer = principal.call("_zone_a_defiler")
	_etapes += 1
	if zone == null:
		_echecs += 1
		print("ÉCHEC  stick droit : aucune zone à faire défiler")
		principal.set_process(true)
		return
	var depart: int = zone.scroll_vertical
	for i: int in 30:
		principal.call("_defiler_au_stick", 1.0 / 60.0, 1.0)
		await _images(1)
	var arrivee: int = zone.scroll_vertical
	_egal_stick("stick droit : la page descend", arrivee > depart + 200, true)
	_egal_stick("stick droit : sélection inchangée pendant le défilement", _cle_focus(), avant)
	principal.call("_defiler_au_stick", 1.0 / 60.0, 0.0)
	await _images(15)
	var focus: Control = get_viewport().gui_get_focus_owner()
	_egal_stick("stick droit : sélection visible au relâchement",
		focus != null and zone.get_global_rect().encloses(focus.get_global_rect()), true)
	_egal_stick("stick droit : la vue ne bouge plus", zone.scroll_vertical, arrivee)
	# Retour en haut pour la suite du test.
	for i: int in 60:
		principal.call("_defiler_au_stick", 1.0 / 60.0, -1.0)
		await _images(1)
	principal.call("_defiler_au_stick", 1.0 / 60.0, 0.0)
	await _images(5)
	_egal_stick("stick droit : retour en haut", zone.scroll_vertical, 0)
	var reprendre: Control = principal.get("_page").call("controle_initial")
	reprendre.grab_focus()
	await _images(5)
	principal.set_process(true)


func _egal_stick(nom: String, obtenu: Variant, attendu: Variant) -> void:
	_etapes += 1
	if obtenu == attendu:
		print("ok     %s" % nom)
	else:
		_echecs += 1
		print("ÉCHEC  %s : obtenu %s, attendu %s" % [nom, obtenu, attendu])


func _exiger_prefixe(prefixe: String) -> void:
	_etapes += 1
	if _cle_focus().begins_with(prefixe):
		print("ok     focus attendu : %s…" % prefixe)
	else:
		_echecs += 1
		var f: Control = get_viewport().gui_get_focus_owner()
		print("ÉCHEC  focus attendu : %s…, obtenu : %s (%s %s)" % [prefixe, _cle_focus(), f.get_class() if f else "aucun", f.get_path() if f else ""])


## Descend dans la barre latérale jusqu'à l'entrée voulue.
func _aller_vers_entree(nom: String) -> void:
	for i: int in 25:
		var focus: Control = get_viewport().gui_get_focus_owner()
		if focus != null and focus.tooltip_text == nom:
			break
		await _appuyer("ui_down")
	_exiger_entree(nom)


func _cle_focus() -> String:
	var focus: Control = get_viewport().gui_get_focus_owner()
	return String(focus.get_meta("cle", "")) if focus != null else ""


## Vérifie l'élément focalisé, par sa clé ou par son texte.
func _exiger_cle(cle: String, texte: String) -> void:
	_etapes += 1
	var focus: Control = get_viewport().gui_get_focus_owner()
	var obtenue: String = _cle_focus()
	var texte_obtenu: String = (focus as Button).text if focus is Button else ""
	if (not cle.is_empty() and obtenue == cle) or (not texte.is_empty() and texte_obtenu == texte):
		print("ok     focus attendu : %s%s" % [cle, texte])
	else:
		_echecs += 1
		print("ÉCHEC  focus attendu : %s%s, obtenu : %s %s" % [cle, texte, obtenue, texte_obtenu])


func _appuyer(action: String) -> void:
	var appui := InputEventAction.new()
	appui.action = action
	appui.pressed = true
	Input.parse_input_event(appui)
	await _images(2)
	var relache := InputEventAction.new()
	relache.action = action
	relache.pressed = false
	Input.parse_input_event(relache)
	await _images(2)
	_verifier(action)


func _verifier(contexte: String) -> void:
	_etapes += 1
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus == null:
		_echecs += 1
		print("ÉCHEC  %-14s focus perdu" % contexte)
		return
	var cle: String = String(focus.get_meta("cle", ""))
	var texte: String = (focus as Button).text if focus is Button else ""
	print("ok     %-14s %s %s %s" % [contexte, focus.get_class(), cle, texte])


## Vérifie que le focus est sur l'entrée de barre attendue (repérée par son
## infobulle, présente aussi quand la barre est réduite aux icônes).
func _exiger_entree(attendue: String) -> void:
	_etapes += 1
	var focus: Control = get_viewport().gui_get_focus_owner()
	var obtenue: String = focus.tooltip_text if focus != null else "(aucun)"
	if obtenue == attendue:
		print("ok     entrée attendue : %s" % attendue)
	else:
		_echecs += 1
		print("ÉCHEC  entrée attendue : %s, obtenue : %s" % [attendue, obtenue])


func _images(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame
