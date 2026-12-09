class_name SuccesFiche
extends VBoxContainer
## Panneau « Succès RetroAchievements » (ou « Trophées PlayStation 3 ») de la
## fiche de jeu : compteur, points, barre, et les badges (obtenus en couleur, les
## autres grisés). Seulement pour les profils autorisés.
# La fiche se reconstruit souvent (largeur, médias) : la réponse est gardée ici,
# d'un panneau au suivant, et n'est demandée qu'une fois par ouverture de fiche.

const BADGES_MAX: int = 48

## Réponse reçue pour le jeu affiché : {id, resultat, erreur, demande}.
static var _etat: Dictionary = {}
static var _vivant: WeakRef

var _fiche: Dictionary = {}


## Nouvelle fiche ouverte : la progression sera redemandée.
static func oublier() -> void:
	_etat = {}


## Ajoute le panneau au parent si le jeu y a droit.
static func ajouter(parent: Container, fiche: Dictionary, e: float) -> void:
	if not trophees_ps3_possibles(fiche) and not Succes.disponible(fiche):
		return
	var panneau := SuccesFiche.new()
	panneau._fiche = fiche
	panneau.add_theme_constant_override("separation", roundi(8 * e))
	ElementsFiche.cadre_section(parent, e).add_child(panneau)


# Trophées PS3 : lus dans les dossiers de RPCS3, sans compte. Même règle que
# les succès : seulement pour les profils autorisés.
static func trophees_ps3_possibles(fiche: Dictionary) -> bool:
	if fiche.is_empty() or Config.mode_demo or Lanceur.systeme() != "windows":
		return false
	if Bibliotheque.console_de(fiche["id"]) != "ps3" or not Profils.succes(Profils.id_actif()):
		return false
	return Lanceur.profils("ps3").has("rpcs3")


func _ready() -> void:
	_vivant = weakref(self)
	Succes.progression_recue.connect(func(id: String, resultat: Dictionary, erreur: String) -> void:
		SuccesFiche._recevoir(id, resultat, erreur))
	if String(_etat.get("id", "")) != String(_fiche["id"]):
		_etat = {"id": _fiche["id"], "resultat": {}, "erreur": "", "demande": false}
	_remplir()
	if _etat["demande"]:
		return
	_etat["demande"] = true
	if trophees_ps3_possibles(_fiche):
		_demander_trophees_ps3()
	else:
		Succes.demander(_fiche)


func _demander_trophees_ps3() -> void:
	var id: String = _fiche["id"]
	var chemin: String = String(_fiche.get("chemin", ""))
	var exe: String = Lanceur.trouver_executable("ps3", "rpcs3")
	if exe.is_empty():
		_recevoir(id, {}, tr("RPCS3 introuvable : indiquez son exécutable dans Paramètres › Émulateurs."))
		return
	# L'ISO est lue sur le disque : hors du fil principal.
	WorkerThreadPool.add_task(func() -> void:
		var ensembles: Array[Dictionary] = TropheesPs3.progression(chemin, exe)
		SuccesFiche._recevoir.call_deferred(id, {"ps3": true, "ensembles": ensembles}, ""), false, "Trophées PS3")


static func _recevoir(id: String, resultat: Dictionary, erreur: String) -> void:
	if String(_etat.get("id", "")) != id:
		return
	_etat["resultat"] = resultat
	_etat["erreur"] = erreur
	var panneau: SuccesFiche = _vivant.get_ref() if _vivant != null else null
	if panneau != null and is_instance_valid(panneau):
		panneau._remplir()


