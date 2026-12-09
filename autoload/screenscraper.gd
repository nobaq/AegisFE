class_name ScreenScraper
extends RefCounted
## Construction des adresses de l'API ScreenScraper et lecture de ses réponses.
# Aucune dépendance au réseau ni à l'arbre de scènes : testable avec des
# réponses factices (tests/test_screenscraper.tscn).

const API: String = "https://api.screenscraper.fr/api2/"
const LOGICIEL: String = "AegisFE"
## Ordre de préférence des langues (résumé, genre) et des régions (titres, médias).
const LANGUES: Array[String] = ["fr", "en"]
const REGIONS: Array[String] = ["fr", "eu", "wor", "us", "jp", "ss"]
## Médias demandés : type ScreenScraper -> clé dans la fiche et dossier de rangement.
const MEDIAS: Array[Dictionary] = [
	{"type": "box-2D", "cle": "jaquette", "dossier": "jaquettes"},
	{"type": "ss", "cle": "capture", "dossier": "captures"},
	{"type": "sstitle", "cle": "titre_ecran", "dossier": "titres"},
	{"type": "wheel", "cle": "logo", "dossier": "logos"},
	{"type": "fanart", "cle": "fanart", "dossier": "fanarts"},
	{"type": "manuel", "cle": "manuel", "dossier": "manuels"},
	{"type": "video-normalized", "cle": "video", "dossier": "videos", "video": true},
]


## Adresse d'un service de l'API (« jeuInfos.php »…) avec les identifiants.
static func adresse(service: String, secrets: Dictionary, identifiant: String, mot_de_passe: String, parametres: Dictionary) -> String:
	var tout: Dictionary = {
		"devid": secrets.get("devid", ""),
		"devpassword": secrets.get("devpassword", ""),
		"softname": LOGICIEL,
		"output": "json",
		"ssid": identifiant,
		"sspassword": mot_de_passe,
	}
	tout.merge(parametres, true)
	var morceaux: PackedStringArray = []
	for cle: String in tout:
		morceaux.append("%s=%s" % [cle, String(str(tout[cle])).uri_encode()])
	return API + service + "?" + "&".join(morceaux)


## Lit le JSON renvoyé par l'API ; {} s'il est illisible.
static func lire(corps: PackedByteArray) -> Dictionary:
	var json := JSON.new()
	if json.parse(corps.get_string_from_utf8()) != OK or not json.data is Dictionary:
		return {}
	return json.data


## Quotas du compte : {"faites", "max", "threads"} (0 si inconnu).
static func quotas(reponse: Dictionary) -> Dictionary:
	var utilisateur: Variant = reponse.get("response", {}).get("ssuser", {})
	if not utilisateur is Dictionary:
		return {"faites": 0, "max": 0, "threads": 1}
	return {
		"faites": int(utilisateur.get("requeststoday", 0)),
		"max": int(utilisateur.get("maxrequestsperday", 0)),
		"threads": maxi(1, int(utilisateur.get("maxthreads", 1))),
	}


## Fiche ScreenScraper d'un jeu -> {"infos": {...pour la fiche...}, "medias": [{cle, dossier, url, format}]}.
## « elements » (titre, resume, infos, jaquette, capture, logo, fanart, video -> actif)
## limite ce qui est retenu ; un élément absent compte comme actif, sauf la vidéo.
static func analyser_jeu(jeu: Dictionary, elements: Dictionary) -> Dictionary:
	var infos: Dictionary = {
		"screenscraper_id": int(jeu.get("id", 0)) if str(jeu.get("id", "")).is_valid_int() else null,
	}
	if elements.get("titre", true):
		infos["titre"] = texte_region(jeu.get("noms", []))
	if elements.get("resume", true):
		infos["resume"] = texte_langue(jeu.get("synopsis", []))
		# Langue réellement obtenue : le bilan signale les résumés restés en anglais.
		infos["resume_langue"] = _valeur_choisie(jeu.get("synopsis", []), "langue", LANGUES) if not String(infos["resume"]).is_empty() else ""
	if elements.get("infos", true):
		infos["genre"] = _genre(jeu.get("genres", []))
		infos["joueurs"] = _texte(jeu.get("joueurs", {}))
		infos["annee"] = _annee(jeu.get("dates", []))
		var studio: String = _texte(jeu.get("developpeur", {}))
		infos["studio"] = studio if not studio.is_empty() else _texte(jeu.get("editeur", {}))
	var medias: Array[Dictionary] = []
	var liste: Variant = jeu.get("medias", [])
	for voulu: Dictionary in MEDIAS:
		if not elements.get(voulu["cle"], not voulu.get("video", false)):
			continue
		var choisi: Dictionary = _meilleur_media(liste, voulu["type"])
		if not choisi.is_empty():
			medias.append({
				"cle": voulu["cle"],
				"dossier": voulu["dossier"],
				"url": String(choisi.get("url", "")),
				"format": String(choisi.get("format", "png")).to_lower(),
			})
	return {"infos": infos, "medias": medias}


