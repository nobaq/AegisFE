extends Node
## Profils familiaux : un nom et un avatar par personne, sans mot de passe, et
## les données de jeu propres à chacun (favoris, statut, temps de jeu, dernière
## session). La collection, les médias et les réglages restent communs.
# <données>/profils.json : {"actif": id, "profils": [{id, nom, couleur, image?, succes}]}
# <données>/profils/<id>.json : {id_jeu: {champs qui diffèrent des valeurs par défaut}}

## Profil actif remplacé : la bibliothèque recopie ses données dans les fiches.
signal profil_change
## Liste, nom ou avatar d'un profil modifié.
signal profils_modifies

## Champs d'une fiche de jeu qui appartiennent au profil, et leurs valeurs par défaut.
const DEFAUTS: Dictionary = {"favori": false, "statut": "jamais", "temps_jeu_s": 0, "derniere_session": null, "etat_reprise": "", "note": 0, "avis": ""}
## Couleurs d'avatar proposées (reprises des familles et des détails du thème).
const COULEURS: Array[String] = ["#E8625A", "#FFAF61", "#E8C15A", "#3DBDAE", "#6B97F2", "#BC8CEB", "#E85A84", "#8FA3B8"]
const NOM_MAX: int = 24
const FICHIER: String = "profils.json"
const DOSSIER: String = "profils"
const DOSSIER_AVATARS: String = "medias/avatars"
const EXTENSIONS_IMAGE: Array[String] = ["png", "jpg", "jpeg", "webp"]

var _profils: Array[Dictionary] = []
var _actif: String = ""
## Données de jeu du profil actif : id du jeu -> champs non par défaut.
var _donnees: Dictionary = {}
## Dossier de données pour lequel les profils sont chargés ("" : rien de chargé).
var _dossier_charge: String = ""
## Premier chargement sans profils.json : le premier profil reprend les données
## déjà présentes dans les fiches (favoris, temps de jeu d'avant V7).
var _a_migrer: bool = false
## Vrai une fois un profil choisi dans cette session (écran « Qui joue ? »).
var _choisi: bool = false
var _images: Dictionary = {}


func _ready() -> void:
	_assurer()


## Les profils ne s'enregistrent qu'avec un dossier de données, hors démonstration.
func gere() -> bool:
	return not Config.mode_demo and not Config.dossier_donnees.is_empty()


# --- Lecture ---

func profils() -> Array[Dictionary]:
	_assurer()
	var liste: Array[Dictionary] = []
	for p: Dictionary in _profils:
		liste.append(p.duplicate())
	return liste


func nombre() -> int:
	_assurer()
	return _profils.size()


func id_actif() -> String:
	_assurer()
	return _actif


func actif() -> Dictionary:
	return obtenir(id_actif())


func obtenir(id: String) -> Dictionary:
	_assurer()
	for p: Dictionary in _profils:
		if p["id"] == id:
			return p.duplicate()
	return {}


## Faut-il afficher « Qui joue ? » : plusieurs profils et aucun choisi cette session.
func doit_choisir() -> bool:
	return nombre() > 1 and not _choisi


func deja_choisi() -> bool:
	return _choisi


## Données de jeu du profil actif pour un jeu, valeurs par défaut comprises.
func donnees_jeu(id_jeu: String) -> Dictionary:
	_assurer()
	var resultat: Dictionary = DEFAUTS.duplicate()
	resultat.merge(_donnees.get(id_jeu, {}), true)
	resultat.erase("maj")
	return resultat


## Image d'avatar du profil, ou null (l'avatar est alors l'initiale sur sa couleur).
func image(id: String) -> Texture2D:
	var relatif: String = String(obtenir(id).get("image", ""))
	if relatif.is_empty() or not gere():
		return null
	var chemin: String = Config.chemin_donnees(relatif)
	if not FileAccess.file_exists(chemin):
		return null
	var cle: String = "%s@%d" % [chemin, FileAccess.get_modified_time(chemin)]
	if not _images.has(cle):
		_images[cle] = _carre(Image.load_from_file(chemin))
	return _images[cle]


