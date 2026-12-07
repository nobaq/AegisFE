extends Page
## Recherche instantanée dans toute la bibliothèque.
# Paramètres : {"texte": dernière recherche}, conservé pour le retour depuis une fiche.

const SCENE_BARRE: PackedScene = preload("res://composants/barre_recherche.tscn")
const SCENE_LIGNE: PackedScene = preload("res://composants/ligne_jeu.tscn")
# Au-delà, on invite à préciser : afficher 1 000 lignes ne sert à personne.
const MAX_RESULTATS: int = 60

var _barre: BarreRecherche
var _compte: Label
var _resultats: VBoxContainer


func titre_page() -> String:
	return tr("Rechercher")


func controle_initial() -> Control:
	return _barre.champ


func _ready() -> void:
	var colonne: VBoxContainer = creer_colonne()
	entete(colonne, tr("Rechercher"),
		Affichage.nombre(Bibliotheque.nombre_total(), "%d jeu dans la bibliothèque", "%d jeux dans la bibliothèque"))

	_barre = SCENE_BARRE.instantiate()
	colonne.add_child(_barre)
	_barre.champ.text = parametres.get("texte", "")
	_barre.texte_change.connect(_actualiser)
	_barre.valide.connect(func(_t: String) -> void: _focaliser_premier())

	_compte = Label.new()
	_compte.theme_type_variation = "TexteSecondaire"
	_compte.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	colonne.add_child(_compte)

	_resultats = VBoxContainer.new()
	_resultats.add_theme_constant_override("separation", roundi(10 * echelle()))
	var marge := MarginContainer.new()
	for cote: String in ["left", "top", "right", "bottom"]:
		marge.add_theme_constant_override("margin_" + cote, roundi(8 * echelle()))
	marge.add_child(_resultats)
	colonne.add_child(marge)

	_actualiser(_barre.champ.text)
	# Saisie ouverte d'emblée, sauf au retour d'une fiche (le focus revient au résultat).
	if parametres.get("texte", "").is_empty():
		_barre.activer.call_deferred()


func _actualiser(texte: String) -> void:
	parametres["texte"] = texte
	vider(_resultats)
	if texte.strip_edges().is_empty():
		_compte.text = tr("Tapez quelques lettres : la recherche ignore les accents et la casse.")
		return
	var trouves: Array[Dictionary] = Bibliotheque.rechercher(texte)
	if trouves.is_empty():
		_compte.text = tr("Aucun jeu ne correspond.")
		return
	if trouves.size() > MAX_RESULTATS:
		_compte.text = tr("%d résultats, les %d premiers affichés : précisez la recherche.") % [trouves.size(), MAX_RESULTATS]
	else:
		_compte.text = Affichage.nombre(trouves.size(), "%d résultat", "%d résultats")
	for fiche: Dictionary in trouves.slice(0, MAX_RESULTATS):
		var ligne: LigneJeu = SCENE_LIGNE.instantiate()
		ligne.configurer(fiche, true)
		ligne.jeu_choisi.connect(func(id: String) -> void: demander("fiche_jeu", {"id": id}))
		_resultats.add_child(ligne)


func _focaliser_premier() -> void:
	if _resultats.get_child_count() > 0:
		(_resultats.get_child(0) as Control).grab_focus()
