extends Node
## Test de la lecture des réponses ScreenScraper, avec une réponse factice :
## aucune connexion, aucun identifiant, rien d'écrit sur le disque (mode démo).
# Lancement : Godot --headless --path <projet> res://tests/test_screenscraper.tscn

const ID: String = "snes/Super Metroid (Europe).zip"

const REPONSE: String = """{
 "header": {"success": "true"},
 "response": {
  "ssuser": {"id": "membre", "maxthreads": "1", "requeststoday": "12", "maxrequestsperday": "20000"},
  "jeu": {
   "id": "1234",
   "noms": [{"region": "us", "text": "Super Metroid"}, {"region": "fr", "text": "Super Metroid (FR)"}],
   "synopsis": [{"langue": "en", "text": "Samus returns."}, {"langue": "fr", "text": "Samus revient sur Zèbes."}],
   "editeur": {"id": "1", "text": "Nintendo"},
   "developpeur": {"id": "2", "text": "Nintendo R&D1"},
   "joueurs": {"text": "1"},
   "dates": [{"region": "us", "text": "1994-04-18"}, {"region": "jp", "text": "1994-03-19"}],
   "genres": [
    {"id": "1", "principale": "0", "noms": [{"langue": "en", "text": "Platform"}]},
    {"id": "2", "principale": "1", "noms": [{"langue": "en", "text": "Action"}, {"langue": "fr", "text": "Action-exploration"}]}
   ],
   "medias": [
    {"type": "box-2D", "region": "us", "url": "https://exemple/us.png", "format": "png"},
    {"type": "box-2D", "region": "eu", "url": "https://exemple/eu.png", "format": "png"},
    {"type": "ss", "region": "wor", "url": "https://exemple/ss.png", "format": "png"},
    {"type": "fanart", "url": "https://exemple/fanart.jpg", "format": "jpg"},
    {"type": "video-normalized", "url": "https://exemple/video.mp4", "format": "mp4"}
   ]
  }
 }
}"""

var _echecs: int = 0
var _verifications: int = 0