## Résultats de jeuRecherche -> [{gameid, titre, annee, region, studio, jaquette}],
## sans les entrées vides. « jaquette » : adresse de la boîte, pour l'aperçu.
static func analyser_recherche(reponse: Dictionary) -> Array[Dictionary]:
	var resultats: Array[Dictionary] = []
	var jeux: Variant = reponse.get("response", {}).get("jeux", [])
	if not jeux is Array:
		return resultats
	for jeu: Variant in jeux:
		if not jeu is Dictionary or not str(jeu.get("id", "")).is_valid_int():
			continue
		var boite: Dictionary = _meilleur_media(jeu.get("medias", []), "box-2D")
		var studio: String = _texte(jeu.get("developpeur", {}))
		resultats.append({
			"gameid": int(jeu["id"]),
			"titre": texte_region(jeu.get("noms", [])),
			"annee": _annee(jeu.get("dates", [])),
			"region": _valeur_choisie(jeu.get("noms", []), "region", REGIONS).to_upper(),
			"studio": studio if not studio.is_empty() else _texte(jeu.get("editeur", {})),
			"jaquette": String(boite.get("url", "")),
		})
	return resultats


## Types de boîtes proposés au choix de la jaquette, dans cet ordre.
const TYPES_JAQUETTE: Array[String] = ["box-2D", "box-3D"]


## Toutes les jaquettes d'une fiche ScreenScraper, pour le choix manuel :
## [{type, region, url, format, cle}], boîtes 2D d'abord, régions dans l'ordre
## de préférence, sans les images en double (même empreinte).
## « cle » identifie l'image (cache des aperçus) sans dépendre des identifiants.
static func jaquettes(jeu: Dictionary) -> Array[Dictionary]:
	var resultat: Array[Dictionary] = []
	var liste: Variant = jeu.get("medias", [])
	if not liste is Array:
		return resultat
	var vues: Dictionary = {}
	for type: String in TYPES_JAQUETTE:
		var candidats: Array[Dictionary] = []
		for m: Variant in liste:
			if m is Dictionary and String(m.get("type", "")) == type and not String(m.get("url", "")).is_empty():
				candidats.append(m)
		candidats.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return _rang_region(String(a.get("region", ""))) < _rang_region(String(b.get("region", ""))))
		for m: Dictionary in candidats:
			var empreinte: String = String(m.get("md5", m.get("crc", "")))
			if not empreinte.is_empty():
				if vues.has(empreinte):
					continue
				vues[empreinte] = true
			var region: String = String(m.get("region", ""))
			resultat.append({
				"type": type,
				"region": region,
				"url": String(m["url"]),
				"format": String(m.get("format", "png")).to_lower(),
				"cle": "%s-%s-%s" % [str(jeu.get("id", "")), type, empreinte if not empreinte.is_empty() else region],
			})
	return resultat


## Libellé d'une jaquette proposée : « Boîte 2D · Europe ».
static func libelle_jaquette(jaquette: Dictionary) -> String:
	var type: String = {
		"box-2D": _t("Boîte 2D"), "box-3D": _t("Boîte 3D"),
	}.get(String(jaquette.get("type", "")), String(jaquette.get("type", "")))
	var region: String = String(jaquette.get("region", ""))
	var nom_region: String = {
		"fr": _t("France"), "eu": _t("Europe"), "wor": _t("Monde"), "us": _t("États-Unis"),
		"jp": _t("Japon"), "ss": "ScreenScraper", "uk": _t("Royaume-Uni"), "de": _t("Allemagne"),
		"es": _t("Espagne"), "sp": _t("Espagne"), "it": _t("Italie"), "au": _t("Australie"), "br": _t("Brésil"),
		"kr": _t("Corée"), "cn": _t("Chine"), "ca": _t("Canada"), "nl": _t("Pays-Bas"),
	}.get(region, region.to_upper())
	return type if nom_region.is_empty() else "%s · %s" % [type, nom_region]


