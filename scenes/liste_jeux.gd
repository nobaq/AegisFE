extends Page
## Jeux d'une console, ou d'une collection (favoris, récents).
# Paramètres : {"console": id} ou {"collection": "favoris" | "recents"}.

var _titre: String = ""


func titre_page() -> String:
	return _titre


func _ready() -> void:
	var colonne: VBoxContainer = creer_colonne()
	var fiches: Array[Dictionary] = []
	var sous_titre: String = ""

	if parametres.has("console"):
		var id: String = parametres["console"]
		var p: Dictionary = Plateformes.obtenir(id)
		_titre = Plateformes.nom(id)
		fiches = Bibliotheque.jeux(id)
		sous_titre = "%s · %s · %s" % [p.get("constructeur", ""), Affichage.annee(p.get("annee")),
			tr_n("%d jeu", "%d jeux", fiches.size()) % fiches.size()]
	else:
		match parametres.get("collection", ""):
			"favoris":
				_titre = tr("Favoris")
				fiches = Bibliotheque.favoris()
			"recents":
				_titre = tr("Récents")
				fiches = Bibliotheque.recents(60)
		sous_titre = tr_n("%d jeu", "%d jeux", fiches.size()) % fiches.size()

	entete(colonne, _titre, sous_titre)
	if fiches.is_empty():
		message(colonne, tr("Aucun jeu ici pour l'instant."))
		return
	grille(colonne, cartes_jeux(fiches))
