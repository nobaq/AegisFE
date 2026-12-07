extends Page
## Jeux d'une console ou d'une collection, en grille ou en liste, avec filtres et tri.
# Paramètres : {"console": id} ou {"collection": "favoris" | "recents"},
# plus « filtre » et « tri », conservés pour le retour depuis une fiche.

const SCENE_LIGNE: PackedScene = preload("res://composants/ligne_jeu.tscn")
# Les éléments sont créés par lots d'une image à l'autre : une console de
# 500 jeux s'affiche aussitôt au lieu de figer l'interface.
const LOT: int = 40

const FILTRES: Array = [
	["tous", "Tous"], ["favoris", "Favoris"], ["en-cours", "En cours"],
	["jamais", "Jamais lancés"], ["termine", "Terminés"],
]
const TRIS: Array = [["titre", "A → Z"], ["annee", "Année"], ["recent", "Dernière session"]]

var _titre: String = ""
var _source: Array[Dictionary] = []
var _fiches: Array[Dictionary] = []
var _zone: VBoxContainer
var _conteneur: Container
var _construits: int = 0
var _generation: int = 0


func titre_page() -> String:
	return _titre


func _ready() -> void:
	var colonne: VBoxContainer = creer_colonne()
	var sous_titre: String = ""
	if parametres.has("console"):
		var id: String = parametres["console"]
		var p: Dictionary = Plateformes.obtenir(id)
		_titre = Plateformes.nom(id)
		_source = Bibliotheque.jeux(id)
		sous_titre = "%s · %s · %s" % [p.get("constructeur", ""), Affichage.annee(p.get("annee")),
			Affichage.nombre(_source.size(), "%d jeu", "%d jeux")]
	else:
		match parametres.get("collection", ""):
			"favoris":
				_titre = tr("Favoris")
				_source = Bibliotheque.favoris()
			"recents":
				_titre = tr("Récemment joués")
				_source = Bibliotheque.recents(200)
			"a_terminer":
				_titre = tr("À terminer")
				_source = Bibliotheque.par_statut("en-cours")
		sous_titre = Affichage.nombre(_source.size(), "%d jeu", "%d jeux")

	entete(colonne, _titre, sous_titre)
	if _source.is_empty():
		message(colonne, tr("Aucun jeu ici pour l'instant."))
		return
	colonne.add_child(_outils())
	_zone = VBoxContainer.new()
	colonne.add_child(_zone)
	_afficher()


## Au retour d'une fiche, l'élément visé peut ne pas encore être créé.
func controle_pour_cle(cle: String) -> Control:
	var trouve: Control = super(cle)
	if trouve != null or cle.is_empty():
		return trouve
	for i: int in range(_construits, _fiches.size()):
		if _fiches[i]["id"] == cle:
			_construire_jusqua(i + 1)
			return super(cle)
	return null


# --- Barre d'outils : affichage, filtre, tri ---

func _outils() -> Control:
	var e: float = echelle()
	var flux := HFlowContainer.new()
	flux.add_theme_constant_override("h_separation", roundi(10 * e))
	flux.add_theme_constant_override("v_separation", roundi(10 * e))

	var affichages: Array = [["grille", tr("Grille"), "grille"], ["liste", tr("Liste"), "liste"]]
	_puces(flux, affichages, Config.affichage, "affichage_", _choisir_affichage)
	flux.add_child(_espace(e))

	var filtres: Array = []
	for f: Array in FILTRES:
		filtres.append([f[0], tr(f[1]), ""])
	_puces(flux, filtres, parametres.get("filtre", "tous"), "filtre_", _choisir_filtre)
	flux.add_child(_espace(e))

	var tris: Array = []
	for t: Array in TRIS:
		tris.append([t[0], tr(t[1]), ""])
	_puces(flux, tris, _tri(), "tri_", _choisir_tri)
	return flux


func _choisir_affichage(valeur: String) -> void:
	Config.definir_affichage(valeur)
	_afficher()


func _choisir_filtre(valeur: String) -> void:
	parametres["filtre"] = valeur
	_afficher()


func _choisir_tri(valeur: String) -> void:
	parametres["tri"] = valeur
	_afficher()


