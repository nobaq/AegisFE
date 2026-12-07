extends Page
## Accueil : chiffres de la collection, reprendre une partie, favoris, consoles.


func titre_page() -> String:
	return tr("Accueil")


func _ready() -> void:
	var colonne: VBoxContainer = creer_colonne()
	var consoles: Array[String] = Bibliotheque.consoles()
	var total: int = Bibliotheque.nombre_total()
	var sous_titre: String = tr("Reprenez là où vous vous étiez arrêté.")
	if Config.mode_demo:
		sous_titre += " · " + tr("données d'exemple")
	entete(colonne, tr("Votre Musée du Jeu"), sous_titre)

	if total == 0:
		message(colonne, tr("Aucun jeu trouvé. Vérifiez vos dossiers de ROMs dans les Paramètres, puis relancez la recherche des jeux."))
		colonne.add_child(bouton(tr("Ouvrir les paramètres"), "parametres", "parametres", demander.bind("parametres", {})))
		return

	statistiques_collection(colonne)
	etagere(colonne, tr("Reprendre"), cartes_jeux(Bibliotheque.recents(12)))
	etagere(colonne, tr("Favoris"), cartes_jeux(Bibliotheque.favoris()))
	# Les consoles en briques, sur plusieurs rangées : plus lisible qu'un long défilement.
	titre_section(colonne, tr("Vos consoles"))
	grille(colonne, cartes_consoles(consoles))
