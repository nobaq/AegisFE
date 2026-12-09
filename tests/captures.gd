extends Node
## Enregistre des captures des écrans principaux dans tests/captures/ (ignoré par Git),
## pour vérifier la mise en page sans tout parcourir à la main.
# Lancement : Godot --path <projet> --windowed --resolution 1920x1080 res://tests/captures.tscn

const PRINCIPAL: PackedScene = preload("res://scenes/principal.tscn")

var _principal: Node


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/captures"))
	Config.activer_demo()
	Bibliotheque.charger_exemple()
	_principal = PRINCIPAL.instantiate()
	add_child(_principal)

	await _scenario("1_accueil_bureau", "musee", "bureau", "accueil", {})
	await _scenario("2_consoles", "musee", "bureau", "consoles", {})
	await _scenario("3_liste_snes", "musee", "bureau", "liste_jeux", {"console": "snes"})
	Config.definir_couleur_console("snes", "#3DBDAE")
	await _scenario("3b_personnaliser", "musee", "bureau", "liste_jeux", {"console": "snes", "perso": true})
	Config.definir_couleur_console("snes", "")
	await _scenario("4_fiche", "musee", "bureau", "fiche_jeu", {"id": "snes/Super Metroid (Europe).zip"})
	# Le jeu d'exemple n'a pas de fichier : le lancement affiche le message d'erreur.
	Lanceur.lancer("snes/Super Metroid (Europe).zip")
	await _capturer("4b_erreur_lancement")
	_principal.call("_fermer_alerte")
	_principal.call("_sur_partie_lancee", "snes/Super Metroid (Europe).zip")
	await _capturer("4c_partie_en_cours")
	_principal.call("_fin_partie")
	await _scenario("5_parametres", "musee", "bureau", "parametres", {})
	await _scenario("5b_recherche", "musee", "bureau", "recherche", {"texte": "mario"})
	Config.affichage = "liste"
	await _scenario("5c_liste_vue", "musee", "bureau", "liste_jeux", {"console": "snes"})
	Config.affichage = "grille"
	_principal.call("_lancer_assistant")
	await _capturer("5d_assistant")
	_principal.call("_sur_navigation", "assistant_termine", {})
	await _capturer("5e_apres_assistant")
	# Profils d'exemple en mémoire (mode démonstration) : écran « Qui joue ? » et onglet Profils.
	Profils._assurer()
	Profils._profils.append({"id": "p2", "nom": "Léa", "couleur": Profils.COULEURS[4]})
	Profils._profils.append({"id": "p3", "nom": "Tom", "couleur": Profils.COULEURS[3]})
	_principal.call("_ouvrir_profils", false)
	await _capturer("5f_qui_joue")
	_principal.call("_sur_navigation", "profil_choisi", {})
	await _scenario("5g_parametres_profils", "musee", "bureau", "parametres", {"onglet": "profils"})
	await _scenario("6_accueil_portable", "oled", "portable", "accueil", {})
	await _scenario("7_accueil_canape", "canape", "bureau", "accueil", {})
	await _scenario("8_tactile", "musee", "tactile", "accueil", {})
	_principal.call("_ouvrir_tiroir")
	await _capturer("9_tactile_tiroir")
	get_tree().quit()


func _scenario(nom: String, theme_nom: String, format: String, page: String, params: Dictionary) -> void:
	Config.definir_theme(theme_nom)
	Config.definir_format(format)
	_principal.call("_fermer_tiroir", false)
	_principal.call("_ouvrir", {"page": page, "parametres": params}, "")
	await _capturer(nom)


func _capturer(nom: String) -> void:
	for i: int in 12:
		await get_tree().process_frame
	var image: Image = get_viewport().get_texture().get_image()
	image.save_png(ProjectSettings.globalize_path("res://tests/captures/%s.png" % nom))