static func _rang_region(region: String) -> int:
	var i: int = REGIONS.find(region)
	return i if i >= 0 else REGIONS.size()


## Message clair pour un code de réponse HTTP de l'API.
static func message_erreur(code: int) -> String:
	match code:
		400:
			return _t("ScreenScraper n'a pas compris la demande.")
		401:
			return _t("L'API ScreenScraper est fermée aux non-membres en ce moment (serveurs chargés). Réessayez plus tard.")
		403:
			return _t("Identifiants refusés par ScreenScraper : vérifiez secrets.cfg et votre compte dans les Paramètres.")
		404:
			return _t("Jeu introuvable sur ScreenScraper.")
		423:
			return _t("L'API ScreenScraper est fermée pour le moment. Réessayez plus tard.")
		426:
			return _t("Cette version d'AegisFE est refusée par ScreenScraper.")
		429:
			return _t("Trop de demandes simultanées : AegisFE ralentit.")
		430:
			return _t("Quota quotidien ScreenScraper atteint. La suite reprendra demain.")
		431:
			return _t("Trop de jeux non reconnus aujourd'hui : ScreenScraper bloque jusqu'à demain.")
	return _t("Erreur ScreenScraper (code %d).") % code


## Le texte dans la meilleure région : fr, eu, wor, us, jp…, sinon le premier.
static func texte_region(liste: Variant) -> String:
	return _choisir(liste, "region", REGIONS)


## Le texte dans la meilleure langue : fr, sinon en, sinon le premier.
static func texte_langue(liste: Variant) -> String:
	return _choisir(liste, "langue", LANGUES)


static func _choisir(liste: Variant, champ: String, ordre: Array[String]) -> String:
	if not liste is Array or (liste as Array).is_empty():
		return ""
	for voulu: String in ordre:
		for entree: Variant in liste:
			if entree is Dictionary and String(entree.get(champ, "")) == voulu:
				# ScreenScraper renvoie parfois des entités HTML (&quot; &amp;…) dans ses textes.
				return String(entree.get("text", "")).strip_edges().xml_unescape()
	var premier: Variant = liste[0]
	return String(premier.get("text", "")).strip_edges().xml_unescape() if premier is Dictionary else ""


# Région ou langue de l'entrée que _choisir retiendrait ("" si liste vide).
static func _valeur_choisie(liste: Variant, champ: String, ordre: Array[String]) -> String:
	if not liste is Array or (liste as Array).is_empty():
		return ""
	for voulu: String in ordre:
		for entree: Variant in liste:
			if entree is Dictionary and String(entree.get(champ, "")) == voulu:
				return voulu
	var premier: Variant = liste[0]
	return String(premier.get(champ, "")) if premier is Dictionary else ""


static func _texte(valeur: Variant) -> String:
	return String(valeur.get("text", "")).strip_edges() if valeur is Dictionary else ""


# Le genre principal s'il est indiqué, sinon le premier.
static func _genre(genres: Variant) -> String:
	if not genres is Array or (genres as Array).is_empty():
		return ""
	var choisi: Variant = genres[0]
	for g: Variant in genres:
		if g is Dictionary and str(g.get("principale", "")) == "1":
			choisi = g
			break
	return texte_langue(choisi.get("noms", [])) if choisi is Dictionary else ""


# Année de sortie la plus ancienne (« 1994-04-18 » ou « 1994 »).
static func _annee(dates: Variant) -> Variant:
	var annee: int = 0
	if dates is Array:
		for d: Variant in dates:
			var texte: String = _texte(d)
			if texte.length() >= 4 and texte.left(4).is_valid_int():
				var a: int = texte.left(4).to_int()
				if a > 1950 and (annee == 0 or a < annee):
					annee = a
	return annee if annee > 0 else null


static func _meilleur_media(liste: Variant, type: String) -> Dictionary:
	if not liste is Array:
		return {}
	var candidats: Array[Dictionary] = []
	for m: Variant in liste:
		if m is Dictionary and String(m.get("type", "")) == type and not String(m.get("url", "")).is_empty():
			candidats.append(m)
	if candidats.is_empty():
		return {}
	for region: String in REGIONS:
		for m: Dictionary in candidats:
			if String(m.get("region", "")) == region:
				return m
	return candidats[0]


static func _t(texte: String) -> String:
	return String(TranslationServer.translate(texte))
