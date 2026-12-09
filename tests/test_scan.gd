extends Node
## Test du scan sur les ROMs factices de tests/roms (fichiers vides bien nommés),
## de la normalisation de recherche et de la vitesse de recherche.
# Lancement : Godot --headless --path <projet> res://tests/test_scan.tscn

var _echecs: int = 0
var _verifs: int = 0


func _ready() -> void:
	var racine: String = ProjectSettings.globalize_path("res://tests/roms")
	var analyse := AnalyseRoms.new()
	var resultat: Dictionary = analyse.analyser(PackedStringArray([racine]), {}, Callable())
	var consoles: Dictionary = resultat["consoles"]

	_egal("consoles trouvées", _trier(consoles.keys()), ["gc", "megadrive", "psx", "snes", "switch", "switch2"])
	_egal("jeux snes", _titres(consoles["snes"]), ["Chrono Trigger", "Super Mario World", "The Legend of Zelda : A Link to the Past"])
	_egal("jeux megadrive", _titres(consoles["megadrive"]), ["Sonic The Hedgehog", "Streets of Rage 2"])
	# Sans doublon « Creatures » (.bin de même nom que le .cue), sans fichiers
	# des dossiers plugins/ et media/, Parasite Eve regroupé (dossiers CD1/CD2).
	_egal("jeux psx", _titres(consoles["psx"]), ["Crash Bandicoot", "Creatures", "Final Fantasy VII", "Metal Gear Solid", "Parasite eve"])
	_egal("dossier « Switch 2 »", _titres(consoles["switch2"]), ["Mario Kart World", "Mario Tennis Fever"])
	_egal("étiquettes de version retirées", _titres(consoles["switch"]), ["Pokemon Mystery Dungeon Rescue Team DX"])
	_egal("Pikmin en .iso et .rvz : un seul jeu, format préféré", consoles["gc"].map(func(f: Dictionary) -> String: return f["fichier"]), ["Pikmin (Europe).iso"])
	_egal("Parasite Eve a 2 disques", _par_titre(consoles["psx"], "Parasite eve").get("disques", []).size(), 2)

	var ff7: Dictionary = _par_titre(consoles["psx"], "Final Fantasy VII")
	_egal("FF7 lancé par son .m3u", ff7.get("fichier"), "Final Fantasy VII (France).m3u")
	_egal("FF7 a 3 disques", ff7.get("disques", []).size(), 3)
	var mgs: Dictionary = _par_titre(consoles["psx"], "Metal Gear Solid")
	_egal("MGS lancé par le disque 1", mgs.get("fichier"), "Metal Gear Solid (France) (Disc 1).chd")
	_egal("MGS a 2 disques", mgs.get("disques", []).size(), 2)
	var crash: Dictionary = _par_titre(consoles["psx"], "Crash Bandicoot")
	_egal("Crash dans son sous-dossier", crash.get("fichier"), "Crash Bandicoot (Europe)/Crash Bandicoot (Europe).cue")
	_egal("chemin absolu", crash.get("chemin"), racine.path_join("psx/Crash Bandicoot (Europe)/Crash Bandicoot (Europe).cue"))
	_vrai("dossier inconnu signalé", Array(resultat["ignores"]).any(func(x: String) -> bool: return x.ends_with("inconnu")))

	# Un rescan garde ce que l'utilisateur a fait (favori, temps de jeu).
	var ancienne: Dictionary = (consoles["snes"][0] as Dictionary).duplicate(true)
	ancienne["favori"] = true
	ancienne["temps_jeu_s"] = 1234
	var second: Dictionary = analyse.analyser(PackedStringArray([racine]), {ancienne["id"]: ancienne}, Callable())
	var revu: Dictionary = _par_titre(second["consoles"]["snes"], ancienne["titre"])
	_egal("favori conservé au rescan", revu.get("favori"), true)
	_egal("temps conservé au rescan", revu.get("temps_jeu_s"), 1234)

	_egal("normalisation", AnalyseRoms.normaliser("Pokémon : Version Émeraude !"), "pokemon version emeraude")
	_egal("nettoyage d'un titre", analyse.titre_depuis_fichier("Legend_of_Zelda, The (USA) (Rev 1) [!].sfc"), "The Legend of Zelda")
	_egal("code de disque retiré", analyse.titre_depuis_fichier("SLES_525.41.Grand Theft Auto - San Andreas.iso"), "Grand Theft Auto : San Andreas")
	_egal("code de disque avec tiret", AnalyseRoms.sans_code_disque("SLUS-20946 - Shadow of the Colossus.iso"), "Shadow of the Colossus.iso")
	_egal("titre sans code inchangé", AnalyseRoms.sans_code_disque("Slesh Sisters.iso"), "Slesh Sisters.iso")

	_tester_vitesse_recherche()
	_tester_cache_vignettes()
	_tester_adresses_android()
	_tester_complements_switch()
	_tester_bios()
	_tester_succes()
	_tester_synchro()
	_tester_versions()
	_tester_manette()
	_tester_collections_intelligentes()
	_tester_statistiques()
	_tester_controle()
	_tester_controle_editeurs()
	_tester_recherche_intelligente()
	_tester_installation()
	print("--- %d vérifications, %d échec(s)" % [_verifs, _echecs])
	get_tree().quit(1 if _echecs > 0 else 0)


