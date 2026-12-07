extends Page
## Toutes les consoles qui ont au moins un jeu, avec les chiffres de la collection.


func titre_page() -> String:
	return tr("Toutes les consoles")


func _ready() -> void:
	var colonne: VBoxContainer = creer_colonne()
	var consoles: Array[String] = Bibliotheque.consoles()
	entete(colonne, tr("Toutes les consoles"), tr("Votre collection, soigneusement organisée par plateforme."))
	if consoles.is_empty():
		message(colonne, tr("Aucune console pour l'instant."))
		return
	statistiques_collection(colonne)
	grille(colonne, cartes_consoles(consoles))
