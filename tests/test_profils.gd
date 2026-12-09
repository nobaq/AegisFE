extends Node
## Test de V7 : deux profils ont chacun leurs favoris et leur temps de jeu, sans se mélanger.
# Travaille dans un dossier de données temporaire (tests/tmp_profils), vidé à la fin.
# Lancement : Godot --headless --path <projet> res://tests/test_profils.tscn

const DOSSIER_TEST: String = "res://tests/tmp_profils"

var _echecs: int = 0
var _verifs: int = 0


func _ready() -> void:
	var dossier: String = ProjectSettings.globalize_path(DOSSIER_TEST)
	_vider(dossier)
	DirAccess.make_dir_recursive_absolute(dossier)
	Journal.definir_fichier("")
	Config.mode_demo = false
	Config.dossier_donnees = dossier

	# Fiches d'avant les profils : le premier profil reprend favori et temps de jeu.
	var a: Dictionary = AnalyseRoms.fiche_vide("snes", "Chrono Trigger.sfc")
	a["titre"] = "Chrono Trigger"
	a["favori"] = true
	a["temps_jeu_s"] = 100
	a["statut"] = "en-cours"
	a["derniere_session"] = "2026-12-01T10:00:00"
	var b: Dictionary = AnalyseRoms.fiche_vide("snes", "Super Metroid.sfc")
	b["titre"] = "Super Metroid"
	Bibliotheque.installer({"snes": [a, b]})
	var id_a: String = "snes/Chrono Trigger.sfc"
	var id_b: String = "snes/Super Metroid.sfc"

	_egal("un profil créé au premier lancement", Profils.nombre(), 1)
	var premier: String = Profils.id_actif()
	_egal("données reprises : favori", Bibliotheque.jeu(id_a)["favori"], true)
	_egal("données reprises : temps", Bibliotheque.jeu(id_a)["temps_jeu_s"], 100)
	_vrai("pas d'écran de choix avec un seul profil", not Profils.doit_choisir())

	var lea: String = Profils.creer("  Léa  ")
	_egal("nom nettoyé", Profils.obtenir(lea)["nom"], "Léa")
	_vrai("écran de choix avec deux profils", Profils.doit_choisir())
	Profils.choisir(lea)
	_vrai("profil choisi : plus d'écran de choix", not Profils.doit_choisir())
	_egal("Léa ne voit pas le favori du premier profil", Bibliotheque.jeu(id_a)["favori"], false)
	_egal("Léa ne voit pas son temps de jeu", Bibliotheque.jeu(id_a)["temps_jeu_s"], 0)
	_egal("Léa : aucun récent", Bibliotheque.recents().size(), 0)

	Bibliotheque.basculer_favori(id_b)
	Bibliotheque.enregistrer_session(id_b, 60)
	_egal("Léa : un favori", Bibliotheque.compter_favoris(), 1)
	_egal("Léa : temps total", Bibliotheque.temps_total(), 60)
	_egal("Léa : Super Metroid en cours", Bibliotheque.jeu(id_b)["statut"], "en-cours")

	Profils.choisir(premier)
	_egal("premier profil : favori retrouvé", Bibliotheque.jeu(id_a)["favori"], true)
	_egal("premier profil : pas le favori de Léa", Bibliotheque.jeu(id_b)["favori"], false)
	_egal("premier profil : temps total", Bibliotheque.temps_total(), 100)
	_egal("premier profil : Super Metroid jamais lancé", Bibliotheque.jeu(id_b)["statut"], "jamais")

	# Les fiches communes ne gardent aucun champ de profil.
	Bibliotheque.definir_coeur(id_a, "")
	var disque: Variant = Fichiers.lire_json(Config.chemin_donnees("jeux/snes.json"))
	_vrai("fiches communes sans champ de profil", disque is Array and not (disque[0] as Dictionary).has("favori") and not (disque[0] as Dictionary).has("temps_jeu_s"))

	# Tout est relu depuis le disque.
	Profils.renommer(lea, "Léa B.")
	Profils.definir_couleur(lea, Profils.COULEURS[4])
	Profils._dossier_charge = ""
	Profils.choisir(lea)
	_egal("relecture : nom", Profils.obtenir(lea)["nom"], "Léa B.")
	_egal("relecture : couleur", Profils.obtenir(lea)["couleur"], Profils.COULEURS[4])
	_egal("relecture : temps de Léa", Bibliotheque.jeu(id_b)["temps_jeu_s"], 60)
	_egal("relecture : profil actif mémorisé", Profils.id_actif(), lea)
	_egal("initiale", Profils.initiale("léa"), "L")

	# Succès RetroAchievements : le premier profil oui, les suivants non par défaut.
	_vrai("succès pour le premier profil", Profils.succes(premier))
	_vrai("pas de succès pour Léa par défaut", not Profils.succes(lea))
	var ini: String = dossier.path_join("emu/inis/PCSX2.ini")
	DirAccess.make_dir_recursive_absolute(ini.get_base_dir())
	var f := FileAccess.open(ini, FileAccess.WRITE)
	f.store_string("[UI]\r\nEnabled = true\r\n\r\n[Achievements]\r\nEnabled = true\r\nUsername = moi\r\n")
	f.close()
	var regle: Dictionary = {"succes": {"ini": "{exe_dossier}/inis/PCSX2.ini", "section": "Achievements", "cle": "Enabled", "sans": "false"}}
	var exe: String = dossier.path_join("emu/pcsx2-qt.exe")
	Profils.choisir(premier)
	Lanceur._couper_succes(regle, exe)
	_egal("profil avec succès : réglage intact", Fichiers.lire_ini(ini, "Achievements", "Enabled"), "true")
	Profils.choisir(lea)
	Lanceur._couper_succes(regle, exe)
	_egal("profil sans succès : coupés pendant la partie", Fichiers.lire_ini(ini, "Achievements", "Enabled"), "false")
	_egal("autre section intacte", Fichiers.lire_ini(ini, "UI", "Enabled"), "true")
	_vrai("remise notée sur disque", FileAccess.file_exists(Config.chemin_donnees(Lanceur.FICHIER_A_RESTAURER)))
	# Arrêt brutal simulé : la remise se fait depuis le fichier noté.
	Lanceur._a_restaurer.clear()
	Lanceur._restaurer_reglages()
	_egal("succès remis après la partie", Fichiers.lire_ini(ini, "Achievements", "Enabled"), "true")
	_vrai("fichier .ini intact", FileAccess.get_file_as_string(ini) == "[UI]\r\nEnabled = true\r\n\r\n[Achievements]\r\nEnabled = true\r\nUsername = moi\r\n")
	_vrai("plus rien à remettre", not FileAccess.file_exists(Config.chemin_donnees(Lanceur.FICHIER_A_RESTAURER)))
	# Sauvegardes : le profil principal garde les dossiers d'origine, Léa a les siens.
	var f2 := FileAccess.open(ini, FileAccess.WRITE)
	f2.store_string("[Folders]\nMemoryCards = memcards\n")
	f2.close()
	var regle_sauv: Dictionary = {"sauvegardes": [{"ini": "{exe_dossier}/inis/PCSX2.ini", "section": "Folders", "cle": "MemoryCards", "valeur": "memcards/{profil}", "dossier": "{exe_dossier}/memcards/{profil}"}]}
	_vrai("premier profil = principal", Profils.est_principal(premier) and not Profils.est_principal(lea))
	Profils.choisir(premier)
	Lanceur._separer_sauvegardes(regle_sauv, exe)
	_egal("principal : cartes mémoire d'origine", Fichiers.lire_ini(ini, "Folders", "MemoryCards"), "memcards")
	Profils.choisir(lea)
	Lanceur._separer_sauvegardes(regle_sauv, exe)
	_egal("Léa : ses propres cartes mémoire", Fichiers.lire_ini(ini, "Folders", "MemoryCards"), "memcards/" + lea)
	_vrai("dossier de Léa créé", DirAccess.dir_exists_absolute(dossier.path_join("emu/memcards/" + lea)))
	Lanceur._restaurer_reglages()
	_egal("cartes mémoire remises après la partie", Fichiers.lire_ini(ini, "Folders", "MemoryCards"), "memcards")

	Profils.definir_succes(lea, true)
	_vrai("succès accordés à Léa", Profils.succes(lea))

	_vrai("suppression de Léa", Profils.supprimer(lea))
	_egal("retour au premier profil", Profils.id_actif(), premier)
	_egal("ses données sont de retour", Bibliotheque.jeu(id_a)["favori"], true)
	_vrai("le dernier profil ne se supprime pas", not Profils.supprimer(premier))

	# Avatar : l'image est copiée dans les données et recadrée en carré.
	var source: String = dossier.path_join("photo.png")
	Image.create(300, 200, false, Image.FORMAT_RGB8).save_png(source)
	_egal("image d'avatar acceptée", Profils.definir_image(premier, source), "")
	var avatar: Texture2D = Profils.image(premier)
	_vrai("avatar carré", avatar != null and avatar.get_width() == avatar.get_height())
	Profils.retirer_image(premier)
	_vrai("image retirée", Profils.image(premier) == null)

	_tester_synchro(dossier, id_a)
	_tester_synchro_complete()
	_tester_copies_sauvegardes(dossier)
	_tester_defis()
	_tester_coop()
	_tester_entretien()
	_tester_importation(dossier)
	_tester_ambiance(dossier)
	_tester_trophees_ps3()
	_vider(dossier)
	print("--- %d vérifications, %d échec(s)" % [_verifs, _echecs])
	get_tree().quit(1 if _echecs > 0 else 0)