# Recadre au centre en carré de 256 px : le masque rond de l'avatar suppose un carré.
static func _carre(img: Image) -> Texture2D:
	if img == null or img.is_empty():
		return null
	var cote: int = mini(img.get_width(), img.get_height())
	var carre: Image = img.get_region(Rect2i((img.get_width() - cote) / 2, (img.get_height() - cote) / 2, cote, cote))
	if cote > 256:
		carre.resize(256, 256, Image.INTERPOLATE_LANCZOS)
	carre.generate_mipmaps()
	return ImageTexture.create_from_image(carre)


## Initiale affichée dans l'avatar sans image.
static func initiale(nom: String) -> String:
	var propre: String = nom.strip_edges()
	return propre.substr(0, 1).to_upper() if not propre.is_empty() else "?"


# --- Choix et modification ---

func choisir(id: String) -> void:
	_assurer()
	if obtenir(id).is_empty():
		return
	_choisi = true
	if id == _actif:
		return
	_actif = id
	_charger_donnees()
	_enregistrer_liste()
	Journal.info("Profil actif : %s" % String(actif().get("nom", id)))
	profil_change.emit()


## Crée un profil et renvoie son id ("" si les profils ne sont pas enregistrables).
func creer(nom: String = "") -> String:
	_assurer()
	if not gere():
		return ""
	var id: String = _nouvel_id()
	var propre: String = _nom_propre(nom)
	if propre.is_empty():
		propre = tr("Joueur %d") % (_profils.size() + 1)
	_profils.append({"id": id, "nom": propre, "couleur": COULEURS[_profils.size() % COULEURS.size()], "succes": false})
	_enregistrer_liste()
	profils_modifies.emit()
	return id


## Profil principal : le premier de la liste. Il garde les sauvegardes et
## réglages d'origine des émulateurs ; les autres ont leurs propres dossiers.
func est_principal(id: String) -> bool:
	_assurer()
	return not _profils.is_empty() and _profils[0]["id"] == id


## Succès RetroAchievements autorisés pour ce profil (compte enregistré dans l'émulateur).
func succes(id: String) -> bool:
	return bool(obtenir(id).get("succes", false))


## Succès du profil actif : sinon, le lanceur les coupe le temps de la partie.
func succes_actifs() -> bool:
	return succes(id_actif())


func definir_succes(id: String, actifs: bool) -> void:
	_modifier(id, "succes", actifs)


func renommer(id: String, nom: String) -> void:
	var propre: String = _nom_propre(nom)
	if propre.is_empty():
		return
	_modifier(id, "nom", propre)


func definir_couleur(id: String, hex: String) -> void:
	_modifier(id, "couleur", hex)


## Copie l'image dans <données>/medias/avatars/ (l'original n'est jamais modifié).
## Renvoie un message d'erreur, ou "".
func definir_image(id: String, source: String) -> String:
	if not gere():
		return tr("Choisissez d'abord un dossier de données.")
	var extension: String = source.get_extension().to_lower()
	if not extension in EXTENSIONS_IMAGE:
		return tr("Format d'image non pris en charge : utilisez PNG, JPG ou WebP.")
	var relatif: String = "%s/%s.%s" % [DOSSIER_AVATARS, id, extension]
	var cible: String = Config.chemin_donnees(relatif)
	DirAccess.make_dir_recursive_absolute(cible.get_base_dir())
	if DirAccess.copy_absolute(source, cible) != OK:
		return tr("Impossible de copier l'image dans %s.") % cible.get_base_dir()
	_modifier(id, "image", relatif)
	return ""


func retirer_image(id: String) -> void:
	_modifier(id, "image", null)


## Supprime un profil et ses données de jeu. Le dernier profil ne se supprime pas.
func supprimer(id: String) -> bool:
	_assurer()
	if _profils.size() <= 1:
		return false
	var index: int = _profils.find_custom(func(p: Dictionary) -> bool: return p["id"] == id)
	if index < 0:
		return false
	var nom: String = String(_profils[index]["nom"])
	_profils.remove_at(index)
	if gere():
		var chemin: String = _chemin_donnees_profil(id)
		if FileAccess.file_exists(chemin):
			DirAccess.remove_absolute(chemin)
	Journal.info("Profil supprimé : %s" % nom)
	if id == _actif:
		_actif = _profils[0]["id"]
		_charger_donnees()
		_enregistrer_liste()
		profils_modifies.emit()
		profil_change.emit()
	else:
		_enregistrer_liste()
		profils_modifies.emit()
	return true