func _puces(parent: Control, options: Array, actuelle: String, prefixe: String, appliquer: Callable) -> void:
	var groupe := ButtonGroup.new()
	for option: Array in options:
		var valeur: String = option[0]
		var b := Button.new()
		b.theme_type_variation = "Puce"
		b.text = option[1]
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		if not String(option[2]).is_empty():
			b.icon = load("res://icones/%s.svg" % option[2])
		b.toggle_mode = true
		b.button_group = groupe
		b.button_pressed = valeur == actuelle
		b.focus_mode = Control.FOCUS_ALL
		b.set_meta("cle", prefixe + valeur)
		b.pressed.connect(func() -> void: appliquer.call(valeur))
		Affichage.focus_au_survol(b)
		parent.add_child(b)


func _espace(e: float) -> Control:
	var espace := Control.new()
	espace.custom_minimum_size = Vector2(18 * e, 0)
	return espace


func _tri() -> String:
	var defaut: String = "recent" if parametres.get("collection", "") == "recents" else "titre"
	return parametres.get("tri", defaut)


# --- Résultats ---

func _afficher() -> void:
	_generation += 1
	vider(_zone)
	_fiches = _filtrer()
	var compte := Label.new()
	compte.theme_type_variation = "TexteSecondaire"
	compte.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	compte.text = Affichage.nombre(_fiches.size(), "%d jeu affiché", "%d jeux affichés")
	_zone.add_child(compte)
	if _fiches.is_empty():
		message(_zone, tr("Aucun jeu ne correspond à ce filtre."))
		return

	if Config.affichage == "liste":
		var liste := VBoxContainer.new()
		liste.add_theme_constant_override("separation", roundi(10 * echelle()))
		_conteneur = liste
	else:
		_conteneur = HFlowContainer.new()
	_conteneur.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var marge := MarginContainer.new()
	for cote: String in ["left", "top", "right", "bottom"]:
		marge.add_theme_constant_override("margin_" + cote, roundi(18 * echelle()))
	marge.add_child(_conteneur)
	_zone.add_child(marge)

	_construits = 0
	_construire_jusqua(LOT)
	_continuer(_generation)


func _continuer(generation: int) -> void:
	while _construits < _fiches.size():
		await get_tree().process_frame
		# Filtre changé ou page quittée entre-temps : ce lot n'a plus lieu d'être.
		if generation != _generation or not is_inside_tree():
			return
		_construire_jusqua(_construits + LOT)


func _construire_jusqua(n: int) -> void:
	var fin: int = mini(n, _fiches.size())
	for i: int in range(_construits, fin):
		_conteneur.add_child(_element(_fiches[i]))
	_construits = maxi(_construits, fin)


func _element(fiche: Dictionary) -> Control:
	if Config.affichage == "liste":
		var ligne: LigneJeu = SCENE_LIGNE.instantiate()
		ligne.configurer(fiche, parametres.has("collection"))
		ligne.jeu_choisi.connect(_ouvrir)
		return ligne
	var carte: CarteJeu = CARTE_JEU.instantiate()
	carte.configurer(fiche)
	carte.jeu_choisi.connect(_ouvrir)
	return carte


func _ouvrir(id: String) -> void:
	demander("fiche_jeu", {"id": id})


func _filtrer() -> Array[Dictionary]:
	var filtre: String = parametres.get("filtre", "tous")
	var resultat: Array[Dictionary] = []
	for fiche: Dictionary in _source:
		match filtre:
			"favoris":
				if not fiche["favori"]:
					continue
			"en-cours", "jamais", "termine":
				if fiche["statut"] != filtre:
					continue
		resultat.append(fiche)
	match _tri():
		"annee":
			resultat.sort_custom(_par_annee)
		"recent":
			resultat.sort_custom(_par_session)
		_:
			resultat.sort_custom(Bibliotheque.trier_par_titre)
	return resultat


# Année inconnue en dernier, puis ordre alphabétique.
func _par_annee(a: Dictionary, b: Dictionary) -> bool:
	var ya: int = a["annee"] if a["annee"] != null else 99999
	var yb: int = b["annee"] if b["annee"] != null else 99999
	if ya != yb:
		return ya < yb
	return Bibliotheque.trier_par_titre(a, b)


# Plus récente d'abord ; jamais lancé en dernier, puis ordre alphabétique.
func _par_session(a: Dictionary, b: Dictionary) -> bool:
	var sa: String = a["derniere_session"] if a["derniere_session"] != null else ""
	var sb: String = b["derniere_session"] if b["derniere_session"] != null else ""
	if sa != sb:
		return sa > sb
	return Bibliotheque.trier_par_titre(a, b)