func _ready() -> void:
	Config.activer_demo()
	var reponse: Dictionary = ScreenScraper.lire(REPONSE.to_utf8_buffer())
	_verifier(not reponse.is_empty(), "réponse lue")
	var q: Dictionary = ScreenScraper.quotas(reponse)
	_verifier(q["faites"] == 12 and q["max"] == 20000 and q["threads"] == 1, "quotas lus")

	var analyse: Dictionary = ScreenScraper.analyser_jeu(reponse["response"]["jeu"], {})
	var infos: Dictionary = analyse["infos"]
	_verifier(infos["titre"] == "Super Metroid (FR)", "titre de la région fr en priorité")
	_verifier(infos["resume"] == "Samus revient sur Zèbes.", "résumé en français")
	_verifier(infos["genre"] == "Action-exploration", "genre principal, en français")
	_verifier(infos["annee"] == 1994, "année la plus ancienne")
	_verifier(infos["studio"] == "Nintendo R&D1", "développeur comme studio")
	_verifier(infos["joueurs"] == "1", "nombre de joueurs")
	_verifier(infos["screenscraper_id"] == 1234, "identifiant ScreenScraper")
	var medias: Array = analyse["medias"]
	var par_cle: Dictionary = {}
	for m: Dictionary in medias:
		par_cle[m["cle"]] = m
	_verifier(par_cle.get("jaquette", {}).get("url", "") == "https://exemple/eu.png", "jaquette européenne préférée à l'américaine")
	_verifier(par_cle.has("capture") and par_cle.has("fanart"), "capture et illustration retenues")
	_verifier(not par_cle.has("video"), "pas de vidéo quand l'option est désactivée")
	_verifier(ScreenScraper.analyser_jeu(reponse["response"]["jeu"], {"video": true})["medias"].any(
		func(m: Dictionary) -> bool: return m["cle"] == "video" and m["format"] == "mp4"), "vidéo retenue quand l'option est active")
	var limite: Dictionary = ScreenScraper.analyser_jeu(reponse["response"]["jeu"], {"titre": false, "infos": false, "capture": false})
	_verifier(not limite["infos"].has("titre") and not limite["infos"].has("annee") and limite["infos"].has("resume"), "infos non voulues écartées")
	_verifier(not limite["medias"].any(func(m: Dictionary) -> bool: return m["cle"] == "capture"), "média non voulu écarté")

	var adresse: String = ScreenScraper.adresse("jeuInfos.php", {"devid": "d", "devpassword": "p"}, "membre", "mdp", {"romnom": "Super Metroid (Europe).zip", "systemeid": 4})
	_verifier(adresse.begins_with(ScreenScraper.API + "jeuInfos.php?"), "adresse du service")
	_verifier(adresse.contains("romnom=Super%20Metroid%20%28Europe%29.zip"), "nom de fichier encodé")
	_verifier(adresse.contains("softname=AegisFE") and adresse.contains("output=json"), "logiciel et format indiqués")

	var recherche: Dictionary = ScreenScraper.lire("""{"response": {"jeux": [{"id": "1234", "noms": [{"region": "eu", "text": "Super Metroid"}], "dates": [{"text": "1994"}]}, {}]}}""".to_utf8_buffer())
	var resultats: Array[Dictionary] = ScreenScraper.analyser_recherche(recherche)
	_verifier(resultats.size() == 1 and resultats[0]["gameid"] == 1234 and resultats[0]["annee"] == 1994, "résultats de recherche, entrée vide écartée")
	_verifier(ScreenScraper.message_erreur(430).contains("Quota"), "message clair pour le quota")

	# Fiche mise à jour sans effacer ce qu'on savait déjà, et résumé écrit à la main gardé.
	Bibliotheque.installer({"snes": [{"fichier": "Super Metroid (Europe).zip", "chemin": "", "titre": "Super Metroid", "studio": "Ancien"}]})
	Bibliotheque.definir_infos(ID, {"titre": "Super Metroid (FR)", "studio": "", "annee": 1994}, {}, true)
	var fiche: Dictionary = Bibliotheque.jeu(ID)
	_verifier(fiche["titre"] == "Super Metroid (FR)" and fiche["annee"] == 1994, "fiche mise à jour")
	_verifier(fiche["studio"] == "Ancien", "info vide ignorée")
	Bibliotheque.definir_resume(ID, "Mon résumé")
	Bibliotheque.definir_infos(ID, {"resume": "Résumé ScreenScraper"}, {}, true)
	_verifier(Bibliotheque.jeu(ID)["resume"] == "Mon résumé", "résumé écrit à la main conservé")
	_verifier(not Scraper.ss_pret().is_empty(), "ScreenScraper refusé en mode démo")

	# Choix de la jaquette : 2D d'abord, régions dans l'ordre, doublons écartés.
	var boites: Array[Dictionary] = ScreenScraper.jaquettes({"id": "42", "medias": [
		{"type": "box-3D", "region": "eu", "url": "http://x/3d-eu", "format": "png", "md5": "c"},
		{"type": "box-2D", "region": "us", "url": "http://x/2d-us", "format": "jpg", "md5": "a"},
		{"type": "box-2D", "region": "jp", "url": "http://x/2d-jp", "format": "png", "md5": "b"},
		{"type": "box-2D", "region": "fr", "url": "http://x/2d-fr", "format": "png", "md5": "d"},
		{"type": "box-2D", "region": "eu", "url": "http://x/2d-eu", "format": "png", "md5": "d"},
		{"type": "ss", "region": "eu", "url": "http://x/ss", "format": "png"},
	]})
	var ordre: PackedStringArray = []
	for b: Dictionary in boites:
		ordre.append("%s/%s" % [b["type"], b["region"]])
	_verifier(",".join(ordre) == "box-2D/fr,box-2D/us,box-2D/jp,box-3D/eu", "jaquettes proposées dans l'ordre, sans doublon : %s" % ",".join(ordre))
	_verifier(ScreenScraper.libelle_jaquette(boites[0]) == "Boîte 2D · France", "libellé d'une jaquette")
	_verifier(not String(boites[0]["cle"]).contains("http"), "clé d'aperçu sans adresse")
	_verifier(not Scraper.ss_lister_jaquettes(ID).is_empty(), "liste des jaquettes refusée en mode démo")

	print("%d vérifications, %d échecs" % [_verifications, _echecs])
	get_tree().quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, libelle: String) -> void:
	_verifications += 1
	if condition:
		print("ok     " + libelle)
	else:
		_echecs += 1
		print("ÉCHEC  " + libelle)