# 2 000 jeux fictifs : la recherche doit tenir dans une image (16 ms).
func _tester_vitesse_recherche() -> void:
	var analyse := AnalyseRoms.new()
	var consoles: Dictionary = {}
	var mots: Array = ["Super", "Mario", "Zelda", "Sonic", "Final", "Fantasy", "Street", "Metroid", "Kart", "Racing", "Pokémon", "Quest"]
	for c: String in ["snes", "megadrive", "psx", "gba"]:
		var liste: Array = []
		for i: int in 500:
			var titre: String = "%s %s %d" % [mots[i % mots.size()], mots[(i * 7) % mots.size()], i]
			var fiche: Dictionary = AnalyseRoms.fiche_vide(c, titre + ".zip")
			fiche["titre"] = titre
			liste.append(fiche)
		consoles[c] = liste
	Bibliotheque.installer(consoles)
	var debut: int = Time.get_ticks_usec()
	var trouves: Array[Dictionary] = []
	for requete: String in ["m", "ma", "mar", "mario", "mario kart", "pokemon"]:
		trouves = Bibliotheque.rechercher(requete)
	var moyenne_ms: float = (Time.get_ticks_usec() - debut) / 6000.0
	print("       recherche sur 2 000 jeux : %.2f ms en moyenne" % moyenne_ms)
	_vrai("recherche « pokemon » trouve « Pokémon »", trouves.size() > 0)
	var debut_approche: int = Time.get_ticks_usec()
	var approches: Array[Dictionary] = Bibliotheque.rechercher("metrodi")
	print("       recherche tolérante sur 2 000 jeux : %.1f ms" % ((Time.get_ticks_usec() - debut_approche) / 1000.0))
	_vrai("faute tolérée sur 2 000 jeux", approches.size() > 0)
	_vrai("recherche en moins de 16 ms", moyenne_ms < 16.0)


# Vignettes regroupées : relues après fermeture, refaites si la source est plus récente.
func _tester_cache_vignettes() -> void:
	# Dans .godot/ (ignoré par Git), jamais sur C:.
	var racine: String = ProjectSettings.globalize_path("res://.godot/test_cache_vignettes")
	var paquet: String = CacheVignettes.nom_paquet("medias/snes/jaquettes/Zelda.webp", 270)
	for ext: String in [".paquet", ".index.json"]:
		if FileAccess.file_exists(racine.path_join(paquet + ext)):
			DirAccess.remove_absolute(racine.path_join(paquet + ext))
	var cache := CacheVignettes.new(racine)
	cache.ecrire(paquet, "a", 100, PackedByteArray([1, 2, 3]))
	cache.ecrire(paquet, "b", 100, PackedByteArray([4, 5]))
	cache.ecrire(paquet, "a", 200, PackedByteArray([6, 7, 8, 9]))
	_egal("vignette relue", cache.lire(paquet, "b", 100), PackedByteArray([4, 5]))
	cache.fermer()
	var relu := CacheVignettes.new(racine)
	_egal("vignette remplacée, relue après fermeture", relu.lire(paquet, "a", 150), PackedByteArray([6, 7, 8, 9]))
	_egal("source plus récente : vignette à refaire", relu.lire(paquet, "a", 300).size(), 0)
	_egal("vignette inconnue", relu.lire(paquet, "z", 0).size(), 0)
	relu.fermer()
	_egal("un seul fichier par dossier et palier", DirAccess.get_files_at(racine.path_join("270")).size(), 2)