## Recopie dans le profil actif les champs personnels d'une fiche modifiée.
func memoriser(fiche: Dictionary) -> void:
	_assurer()
	if not gere():
		return
	var propres: Dictionary = {}
	for champ: String in DEFAUTS:
		var valeur: Variant = fiche.get(champ, DEFAUTS[champ])
		if valeur != DEFAUTS[champ]:
			propres[champ] = valeur
	# Date du dernier changement de favori, statut, note ou avis : en synchronisation,
	# le changement le plus récent l'emporte d'un appareil à l'autre.
	var avant: Dictionary = _donnees.get(fiche["id"], {})
	if avant.get("favori", false) != fiche.get("favori", false) or avant.get("statut", "jamais") != fiche.get("statut", "jamais") \
			or int(avant.get("note", 0)) != int(fiche.get("note", 0)) or String(avant.get("avis", "")) != String(fiche.get("avis", "")):
		propres["maj"] = int(Time.get_unix_time_from_system())
	elif avant.has("maj"):
		propres["maj"] = avant["maj"]
	var id_jeu: String = fiche["id"]
	if propres.is_empty():
		_donnees.erase(id_jeu)
	else:
		_donnees[id_jeu] = propres
	if not Fichiers.ecrire_json(_chemin_donnees_profil(_actif), _donnees):
		Journal.erreur("Impossible d'enregistrer : %s" % _chemin_donnees_profil(_actif))


## Données d'avant les profils : le premier profil reprend favoris, statut et temps
## de jeu des fiches. À appeler une fois, quand la bibliothèque est chargée.
func a_migrer() -> bool:
	_assurer()
	return _a_migrer


func adopter(fiches: Array) -> void:
	_a_migrer = false
	for fiche: Variant in fiches:
		if fiche is Dictionary:
			var propres: Dictionary = {}
			for champ: String in DEFAUTS:
				var valeur: Variant = fiche.get(champ, DEFAUTS[champ])
				if valeur != DEFAUTS[champ]:
					propres[champ] = valeur
			if not propres.is_empty():
				_donnees[fiche["id"]] = propres
	if gere() and not Fichiers.ecrire_json(_chemin_donnees_profil(_actif), _donnees):
		Journal.erreur("Impossible d'enregistrer : %s" % _chemin_donnees_profil(_actif))
	Journal.info("Profils : %d jeux repris dans le profil %s" % [_donnees.size(), String(actif().get("nom", ""))])


# --- Chargement ---

# Recharge si le dossier de données a changé (assistant, Paramètres).
func _assurer() -> void:
	var dossier: String = "" if not gere() else Config.dossier_donnees
	if dossier == _dossier_charge and not _profils.is_empty():
		return
	_dossier_charge = dossier
	_charger()


func _charger() -> void:
	_profils.clear()
	_donnees.clear()
	_a_migrer = false
	_choisi = false
	if not gere():
		# Démonstration : un profil en mémoire, les fiches gardent leurs valeurs.
		_profils.append({"id": "demo", "nom": tr("Joueur 1"), "couleur": COULEURS[0], "succes": true})
		_actif = "demo"
		return
	var lu: Variant = Fichiers.lire_json(Config.chemin_donnees(FICHIER))
	if lu is Dictionary:
		for brut: Variant in lu.get("profils", []):
			if brut is Dictionary and brut.has("id") and brut.has("nom"):
				var p: Dictionary = {"id": String(brut["id"]), "nom": String(brut["nom"]), "couleur": String(brut.get("couleur", COULEURS[0]))}
				# Succès RetroAchievements : par défaut, le premier profil seulement (le compte de l'émulateur).
				p["succes"] = bool(brut.get("succes", _profils.is_empty()))
				if brut.get("image") is String:
					p["image"] = brut["image"]
				_profils.append(p)
		_actif = String(lu.get("actif", ""))
	elif lu != null:
		Journal.erreur("Profils illisibles : %s" % Config.chemin_donnees(FICHIER))
	if _profils.is_empty():
		# Premier lancement avec les profils : un profil reprend les données existantes.
		_profils.append({"id": _nouvel_id(), "nom": tr("Joueur 1"), "couleur": COULEURS[0], "succes": true})
		_actif = _profils[0]["id"]
		_a_migrer = lu == null
		_enregistrer_liste()
	if obtenir(_actif).is_empty():
		_actif = _profils[0]["id"]
	_charger_donnees()


