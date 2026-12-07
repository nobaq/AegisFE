extends Page
## Accueil : reprendre une partie, favoris, consoles.


func titre_page() -> String:
	return tr("Accueil")


func _ready() -> void:
	var colonne: VBoxContainer = creer_colonne()
	var consoles: Array[String] = Bibliotheque.consoles()
	var total: int = 0
	for console: String in consoles:
		total += Bibliotheque.nombre_jeux(console)

	entete(colonne, tr("Votre Musée du Jeu"),
		tr("%d jeux sur %d consoles · données d'exemple") % [total, consoles.size()])
	etagere(colonne, tr("Reprendre"), cartes_jeux(Bibliotheque.recents(12)))
	etagere(colonne, tr("Favoris"), cartes_jeux(Bibliotheque.favoris()))
	etagere(colonne, tr("Vos consoles"), cartes_consoles(consoles))