func _egal(nom: String, obtenu: Variant, attendu: Variant) -> void:
	_verifs += 1
	if obtenu == attendu:
		print("ok     %s" % nom)
	else:
		_echecs += 1
		print("ÉCHEC  %s : obtenu %s, attendu %s" % [nom, obtenu, attendu])


func _vrai(nom: String, condition: bool) -> void:
	_egal(nom, condition, true)


func _titres(liste: Array) -> Array:
	var titres: Array = []
	for f: Dictionary in liste:
		titres.append(f["titre"])
	return _trier(titres)


func _trier(a: Array) -> Array:
	var copie: Array = a.duplicate()
	copie.sort()
	return copie


func _par_titre(liste: Array, titre: String) -> Dictionary:
	for f: Dictionary in liste:
		if f["titre"] == titre:
			return f
	return {}


# Le sélecteur d'Android renvoie des adresses content:// : AegisFE les lit en chemins.
func _tester_adresses_android() -> void:
	_egal("android : dossier interne", Fichiers.depuis_android("content://com.android.externalstorage.documents/tree/primary%3AROMs"), "/storage/emulated/0/ROMs")
	_egal("android : sous-dossier", Fichiers.depuis_android("content://com.android.externalstorage.documents/tree/primary%3AROMs%2Fmegadrive"), "/storage/emulated/0/ROMs/megadrive")
	_egal("android : carte SD", Fichiers.depuis_android("content://com.android.externalstorage.documents/tree/1A2B-3C4D%3AJeux"), "/storage/1A2B-3C4D/Jeux")
	_egal("android : fichier", Fichiers.depuis_android("content://com.android.externalstorage.documents/tree/primary%3AROMs/document/primary%3AROMs%2Fgba%2F170.zip"), "/storage/emulated/0/ROMs/gba/170.zip")
	_egal("android : chemin ordinaire inchangé", Fichiers.depuis_android("H:/Emulateurs/Roms"), "H:/Emulateurs/Roms")


# Mises à jour et DLC Switch : jamais listés comme des jeux.
func _tester_complements_switch() -> void:
	var fichiers: Array[String] = [
		"Kirby et le monde oublie.xci",
		"Metroid Prime 4 Beyond (v1.1.0) (JP) SuperXCI-MBC.xci",
		"Pokémon Mystery Dungeon Rescue Team DX v1.0 NTSC NSP.nsp",
		"Pokémon Mystery Dungeon Rescue Team DX v1.3.0.nsp",
		"Sonic x Shadow Generation [01005EA01C0FC000][v0].xci",
		"Sonic x Shadow Generation [01005EA01C0FC800][v393216].nsp",
		"Sonic x Shadow Generation [01005EA01C0FD001][v0].nsp",
		"The Patrick Star Game [01008AF01AD22000] [v131072] (1G+1U)[rr].nsp",
		"Zelda Tears of the Kingdom [UPD] v1.2.1.nsp",
		"Mario Kart 8 Deluxe DLC Booster Course Pass.nsp",
		"Splatoon 3 v2.0.0.nsp",
	]
	var gardes: Array[String] = AnalyseRoms.sans_complements_switch(fichiers)
	_egal("Switch : jeux gardés", gardes, [
		"Kirby et le monde oublie.xci",
		"Metroid Prime 4 Beyond (v1.1.0) (JP) SuperXCI-MBC.xci",
		"Pokémon Mystery Dungeon Rescue Team DX v1.0 NTSC NSP.nsp",
		"Sonic x Shadow Generation [01005EA01C0FC000][v0].xci",
		"The Patrick Star Game [01008AF01AD22000] [v131072] (1G+1U)[rr].nsp",
		# Sans son jeu de base, un .nsp versionné reste visible (peut-être un jeu complet).
		"Splatoon 3 v2.0.0.nsp",
	])
	_vrai("autres consoles intactes", AnalyseRoms.sans_complements_switch(["Jeu v1.2 [UPD].iso"] as Array[String]).size() == 1)