# Dossier temporaire du test uniquement (sous tests/), jamais ailleurs.
func _vider(dossier: String) -> void:
	if not dossier.ends_with("tests/tmp_profils") or not DirAccess.dir_exists_absolute(dossier):
		return
	for sous: String in DirAccess.get_directories_at(dossier):
		_vider_sous(dossier.path_join(sous))
	for nom: String in DirAccess.get_files_at(dossier):
		DirAccess.remove_absolute(dossier.path_join(nom))
	DirAccess.remove_absolute(dossier)


func _vider_sous(chemin: String) -> void:
	for sous: String in DirAccess.get_directories_at(chemin):
		_vider_sous(chemin.path_join(sous))
	for nom: String in DirAccess.get_files_at(chemin):
		DirAccess.remove_absolute(chemin.path_join(nom))
	DirAccess.remove_absolute(chemin)


func _egal(libelle: String, obtenu: Variant, attendu: Variant) -> void:
	_verifs += 1
	if obtenu == attendu:
		print("ok     %s" % libelle)
	else:
		_echecs += 1
		print("ÉCHEC  %s : obtenu %s, attendu %s" % [libelle, obtenu, attendu])


func _vrai(libelle: String, condition: bool) -> void:
	_egal(libelle, condition, true)


# Synchronisation par dossier partagé : un autre appareil apporte un profil et du temps de jeu.
func _tester_synchro(dossier: String, id_jeu: String) -> void:
	var partage: String = dossier.path_join("partage/AegisFE")
	DirAccess.make_dir_recursive_absolute(partage)
	Config.dossier_synchro = dossier.path_join("partage")
	var principal: String = Profils.profils()[0]["id"]
	Profils.choisir(principal)
	var avant: int = int(Bibliotheque.jeu(id_jeu)["temps_jeu_s"])
	var nom_principal: String = String(Profils.profils()[0]["nom"]).to_lower()
	Fichiers.ecrire_json(partage.path_join("android-test.json"), {"version": 1, "appareil": "android-test", "profils": {
		nom_principal: {"nom": Profils.profils()[0]["nom"], "jeux": {id_jeu: {"temps": 60, "favori": true, "statut": "en-cours", "maj": 1}}},
		"invité": {"nom": "Invité", "couleur": "#3DBDAE", "jeux": {id_jeu: {"temps": 30}}},
	}})
	var nombre: int = Profils.nombre()
	Synchro.synchroniser()
	_egal("synchro : profil apporté créé", Profils.nombre(), nombre + 1)
	_egal("synchro : temps de l'autre appareil ajouté", int(Bibliotheque.jeu(id_jeu)["temps_jeu_s"]), avant + 60)
	_vrai("synchro : fichier de cet appareil déposé", FileAccess.file_exists(partage.path_join(Config.identifiant_appareil() + ".json")))
	Synchro.synchroniser()
	_egal("synchro : rien ne double", int(Bibliotheque.jeu(id_jeu)["temps_jeu_s"]), avant + 60)
	var invite: String = Profils.id_par_nom("Invité")
	_egal("synchro : temps du profil apporté", int(Profils.donnees_de(invite)[id_jeu]["temps_jeu_s"]), 30)
	Config.dossier_synchro = ""


