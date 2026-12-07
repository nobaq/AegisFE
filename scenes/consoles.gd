extends Page
## Toutes les consoles qui ont au moins un jeu.


func titre_page() -> String:
	return tr("Consoles")


func _ready() -> void:
	var colonne: VBoxContainer = creer_colonne()
	var consoles: Array[String] = Bibliotheque.consoles()
	entete(colonne, tr("Consoles"), Affichage.nombre(consoles.size(), "%d console", "%d consoles"))
	if consoles.is_empty():
		message(colonne, tr("Aucune console pour l'instant."))
		return
	grille(colonne, cartes_consoles(consoles))