# BIOS : reconnu par empreinte, présent par nom, manquant sinon.
func _tester_bios() -> void:
	var racine: String = ProjectSettings.globalize_path("res://tests/tmp_bios")
	DirAccess.make_dir_recursive_absolute(racine.path_join("bios/gba"))
	DirAccess.make_dir_recursive_absolute(racine.path_join("bios/saturn"))
	var f := FileAccess.open(racine.path_join("bios/saturn/sega_101.bin"), FileAccess.WRITE)
	f.store_string("pas un vrai BIOS")
	f.close()
	var dossier: String = racine.path_join("bios")
	_egal("BIOS présent par son nom", VerifBios.verifier("saturn", dossier)["etat"], "present")
	_egal("BIOS manquant", VerifBios.verifier("segacd", dossier)["etat"], "manquant")
	_vrai("BIOS Mega-CD obligatoire", bool(VerifBios.verifier("segacd", dossier)["obligatoire"]))
	_egal("console sans BIOS au catalogue", VerifBios.verifier("snes", dossier)["etat"], "manquant")
	# Dossier des BIOS d'une seule console (bios/ps2) : les voisins sont aussi lus.
	_vrai("dossiers voisins lus", VerifBios.dossiers_candidats(dossier.path_join("gba"), ["saturn"]).has(dossier.path_join("saturn")))
	DirAccess.remove_absolute(racine.path_join("bios/saturn/sega_101.bin"))
	for d: String in ["bios/saturn", "bios/gba", "bios", ""]:
		DirAccess.remove_absolute(racine.path_join(d))


# RetroAchievements : titres rapprochés et réponse du site lue sans réseau.
func _tester_succes() -> void:
	_egal("article déplacé", Succes.normaliser("Legend of Zelda, The: A Link to the Past"), Succes.normaliser("The Legend of Zelda - A Link to the Past (Europe)"))
	_egal("accents et régions", Succes.normaliser("Pokémon Version Rouge (France) [!]"), "pokemon version rouge")
	var liste: Array = Succes._preparer_liste([
		{"ID": 10, "Title": "Gran Turismo 4", "Hashes": []},
		{"ID": 11, "Title": "~Hack~ Gran Turismo 4", "Hashes": []},
		{"ID": 12, "Title": "Sonic the Hedgehog", "Hashes": ["ABCDEF"]},
	])
	_egal("hacks écartés", liste.size(), 2)
	var titres: Array[String] = ["Gran Turismo 4 (Europe)"]
	_egal("trouvé par titre", Succes._chercher(liste, "", titres), 10)
	var aucun: Array[String] = ["Autre jeu"]
	_egal("trouvé par empreinte", Succes._chercher(liste, "abcdef", aucun), 12)
	var r: Dictionary = Succes.lire_progression({"Title": "GT4", "Achievements": {
		"1": {"Title": "A", "Description": "", "Points": 5, "BadgeName": "1", "DisplayOrder": 2, "DateEarned": "2026-12-01 10:00:00"},
		"2": {"Title": "B", "Description": "", "Points": 10, "BadgeName": "2", "DisplayOrder": 1},
		"3": {"Title": "C", "Description": "", "Points": 25, "BadgeName": "3", "DisplayOrder": 3, "DateEarned": "2026-12-05 10:00:00", "DateEarnedHardcore": "2026-12-05 10:00:00"},
	}}, 10)
	_egal("succès obtenus", r["obtenus"], 2)
	_egal("points obtenus", r["points_obtenus"], 30)
	_egal("le plus récent en tête", r["succes"][0]["titre"], "C")
	_egal("à obtenir en dernier", r["succes"][2]["titre"], "B")