# Thème de console de l'utilisateur : couleur, musique lue en boucle.
func _tester_ambiance(dossier: String) -> void:
	var theme: String = dossier.path_join("themes_consoles/snes")
	DirAccess.make_dir_recursive_absolute(theme)
	var son := AudioStreamWAV.new()
	son.format = AudioStreamWAV.FORMAT_16_BITS
	son.mix_rate = 8000
	var donnees := PackedByteArray()
	donnees.resize(1600)
	son.data = donnees
	son.save_to_wav(theme.path_join("theme.wav"))
	Fichiers.ecrire_json(theme.path_join("theme.json"), {"couleur": "#112233", "musique": "theme.wav", "volume": 0.5, "fond": "../../secret.png"})
	var a: Dictionary = Ambiance.pour_console("snes")
	_egal("thème : couleur", (a["couleur"] as Color).to_html(false), "112233")
	_vrai("thème : musique trouvée", String(a["musique"]).ends_with("theme.wav"))
	_egal("thème : chemin hors du dossier refusé", a["fond"], "")
	var flux: AudioStream = Ambiance.charger_musique(a["musique"])
	_vrai("thème : musique lisible en boucle", flux is AudioStreamWAV and (flux as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD)
	_egal("console sans thème : sa couleur", (Ambiance.pour_console("psx")["couleur"] as Color), Plateformes.couleur("psx"))


# Trophées PS3 : TROPUSR.DAT minimal (2 trophées, le n° 1 gagné).
func _tester_trophees_ps3() -> void:
	var d := PackedByteArray()
	d.resize(48 + 32 + 2 * 0x70)
	_be32(d, 0, 0x818F54AD)
	_be32(d, 8, 1)
	_be32(d, 48, 6)
	_be32(d, 52, 0x60)
	_be32(d, 60, 2)
	_be32(d, 68, 80)
	for i: int in 2:
		var o: int = 80 + i * 0x70
		_be32(d, o, 6)
		_be32(d, o + 0x10, i)
		_be32(d, o + 0x14, 1 if i == 1 else 0)
	# 1er janvier 2026 en « ticks » PS3 (microsecondes depuis l'an 1).
	var tick: int = (1767225600 + TropheesPs3.DECALAGE_UNIX_S) * 1000000
	_be32(d, 80 + 0x70 + 0x20, tick >> 32)
	_be32(d, 80 + 0x70 + 0x24, tick & 0xFFFFFFFF)
	var etats: Dictionary = TropheesPs3.lire_etats(d)
	_vrai("trophée 0 pas gagné", not etats[0]["obtenu"])
	_vrai("trophée 1 gagné", etats[1]["obtenu"])
	_egal("date du trophée", etats[1]["date"], "2026-01-01 00:00:00")


func _be32(d: PackedByteArray, o: int, v: int) -> void:
	d[o] = (v >> 24) & 0xFF
	d[o + 1] = (v >> 16) & 0xFF
	d[o + 2] = (v >> 8) & 0xFF
	d[o + 3] = v & 0xFF


# Synchro : la note la plus récente l'emporte ; sessions des autres reprises une fois.
func _tester_synchro_complete() -> void:
	var r: Dictionary = Synchro.fusionner({"j": {"note": 3, "maj": 10}}, {}, {"tel": {"j": {"note": 5, "avis": "Génial", "maj": 20}}})
	_egal("note la plus récente", int(r["donnees"]["j"].get("note", 0)), 5)
	_egal("avis repris", String(r["donnees"]["j"].get("avis", "")), "Génial")
	var ici: Array = [{"jeu": "a", "date": "2026-12-01T10:00:00", "duree_s": 60}]
	var la: Dictionary = {"tel": [{"jeu": "b", "date": "2026-12-02T10:00:00", "duree_s": 30}]}
	var s: Dictionary = Synchro.fusionner_sessions(ici, la)
	_egal("sessions fusionnées", s["liste"].size(), 2)
	_egal("seules les nôtres partent", s["export"].size(), 1)
	var encore: Dictionary = Synchro.fusionner_sessions(s["liste"], la)
	_egal("pas de doublon au second passage", encore["liste"].size(), 2)
	_egal("les reprises ne repartent pas", encore["export"].size(), 1)


# Copie des sauvegardes : une archive, pas de doublon si rien n'a changé.
func _tester_copies_sauvegardes(dossier: String) -> void:
	var source: String = dossier.path_join("emu_saves/memcards")
	DirAccess.make_dir_recursive_absolute(source)
	var f := FileAccess.open(source.path_join("Mcd001.ps2"), FileAccess.WRITE)
	f.store_string("carte")
	f.close()
	var cible: String = dossier.path_join("copies")
	_vrai("copie faite", CopiesSauvegardes.copier(PackedStringArray([source]), cible, "2026-12-09T10-00-00").begins_with("copiées"))
	_egal("rien de neuf : pas de copie", CopiesSauvegardes.copier(PackedStringArray([source]), cible, "2026-12-09T11-00-00"), "")
	var zip := ZIPReader.new()
	zip.open(cible.path_join("2026-12-09T10-00-00.zip"))
	_vrai("carte mémoire dans l'archive", zip.get_files().has("memcards/Mcd001.ps2"))
	zip.close()


# Défis : le meilleur record reste, le classement suit le type (score / temps).
func _tester_defis() -> void:
	_egal("lecture d'un temps", Defis.lire("temps", "1:02:03"), 3723)
	_egal("lecture d'un score", Defis.lire("score", "12 450"), 12450)
	_egal("score formaté", Defis.formater("score", 1234567), "1 234 567")
	_egal("temps formaté", Defis.formater("temps", 187), "3:07")
	_vrai("premier record", Defis.noter("snes/x", "a", 100))
	_vrai("score moins bon refusé", not Defis.noter("snes/x", "a", 50))
	Defis.noter("snes/x", "b", 300)
	_egal("le plus haut score en tête", String(Defis.classement("snes/x")[0]["profil"]), "b")
	Defis.definir_type("snes/x", "temps")
	_egal("changer de type efface", Defis.classement("snes/x").size(), 0)
	Defis.noter("snes/x", "a", 200)
	Defis.noter("snes/x", "b", 90)
	_vrai("temps plus long refusé", not Defis.noter("snes/x", "b", 120))
	_egal("le plus court temps en tête", String(Defis.classement("snes/x")[0]["profil"]), "b")


# Coop à deux : deviné par le genre et le nombre de joueurs, ou choisi.
func _tester_coop() -> void:
	_egal("joueurs 1-4", Coop.joueurs_max("1-4"), 4)
	_egal("joueurs 8+", Coop.joueurs_max("8+"), 8)
	_egal("joueurs vide", Coop.joueurs_max(""), 1)
	_egal("beat'em all à 2 : probable", Coop.etat({"joueurs": "1-2", "genre": "Beat'em All"}), Coop.PROBABLE)
	_egal("sport à 2 : pas de coop", Coop.etat({"joueurs": "1-2", "genre": "Sport"}), Coop.NON)
	_egal("seul : pas de coop", Coop.etat({"joueurs": "1", "genre": "Action"}), Coop.NON)
	_egal("choix « oui » l'emporte", Coop.etat({"joueurs": "1", "genre": "Sport", "coop": true}), Coop.CONFIRMEE)
	_egal("choix « non » l'emporte", Coop.etat({"joueurs": "1-2", "genre": "Action", "coop": false}), Coop.NON)
	_egal("décennie 1994", load("res://scenes/liste_jeux.gd").decennie(1994), "1990s")
	_egal("décennie inconnue", load("res://scenes/liste_jeux.gd").decennie(null), "")


# Entretien : orphelins prudents, rapport sans secrets.
func _tester_entretien() -> void:
	var refs: Dictionary = {"medias/snes/videos/a.ogv": true, "remplace:medias/snes/videos/a": true, "jeu:snes/a": true, "jeu:snes/b": true}
	_vrai("utilisé : gardé", not Entretien._orphelin("medias/snes/videos/a.ogv", "snes", refs))
	_vrai("version remplacée : orphelin", Entretien._orphelin("medias/snes/videos/a.mp4", "snes", refs))
	_vrai("jeu présent, média non noté : gardé", not Entretien._orphelin("medias/snes/captures/b.png", "snes", refs))
	_vrai("jeu disparu : orphelin", Entretien._orphelin("medias/snes/captures/c.png", "snes", refs))
	var conf: Dictionary = Entretien.nettoyer({"screenscraper": {"identifiant": "moi", "mot_de_passe": "x"}, "retroachievements": {"cle": "k"}, "theme": "musee"})
	_egal("mot de passe masqué", conf["screenscraper"]["mot_de_passe"], "(masqué)")
	_egal("clé RA masquée", conf["retroachievements"]["cle"], "(masqué)")
	_egal("réglage ordinaire gardé", conf["theme"], "musee")
	var j: String = Entretien.masquer("GET https://api.screenscraper.fr/x?devpassword=abc&sspassword=def&ssid=moi&romnom=Mario https://retroachievements.org/API/x.php?z=moi&y=CLE&g=1")
	_vrai("journal sans secrets", not j.contains("abc") and not j.contains("def") and not j.contains("CLE") and not j.contains("=moi"))
	_vrai("journal lisible", j.contains("romnom=Mario") and j.contains("g=1"))


func _ecrire(chemin: String, texte: String) -> void:
	DirAccess.make_dir_recursive_absolute(chemin.get_base_dir())
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	f.store_string(texte)
	f.close()


# Import d'un autre frontend : Batocera (gamelist.xml), ES-DE, LaunchBox.
func _tester_importation(dossier: String) -> void:
	var index: Dictionary = {"chrono trigger": ["snes/Chrono Trigger.sfc"], "super metroid": ["snes/Super Metroid.sfc"]}
	var image := Image.create_empty(40, 60, false, Image.FORMAT_RGB8)
	# Batocera : roms/snes/gamelist.xml, chemins « ./ ».
	var bato: String = dossier.path_join("bato/roms")
	_ecrire(bato.path_join("snes/gamelist.xml"), "<?xml version=\"1.0\"?><gameList><game><path>./Chrono Trigger.sfc</path><name>Chrono Trigger</name><desc>Un voyage dans le temps.</desc><releasedate>19950311T000000</releasedate><genre>RPG</genre><players>1</players><thumbnail>./images/Chrono Trigger-thumb.png</thumbnail></game><game><path>./Inconnu.sfc</path><name>Inconnu</name></game></gameList>")
	DirAccess.make_dir_recursive_absolute(bato.path_join("snes/images"))
	image.save_png(bato.path_join("snes/images/Chrono Trigger-thumb.png"))
	_egal("Batocera reconnu", Importation.detecter(bato), "gamelist")
	var lu: Array = Importation.lire(bato, index)
	_egal("Batocera : seul le jeu présent", lu.size(), 1)
	_egal("Batocera : résumé", String(lu[0]["infos"].get("resume", "")), "Un voyage dans le temps.")
	_egal("Batocera : année", int(lu[0]["infos"].get("annee", 0)), 1995)
	_vrai("Batocera : jaquette trouvée", lu[0]["medias"].has("jaquette"))
	# ES-DE : gamelists/<système>/ et downloaded_media/<système>/covers.
	var esde: String = dossier.path_join("ES-DE")
	_ecrire(esde.path_join("gamelists/snes/gamelist.xml"), "<gameList><game><path>./Super Metroid.sfc</path><name>Super Metroid</name><developer>Nintendo</developer></game></gameList>")
	DirAccess.make_dir_recursive_absolute(esde.path_join("downloaded_media/snes/covers"))
	image.save_png(esde.path_join("downloaded_media/snes/covers/Super Metroid.png"))
	_egal("ES-DE reconnu", Importation.detecter(esde), "esde")
	lu = Importation.lire(esde, index)
	_vrai("ES-DE : studio et jaquette", lu.size() == 1 and lu[0]["infos"].get("studio") == "Nintendo" and lu[0]["medias"].has("jaquette"))
	# LaunchBox : Data/Platforms/<plateforme>.xml et Images/<plateforme>/Box - Front.
	var lb: String = dossier.path_join("LaunchBox")
	_ecrire(lb.path_join("Data/Platforms/Super Nintendo Entertainment System.xml"), "<LaunchBox><Game><Title>Super Metroid</Title><ApplicationPath>D:\\Roms\\snes\\Super Metroid.sfc</ApplicationPath><MaxPlayers>1</MaxPlayers><Genre>Action; Platform</Genre></Game></LaunchBox>")
	DirAccess.make_dir_recursive_absolute(lb.path_join("Images/Super Nintendo Entertainment System/Box - Front/Europe"))
	image.save_png(lb.path_join("Images/Super Nintendo Entertainment System/Box - Front/Europe/Super Metroid-01.png"))
	_egal("LaunchBox reconnu", Importation.detecter(lb), "launchbox")
	lu = Importation.lire(lb, index)
	_vrai("LaunchBox : jeu, genre et jaquette", lu.size() == 1 and lu[0]["infos"].get("genre") == "Action" and lu[0]["medias"].has("jaquette"))
	# Champs vides seulement ; titre gardé si le jeu est reconnu par ScreenScraper.
	var manq: Dictionary = Importation.infos_manquantes({"resume": "Déjà là", "annee": null, "screenscraper_id": 12, "titre": "X"}, {"resume": "Autre", "annee": 1994, "titre": "Y"})
	_vrai("seuls les champs vides", not manq.has("resume") and manq.get("annee") == 1994 and not manq.has("titre"))
	# Copie : jaquette convertie en WebP dans <données>/medias.
	var copies: Dictionary = Importation.copier(lu, {"snes/Super Metroid.sfc": {"console": "snes", "base": "Super Metroid", "medias": {}}}, dossier)
	_vrai("jaquette copiée en WebP", FileAccess.file_exists(dossier.path_join("medias/snes/jaquettes/Super Metroid.webp")) and copies.has("snes/Super Metroid.sfc"))