func _remplir() -> void:
	Page.vider(self)
	var e: float = Config.palette().echelle
	var ps3: bool = trophees_ps3_possibles(_fiche)
	add_child(ElementsFiche.titre_section(tr("Trophées PlayStation 3") if ps3 else tr("Succès RetroAchievements"), e, 16.0, false))
	var erreur: String = String(_etat.get("erreur", ""))
	var resultat: Dictionary = _etat.get("resultat", {})
	if not erreur.is_empty():
		add_child(ElementsFiche.texte(erreur, "Texte13"))
		return
	if resultat.is_empty():
		add_child(ElementsFiche.texte(tr("Chargement des trophées…") if ps3 else tr("Chargement des succès…"), "Texte13"))
		return
	if not ps3:
		_dessiner_progression(resultat, "", false, e)
		return
	var ensembles: Array = resultat.get("ensembles", [])
	if ensembles.is_empty():
		add_child(ElementsFiche.texte(tr("Aucun trophée encore : RPCS3 crée la liste au premier lancement du jeu."), "Texte13"))
		return
	for ensemble: Dictionary in ensembles:
		# Compilation (ex. trilogie) : un ensemble par jeu, chacun titré.
		_dessiner_progression(ensemble, String(ensemble["titre"]) if ensembles.size() > 1 else "", true, e)


func _dessiner_progression(r: Dictionary, sous_titre: String, ps3: bool, e: float) -> void:
	var p: Palette = Config.palette()
	if not sous_titre.is_empty():
		add_child(ElementsFiche.texte(sous_titre, "Gras"))
	var total: int = int(r["total"])
	if total == 0:
		add_child(ElementsFiche.texte(tr("Aucun succès pour ce jeu sur RetroAchievements."), "Texte13"))
		return
	var obtenus: int = int(r["obtenus"])
	var resume: String = tr("%d trophées sur %d · %d points sur %d") if ps3 else tr("%d succès sur %d · %d points sur %d")
	add_child(ElementsFiche.texte(resume % [obtenus, total, int(r["points_obtenus"]), int(r["points_total"])], "Texte13"))
	var barre := ProgressBar.new()
	barre.show_percentage = false
	barre.max_value = total
	barre.value = obtenus
	barre.custom_minimum_size.y = 6 * e
	var fond := StyleBoxFlat.new()
	fond.bg_color = p.surface_2
	fond.set_corner_radius_all(roundi(3 * e))
	var plein := StyleBoxFlat.new()
	plein.bg_color = p.accent
	plein.set_corner_radius_all(roundi(3 * e))
	barre.add_theme_stylebox_override("background", fond)
	barre.add_theme_stylebox_override("fill", plein)
	add_child(barre)
	var liste: Array = r["succes"]
	if obtenus > 0:
		var dernier: Dictionary = liste[0]
		add_child(ElementsFiche.texte((tr("Dernier trophée : %s — %s") if ps3 else tr("Dernier succès : %s — %s")) % [dernier["titre"], dernier["description"]], "Texte13"))
	# Badges : survol (souris) pour le détail ; les grisés restent à obtenir.
	var badges := HFlowContainer.new()
	badges.add_theme_constant_override("h_separation", roundi(6 * e))
	badges.add_theme_constant_override("v_separation", roundi(6 * e))
	add_child(badges)
	for a: Dictionary in liste.slice(0, BADGES_MAX):
		var image := TextureRect.new()
		image.custom_minimum_size = Vector2(44, 44) * e
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.tooltip_text = "%s (%d)\n%s" % [a["titre"], int(a["points"]), a["description"]]
		image.mouse_filter = Control.MOUSE_FILTER_PASS
		if not a["obtenu"]:
			image.modulate = Color(0.45, 0.45, 0.45, 0.55)
		badges.add_child(image)
		var afficher: Callable = func(tex: Texture2D) -> void:
			if is_instance_valid(image):
				image.texture = tex
		# Trophée caché non gagné : un « ? » plutôt que son image, qui en dirait trop.
		if ps3 and a["cache"] and not a["obtenu"]:
			image.texture = load("res://icones/trophee_cache.svg")
			continue
		if ps3:
			Scraper.texture_fichier(String(a["badge"]), 96, afficher)
		else:
			Succes.badge(String(a["badge"]), afficher)
	if liste.size() > BADGES_MAX:
		add_child(ElementsFiche.texte(tr("… et %d autres.") % (liste.size() - BADGES_MAX), "Texte13"))