# Synchronisation : le temps de chaque appareil s'additionne une seule fois,
# favori et statut suivent le changement le plus récent.
func _tester_synchro() -> void:
	# PC : 100 s à lui. Tablette : 40 s à elle, favori plus récent.
	var pc: Dictionary = {"snes/a.zip": {"temps_jeu_s": 100, "maj": 10}}
	var tablette: Dictionary = {"tab": {"snes/a.zip": {"temps": 40, "favori": true, "statut": "en-cours", "maj": 20}}}
	var r: Dictionary = Synchro.fusionner(pc, {}, tablette)
	_egal("temps additionné", r["donnees"]["snes/a.zip"]["temps_jeu_s"], 140)
	_egal("favori le plus récent", r["donnees"]["snes/a.zip"].get("favori", false), true)
	_egal("temps exporté = le sien", r["export"]["snes/a.zip"]["temps"], 100)
	# Deuxième synchro sans nouvelle partie : rien ne double.
	var r2: Dictionary = Synchro.fusionner(r["donnees"], r["deja"], tablette)
	_egal("pas de double compte", r2["donnees"]["snes/a.zip"]["temps_jeu_s"], 140)
	_egal("export stable", r2["export"]["snes/a.zip"]["temps"], 100)
	# Nouvelle partie de 30 s sur le PC, 10 s de plus sur la tablette.
	var local: Dictionary = r2["donnees"].duplicate(true)
	local["snes/a.zip"]["temps_jeu_s"] = 170
	tablette["tab"]["snes/a.zip"]["temps"] = 50
	var r3: Dictionary = Synchro.fusionner(local, r2["deja"], tablette)
	_egal("parties des deux côtés", r3["donnees"]["snes/a.zip"]["temps_jeu_s"], 180)
	# Fichier de la tablette disparu : son temps reste.
	var r4: Dictionary = Synchro.fusionner(r3["donnees"], r3["deja"], {})
	_egal("appareil disparu", r4["donnees"]["snes/a.zip"]["temps_jeu_s"], 180)
	# Favori retiré ici plus tard : le retrait gagne.
	var retire: Dictionary = r3["donnees"].duplicate(true)
	retire["snes/a.zip"].erase("favori")
	retire["snes/a.zip"]["maj"] = 30
	_egal("retrait plus récent", Synchro.fusionner(retire, r3["deja"], tablette)["donnees"]["snes/a.zip"].get("favori", false), false)


# Mises à jour : comparaison des numéros de version.
func _tester_versions() -> void:
	_vrai("1.2.10 > 1.2.9", MiseAJour.plus_recente("v1.2.10", "1.2.9"))
	_vrai("0.2 > 0.1.0", MiseAJour.plus_recente("0.2", "0.1.0"))
	_vrai("même version", not MiseAJour.plus_recente("0.1.0", "v0.1"))
	_vrai("plus ancienne", not MiseAJour.plus_recente("0.0.9", "0.1.0"))


# Manette commune : style deviné par le nom, section .ini réécrite sans toucher au reste.
func _tester_manette() -> void:
	_egal("DualSense", Manette.style_du_nom("PS5 Controller"), "playstation")
	_egal("Pro Controller", Manette.style_du_nom("Nintendo Switch Pro Controller"), "nintendo")
	_egal("Xbox par défaut", Manette.style_du_nom("Xbox Series X Controller"), "xbox")
	var chemin: String = ProjectSettings.globalize_path("res://tests/tmp_manette.ini")
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	f.store_string("[Hotkeys]\r\nPause = SDL-0/Back\r\n\r\n[Pad1]\r\nCross = SDL-0/FaceSouth\r\nUp = SDL-0/DPadUp & SDL-0/+LeftY\r\n")
	f.close()
	_vrai("section réécrite", Manette.reecrire_section(chemin, "Pad1", "SDL-[0-9]+/", "SDL-2/"))
	var texte: String = FileAccess.get_file_as_string(chemin)
	_vrai("joueur 1 sur la manette 3", texte.contains("Cross = SDL-2/FaceSouth") and texte.contains("SDL-2/DPadUp & SDL-2/+LeftY"))
	_vrai("autres sections intactes", texte.contains("Pause = SDL-0/Back") and texte.contains("\r\n"))
	DirAccess.remove_absolute(chemin)