func _charger_donnees() -> void:
	_donnees.clear()
	if not gere():
		return
	var lu: Variant = Fichiers.lire_json(_chemin_donnees_profil(_actif))
	if lu is Dictionary:
		_donnees = lu
	elif lu != null:
		Journal.erreur("Données du profil illisibles : %s" % _chemin_donnees_profil(_actif))


func _enregistrer_liste() -> void:
	if not gere():
		return
	var chemin: String = Config.chemin_donnees(FICHIER)
	if not Fichiers.ecrire_json(chemin, {"actif": _actif, "profils": _profils}):
		Journal.erreur("Impossible d'enregistrer : %s" % chemin)


func _modifier(id: String, cle: String, valeur: Variant) -> void:
	_assurer()
	for p: Dictionary in _profils:
		if p["id"] == id:
			if p.get(cle) == valeur:
				return
			if valeur == null:
				p.erase(cle)
			else:
				p[cle] = valeur
			_enregistrer_liste()
			profils_modifies.emit()
			return


func _chemin_donnees_profil(id: String) -> String:
	return Config.chemin_donnees(DOSSIER.path_join(id + ".json"))


func _nom_propre(nom: String) -> String:
	return nom.strip_edges().substr(0, NOM_MAX).strip_edges()


func _nouvel_id() -> String:
	var n: int = _profils.size() + 1
	while not _trouver("p%d" % n).is_empty():
		n += 1
	return "p%d" % n


func _trouver(id: String) -> Dictionary:
	for p: Dictionary in _profils:
		if p["id"] == id:
			return p
	return {}


# --- Synchronisation entre appareils ---

## Données de jeu d'un profil telles qu'enregistrées (avec la date « maj »).
func donnees_de(id: String) -> Dictionary:
	_assurer()
	if id == _actif:
		return _donnees.duplicate(true)
	var lu: Variant = Fichiers.lire_json(_chemin_donnees_profil(id))
	return lu if lu is Dictionary else {}


## Remplace les données de jeu d'un profil ; le profil actif est rechargé et appliqué.
func remplacer_donnees(id: String, donnees: Dictionary) -> void:
	_assurer()
	if not gere() or obtenir(id).is_empty():
		return
	if not Fichiers.ecrire_json(_chemin_donnees_profil(id), donnees):
		Journal.erreur("Impossible d'enregistrer : %s" % _chemin_donnees_profil(id))
		return
	if id == _actif:
		_donnees = donnees.duplicate(true)
		profil_change.emit()


## Profil portant ce nom (sans tenir compte des majuscules), ou "".
func id_par_nom(nom: String) -> String:
	_assurer()
	for p: Dictionary in _profils:
		if String(p["nom"]).strip_edges().to_lower() == nom.strip_edges().to_lower():
			return p["id"]
	return ""


# --- Historique des sessions ---
# Une ligne par partie (jeu, date, durée), dans profils/<id>_sessions.json :
# de quoi tracer les semaines, les séries de jours et le bilan de l'année.

const SESSIONS_MAX: int = 5000


func _chemin_sessions(id: String) -> String:
	return Config.chemin_donnees(DOSSIER.path_join(id + "_sessions.json"))


func noter_session(id_jeu: String, duree_s: int) -> void:
	_assurer()
	if not gere() or duree_s <= 0:
		return
	var liste: Array = sessions(_actif)
	liste.append({"jeu": id_jeu, "date": Time.get_datetime_string_from_system(), "duree_s": duree_s})
	if liste.size() > SESSIONS_MAX:
		liste = liste.slice(liste.size() - SESSIONS_MAX)
	Fichiers.ecrire_json(_chemin_sessions(_actif), liste)


## Sessions d'un profil, de la plus ancienne à la plus récente.
func sessions(id: String) -> Array:
	var lu: Variant = Fichiers.lire_json(_chemin_sessions(id))
	return lu if lu is Array else []


## Remplace l'historique des sessions d'un profil (synchronisation).
func remplacer_sessions(id: String, liste: Array) -> void:
	_assurer()
	if not gere():
		return
	if liste.size() > SESSIONS_MAX:
		liste = liste.slice(liste.size() - SESSIONS_MAX)
	Fichiers.ecrire_json(_chemin_sessions(id), liste)
