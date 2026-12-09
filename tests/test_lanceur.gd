extends Node
## Test du lanceur (Windows) : cmd.exe sert de faux émulateur. Vérifie une partie
## comptée, la fermeture immédiate, l'émulateur ou le jeu introuvable, et le
## refus d'une seconde partie. Rien n'est écrit sur le disque (mode démo).
# Lancement : Godot --headless --path <projet> res://tests/test_lanceur.tscn

const ID: String = "snes/Super Mario World (Europe).sfc"

var _echecs: int = 0
var _verifications: int = 0
var _messages: PackedStringArray = []
var _terminees: int = 0


func _ready() -> void:
	Config.activer_demo()
	# Filtre d'écran : slang d'abord, glsl sinon, rien si absent.
	var ra: String = ProjectSettings.globalize_path("res://tests/captures/tmp_ra")
	for chemin: String in ["shaders/shaders_glsl/crt/crt-geom.glslp", "shaders/shaders_slang/crt/crt-easymode.slangp"]:
		DirAccess.make_dir_recursive_absolute(ra.path_join(chemin).get_base_dir())
		FileAccess.open(ra.path_join(chemin), FileAccess.WRITE).close()
	_verifier(Lanceur.preset_filtre(ra, "crt").ends_with("crt-easymode.slangp"), "filtre CRT trouvé (slang)")
	_verifier(Lanceur.preset_filtre(ra, "net").is_empty(), "filtre absent : aucun")
	_verifier(Lanceur.est_retroarch("H:/Emus/RetroArch/retroarch.exe") and not Lanceur.est_retroarch("pcsx2-qt.exe"), "RetroArch reconnu")
	# Recherche des émulateurs : premier fichier correspondant, dossiers lourds évités.
	var arbre: String = ProjectSettings.globalize_path("res://tests/captures/tmp_emus")
	for chemin: String in ["Jeux/PCSX2/pcsx2-qt.exe", "Jeux/RetroArch/retroarch.exe", "Jeux/RetroArch/cores/duckstation.exe"]:
		DirAccess.make_dir_recursive_absolute(arbre.path_join(chemin).get_base_dir())
		FileAccess.open(arbre.path_join(chemin), FileAccess.WRITE).close()
	var trouves: Dictionary = {}
	Lanceur._parcourir_disque(arbre, ["pcsx2-qt.exe", "retroarch.exe", "duckstation*.exe"], trouves, 0)
	_verifier(trouves.size() == 2 and String(trouves.get("pcsx2-qt.exe", "")).ends_with("PCSX2/pcsx2-qt.exe"), "émulateurs trouvés, dossier « cores » évité")
	# Installation guidée : jamais dans le dossier d'un autre émulateur.
	var pcsx2: String = arbre.path_join("Jeux/PCSX2")
	_verifier(Installation.racine_installation(PackedStringArray([pcsx2])) == arbre.path_join("Jeux"), "dossier de PCSX2 seul : installation dans son parent")
	_verifier(Installation.racine_installation(PackedStringArray([pcsx2, arbre])) == arbre, "dossier général préféré au dossier de PCSX2")
	# Mises à jour : la version publiée doit dépasser l'exécutable d'au moins un jour.
	var t: int = Time.get_unix_time_from_datetime_string("2026-12-01T00:00:00")
	_verifier(Installation.est_plus_recente("2026-12-05T10:00:00Z", t), "version plus récente détectée")
	_verifier(not Installation.est_plus_recente("2026-12-01T12:00:00Z", t), "même version : pas de mise à jour")
	_verifier(not Installation.est_plus_recente("", t), "date absente : pas de mise à jour")
	Config.dossiers_emulateurs = PackedStringArray([ProjectSettings.globalize_path("res://tests")])
	var rom: String = ProjectSettings.globalize_path("res://tests/roms/snes/Super Mario World (Europe).sfc")
	Bibliotheque.installer({"snes": [{"fichier": "Super Mario World (Europe).sfc", "chemin": rom, "titre": "Super Mario World"}]})
	var cmd: String = OS.get_environment("ComSpec")
	Lanceur.definir_profils({"snes": {"defaut": "long", "profils": {
		"long": {"nom": "Partie de 4 s", "exe": cmd, "args": ["/c", "ping", "-n", "5", "127.0.0.1"]},
		"court": {"nom": "Fermeture immédiate", "exe": cmd, "args": ["/c", "exit"]},
		"absent": {"nom": "Absent", "exe": "{emus}/absent/absent.exe", "args": ["{rom}"]},
		"reprise": {"nom": "Avec reprise", "exe": cmd, "args": ["/c", "ping", "-n", "5", "127.0.0.1"],
			"reprise": {"dossier": ProjectSettings.globalize_path("res://tests/tmp_etats"), "extensions": ["p2s"], "args": ["/c", "ping", "-n", "5", "127.0.0.1", "{etat}"]}},
	}}})
	Lanceur.lancement_echoue.connect(func(_id: String, m: String) -> void: _messages.append(m))
	Lanceur.partie_terminee.connect(func(_id: String, _d: int) -> void: _terminees += 1)

	# Partie normale : durée comptée, session datée, statut « en cours ».
	_verifier(Lanceur.lancer(ID), "la partie démarre")
	_verifier(Lanceur.en_cours() and OS.low_processor_usage_mode, "mode économe pendant la partie")
	_verifier(not Lanceur.lancer(ID), "une seconde partie est refusée")
	await _attendre_fin()
	var fiche: Dictionary = Bibliotheque.jeu(ID)
	_verifier(_terminees == 1, "fin de partie signalée")
	_verifier(int(fiche["temps_jeu_s"]) >= 3, "temps de jeu compté (%d s)" % fiche["temps_jeu_s"])
	_verifier(fiche["derniere_session"] != null, "dernière session datée")
	_verifier(fiche["statut"] == "en-cours", "statut passé à « en cours »")
	_verifier(Bibliotheque.recents(5).size() == 1, "le jeu apparaît dans les récents")
	_verifier(not OS.low_processor_usage_mode, "rendu normal après la partie")

	# Fermeture en moins de 3 s : erreur claire, pas de temps compté.
	var temps_avant: int = int(fiche["temps_jeu_s"])
	Bibliotheque.definir_coeur(ID, "court")
	_verifier(Lanceur.lancer(ID), "l'émulateur « court » démarre")
	await _attendre_fin()
	_verifier(_dernier_message().contains("aussitôt"), "fermeture immédiate signalée")
	_verifier(int(fiche["temps_jeu_s"]) == temps_avant, "aucun temps compté pour un échec")

	# Reprise : l'état écrit pendant la partie est noté, puis rechargé.
	var etats: String = ProjectSettings.globalize_path("res://tests/tmp_etats")
	DirAccess.make_dir_recursive_absolute(etats)
	Bibliotheque.definir_coeur(ID, "reprise")
	_verifier(Lanceur.lancer(ID), "partie avec reprise démarrée")
	var etat: String = etats.path_join("SLES-123 (ABCD).resume.p2s")
	var f := FileAccess.open(etat, FileAccess.WRITE)
	f.store_string("état")
	f.close()
	await _attendre_fin()
	_verifier(Lanceur.etat_reprise(fiche) == etat, "état de fin de partie noté")
	_verifier(Lanceur.lancer(ID, true) and Lanceur.get("_commande").contains("resume.p2s"), "reprise lancée sur cet état")
	Lanceur.forcer_arret()
	await _attendre_fin()
	DirAccess.remove_absolute(etat)
	DirAccess.remove_absolute(etats)

	# Émulateur absent, dossier des émulateurs non choisi, jeu disparu.
	Bibliotheque.definir_coeur(ID, "absent")
	_verifier(not Lanceur.lancer(ID) and _dernier_message().contains("introuvable"), "émulateur introuvable signalé")
	Config.dossiers_emulateurs = PackedStringArray()
	_verifier(not Lanceur.lancer(ID) and _dernier_message().contains("Paramètres"), "dossier des émulateurs demandé")
	Bibliotheque.definir_coeur(ID, "long")
	fiche["chemin"] = "Z:/nulle/part.sfc"
	_verifier(not Lanceur.lancer(ID) and _dernier_message().contains("Fichier du jeu introuvable"), "jeu introuvable signalé")

	# Choix du cœur : un profil disparu revient au défaut de la console.
	fiche["coeur"] = "disparu"
	_verifier(Lanceur.profil_du_jeu(fiche) == "long", "profil inconnu remplacé par le défaut")

	# Lien SAF (Android) : forme acceptée par Eden, vérifiée sur un S26 Ultra.
	_verifier(Lanceur.lien_saf("/storage/emulated/0/Emulateur/Switch/Roms/Pokemon Brilliant Diamond.nsp") == \
		"content://com.android.externalstorage.documents/tree/primary%3AEmulateur%2FSwitch%2FRoms/document/primary%3AEmulateur%2FSwitch%2FRoms%2FPokemon%20Brilliant%20Diamond.nsp",
		"lien SAF du stockage interne")
	_verifier(Lanceur.lien_saf("/storage/1234-ABCD/Roms/jeu.nsp") == \
		"content://com.android.externalstorage.documents/tree/1234-ABCD%3ARoms/document/1234-ABCD%3ARoms%2Fjeu.nsp",
		"lien SAF d'une carte SD")
	_verifier(Lanceur.lien_saf("H:/Emulateurs/Roms/jeu.nsp").is_empty(), "pas de lien SAF hors d'Android")

	print("--- %d vérifications, %d échec(s)" % [_verifications, _echecs])
	get_tree().quit(1 if _echecs > 0 else 0)


func _attendre_fin() -> void:
	var limite: int = Time.get_ticks_msec() + 15000
	while Lanceur.en_cours() and Time.get_ticks_msec() < limite:
		await get_tree().create_timer(0.2).timeout


func _dernier_message() -> String:
	return _messages[-1] if not _messages.is_empty() else ""


func _verifier(condition: bool, libelle: String) -> void:
	_verifications += 1
	if condition:
		print("ok     " + libelle)
	else:
		_echecs += 1
		print("ÉCHEC  " + libelle + (" — " + _dernier_message() if not _messages.is_empty() else ""))