# Collections intelligentes : règles combinées.
func _tester_collections_intelligentes() -> void:
	var f: Dictionary = {"id": "megadrive/Sonic 2.md", "genre": "Plates-formes", "joueurs": "1-2", "annee": 1992, "statut": "en-cours", "temps_jeu_s": 40000, "favori": false}
	_vrai("tout correspond", Bibliotheque.correspond(f, {"joueurs_min": 2, "annee_min": 1990, "annee_max": 1999, "genre": "plates", "consoles": ["megadrive"], "temps_min_h": 10, "jamais_termine": true}))
	_vrai("4 joueurs refusé", not Bibliotheque.correspond(f, {"joueurs_min": 4}))
	_vrai("autre console refusée", not Bibliotheque.correspond(f, {"consoles": ["snes"]}))
	_vrai("année inconnue refusée", not Bibliotheque.correspond({"id": "snes/x", "annee": null}, {"annee_min": 1990}))
	_vrai("terminé refusé", not Bibliotheque.correspond({"id": "snes/x", "statut": "termine"}, {"jamais_termine": true}))


# Statistiques : semaines, séries et bilan de l'année.
func _tester_statistiques() -> void:
	# 9 décembre 2026 : un mercredi.
	var sessions: Array = [
		{"jeu": "ps2/a.iso", "date": "2026-12-07T20:00:00", "duree_s": 3600},
		{"jeu": "ps2/a.iso", "date": "2026-12-08T20:00:00", "duree_s": 1800},
		{"jeu": "snes/b.sfc", "date": "2026-12-09T10:00:00", "duree_s": 600},
		{"jeu": "snes/b.sfc", "date": "2026-12-01T10:00:00", "duree_s": 1200},
		{"jeu": "snes/b.sfc", "date": "2025-06-01T10:00:00", "duree_s": 999},
	]
	var fiches: Array = [{"id": "ps2/a.iso", "temps_jeu_s": 5400}, {"id": "snes/b.sfc", "temps_jeu_s": 2799}, {"id": "snes/c.sfc", "temps_jeu_s": 0}]
	var s: Dictionary = Statistiques.calculer(sessions, fiches, "2026-12-09T22:00:00")
	_egal("cette semaine (lundi 7)", s["cette_semaine_s"], 6000)
	_egal("semaine précédente", s["semaines"][Statistiques.SEMAINES - 2], 1200)
	_egal("série en cours", s["serie"], 3)
	_egal("total", s["total_s"], 8199)
	_egal("le plus joué", s["plus_joues"][0][0], "ps2/a.iso")
	_egal("année : sessions", s["annee"]["sessions"], 4)
	_egal("année : mois", s["annee"]["mois"], 12)
	var s2: Dictionary = Statistiques.calculer(sessions, fiches, "2026-12-12T10:00:00")
	_egal("série rompue", s2["serie"], 0)


# Contrôle : doublons regroupés, meilleure région gardée, fichiers abîmés repérés.
func _tester_controle() -> void:
	_egal("clé sans étiquettes", ControleCollection.cle_jeu("Sonic the Hedgehog (USA, Europe) [!].md"), "sonic the hedgehog")
	var fiches: Array = []
	for nom: String in ["Sonic (USA).md", "Sonic (Europe).md", "Sonic (Japan) (Beta).md", "Columns (World).md"]:
		fiches.append({"id": "megadrive/" + nom, "fichier": nom, "titre": nom.get_basename()})
	var g: Array[Dictionary] = ControleCollection.doublons({"megadrive": fiches})
	_egal("un groupe", g.size(), 1)
	_egal("Europe gardée", g[0]["garder"], "megadrive/Sonic (Europe).md")
	_egal("deux en trop", (g[0]["autres"] as Array).size(), 2)
	var vide: String = ProjectSettings.globalize_path("res://tests/tmp_vide.md")
	FileAccess.open(vide, FileAccess.WRITE).close()
	_vrai("fichier vide repéré", not ControleCollection.probleme(vide, "megadrive").is_empty())
	DirAccess.remove_absolute(vide)
	_vrai("fichier absent repéré", not ControleCollection.probleme("Z:/rien.md", "megadrive").is_empty())


func _tester_controle_editeurs() -> void:
	_vrai("éditeurs différents = jeux différents", ControleCollection.cle_jeu("Spider-Man (USA, Europe) (Acclaim).zip") != ControleCollection.cle_jeu("Spider-Man (World) (Sega).zip"))
	_egal("révision neutre", ControleCollection.cle_jeu("Sonic (Europe) (Rev 1).md"), ControleCollection.cle_jeu("Sonic (USA).md"))


# Recherche : genres bilingues, mots vides, fautes de frappe.
func _tester_recherche_intelligente() -> void:
	var a: Dictionary = AnalyseRoms.fiche_vide("ps2", "Gran Turismo 4 (Europe).iso")
	a["titre"] = "Gran Turismo 4"
	a["genre"] = "Course"
	a["annee"] = 2004
	var b: Dictionary = AnalyseRoms.fiche_vide("snes", "Legend of Zelda, The (Europe).sfc")
	b["titre"] = "The Legend of Zelda : A Link to the Past"
	b["genre"] = "Action-Aventure"
	Bibliotheque.installer({"ps2": [a], "snes": [b]})
	_egal("« jeux de course PS2 »", Bibliotheque.rechercher("jeux de course PS2").size(), 1)
	_egal("genre anglais", Bibliotheque.rechercher("racing").size(), 1)
	_egal("année", Bibliotheque.rechercher("2004").size(), 1)
	_egal("faute de frappe", Bibliotheque.rechercher("zelad").size(), 1)
	_egal("début avec faute", Bibliotheque.rechercher("turimso").size(), 1)
	_egal("rien d'approchant", Bibliotheque.rechercher("metroid").size(), 0)
	_vrai("distance", Bibliotheque.distance("kitten", "sitting") == 3)


# Installation guidée : bon fichier choisi, archive décompressée sur place.
func _tester_installation() -> void:
	var assets: Array = [
		{"name": "pcsx2-v2.4.0-linux-appimage-x64-Qt.AppImage", "browser_download_url": "a", "size": 1},
		{"name": "pcsx2-v2.4.0-windows-x64-Qt.7z", "browser_download_url": "b", "size": 50000000},
		{"name": "pcsx2-v2.4.0-windows-x64-installer.exe", "browser_download_url": "c", "size": 2},
	]
	var choix: Dictionary = Installation.choisir_fichier(assets, "(?i)windows-x64-qt[.]7z$")
	_egal("fichier Windows portable choisi", choix.get("url"), "b")
	_vrai("rien si aucun fichier", Installation.choisir_fichier(assets, "(?i)macos").is_empty())
	_egal("taille lisible", Affichage.taille(50000000), "47,7 Mo")
	var dossier: String = ProjectSettings.globalize_path("res://tests/tmp_installation")
	DirAccess.make_dir_recursive_absolute(dossier)
	var zip := ZIPPacker.new()
	zip.open(dossier.path_join("emu.zip"))
	zip.start_file("Emu/emu.exe")
	zip.write_file("MZ".to_utf8_buffer())
	zip.close_file()
	zip.close()
	_egal("décompression", Installation.decompresser(dossier.path_join("emu.zip"), dossier.path_join("ps2")), "")
	_vrai("exécutable décompressé", FileAccess.file_exists(dossier.path_join("ps2/Emu/emu.exe")))
	for f: String in ["ps2/Emu/emu.exe", "ps2/Emu", "ps2", "emu.zip", ""]:
		DirAccess.remove_absolute(dossier.path_join(f))
	var anciens: PackedStringArray = Config.dossiers_emulateurs
	Config.dossiers_emulateurs = PackedStringArray(["H:/Retro/emulateurs"])
	_egal("dossier cible selon le profil", Installation.dossier_cible("ps2", "pcsx2"), "H:/Retro/emulateurs/ps2")
	Config.dossiers_emulateurs = anciens
