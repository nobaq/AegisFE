extends Node
## Lance un jeu avec son émulateur, suit le processus, mesure la session.
# Les commandes ne sont jamais dans le code : elles viennent de
# res://data/emulateurs_<systeme>.json, complété ou remplacé console par
# console par <données>/emulateurs_<systeme>.json si l'utilisateur en crée un.
# Variables remplacées : {emus}, {bios}, {rom}, {rom_dossier}, et {paquet}
# pour les profils Android, qui lancent l'émulateur par un intent.

signal partie_lancee(id: String)
signal partie_terminee(id: String, duree_s: int)
signal lancement_echoue(id: String, message: String)

## En dessous, on considère que l'émulateur a échoué au démarrage.
const DUREE_MIN_S: float = 3.0

var _consoles: Dictionary = {}
var _pid: int = -1
var _id: String = ""
var _debut_ms: int = 0
var _commande: String = ""
var _minuteur: Timer
# Android : pas de processus à suivre ; la partie dure tant qu'AegisFE est
# en arrière-plan, et se termine quand il revient au premier plan.
var _intent_actif: bool = false
var _intent_en_pause: bool = false
var _copie_en_cours: bool = false


func _ready() -> void:
	_minuteur = Timer.new()
	_minuteur.wait_time = 1.0
	_minuteur.timeout.connect(_verifier)
	add_child(_minuteur)
	charger()
	# AegisFE a pu être fermé pendant une partie : les réglages coupés sont remis.
	_restaurer_reglages.call_deferred()


# --- Succès RetroAchievements par profil ---
# Le compte est celui enregistré dans l'émulateur. Pour un profil sans succès,
# le réglage décrit par « succes » dans data/emulateurs_<systeme>.json est
# coupé le temps de la partie, puis remis tel quel (même après un arrêt brutal).

const FICHIER_A_RESTAURER: String = "reglages_a_restaurer.json"

## Réglages modifiés pour la partie en cours : [{chemin, section, cle, valeur}].
var _a_restaurer: Array = []


func _couper_succes(p: Dictionary, exe: String) -> void:
	var regle: Variant = p.get("succes")
	if not regle is Dictionary or Profils.succes_actifs():
		return
	if _modifier_temporairement(_chemin_regle(regle, exe), String(regle.get("section", "")), String(regle.get("cle", "")), String(regle.get("sans", "false"))):
		Journal.info("Succès coupés pour le profil %s" % Profils.actif().get("nom", ""))


# --- Sauvegardes par profil ---
# Chaque profil a ses propres cartes mémoire et sauvegardes : les réglages
# décrits par « sauvegardes » (dossiers de l'émulateur) pointent le temps de la
# partie vers un sous-dossier du profil, puis sont remis. Le profil principal
# (le premier) garde les dossiers d'origine, donc les sauvegardes d'avant V7.

func _separer_sauvegardes(p: Dictionary, exe: String) -> void:
	var regles: Variant = p.get("sauvegardes")
	if not regles is Array or Profils.est_principal(Profils.id_actif()):
		return
	var profil: String = Profils.id_actif()
	for regle: Variant in regles:
		if not regle is Dictionary:
			continue
		var valeur: String = String(regle.get("valeur", "")).replace("{profil}", profil)
		var dossier: String = _chemin_regle({"ini": String(regle.get("dossier", ""))}, exe).replace("{profil}", profil)
		if not dossier.is_empty():
			DirAccess.make_dir_recursive_absolute(dossier)
		_modifier_temporairement(_chemin_regle(regle, exe), String(regle.get("section", "")), String(regle.get("cle", "")), valeur)
	Journal.info("Sauvegardes du profil %s" % Profils.actif().get("nom", ""))


func _chemin_regle(regle: Dictionary, exe: String) -> String:
	return String(regle.get("ini", "")).replace("{exe_dossier}", exe.get_base_dir().replace("\\", "/"))


## Donne « valeur » à un réglage .ini pour la partie ; l'ancienne valeur est
## notée (sur disque aussi) pour être remise à la fin. Vrai si modifié.
func _modifier_temporairement(chemin: String, section: String, cle: String, valeur: String) -> bool:
	var actuelle: Variant = Fichiers.lire_ini(chemin, section, cle)
	if actuelle == null:
		# Émulateur non portable ou jamais configuré : ses réglages sont ailleurs.
		Journal.avertissement("Réglage %s/%s introuvable dans %s : laissé tel quel" % [section, cle, chemin])
		return false
	if String(actuelle) == valeur:
		return false
	_a_restaurer.append({"chemin": chemin, "section": section, "cle": cle, "valeur": String(actuelle)})
	_noter_a_restaurer()
	return Fichiers.ecrire_ini(chemin, section, cle, valeur)


func _restaurer_reglages() -> void:
	if _a_restaurer.is_empty() and not Config.dossier_donnees.is_empty():
		var lu: Variant = Fichiers.lire_json(Config.chemin_donnees(FICHIER_A_RESTAURER))
		if lu is Array:
			_a_restaurer = lu
	if _a_restaurer.is_empty():
		return
	for r: Variant in _a_restaurer:
		if r is Dictionary and not Fichiers.ecrire_ini(String(r["chemin"]), String(r["section"]), String(r["cle"]), String(r["valeur"])):
			Journal.erreur("Réglage non remis en place : %s/%s dans %s" % [r["section"], r["cle"], r["chemin"]])
	_a_restaurer.clear()
	_noter_a_restaurer()


func _noter_a_restaurer() -> void:
	if Config.dossier_donnees.is_empty() or Config.mode_demo:
		return
	var chemin: String = Config.chemin_donnees(FICHIER_A_RESTAURER)
	if _a_restaurer.is_empty():
		if FileAccess.file_exists(chemin):
			DirAccess.remove_absolute(chemin)
	else:
		Fichiers.ecrire_json(chemin, _a_restaurer)


func systeme() -> String:
	match OS.get_name():
		"Windows":
			return "windows"
		"Android":
			return "android"
		_:
			return "linux"


## Lit les profils du projet puis ceux de l'utilisateur, qui priment.
func charger() -> void:
	_consoles.clear()
	var nom: String = "emulateurs_%s.json" % systeme()
	_fusionner(Fichiers.lire_json("res://data/" + nom))
	if not Config.dossier_donnees.is_empty() and FileAccess.file_exists(Config.chemin_donnees(nom)):
		_fusionner(Fichiers.lire_json(Config.chemin_donnees(nom)))
		Journal.info("Profils d'émulateurs personnels : %s" % Config.chemin_donnees(nom))


## Remplace tous les profils (tests).
func definir_profils(consoles: Dictionary) -> void:
	_consoles = consoles.duplicate(true)


# --- Lecture ---

func profils(console: String) -> PackedStringArray:
	return PackedStringArray(_consoles.get(console, {}).get("profils", {}).keys())


func nom_profil(console: String, profil: String) -> String:
	var p: Dictionary = _consoles.get(console, {}).get("profils", {}).get(profil, {})
	return p.get("nom", profil)


func profil_par_defaut(console: String) -> String:
	var c: Dictionary = _consoles.get(console, {})
	# Le choix fait dans les Paramètres prime sur le défaut du fichier de profils.
	var choisi: String = Config.emulateur_console(console)
	if c.get("profils", {}).has(choisi):
		return choisi
	var defaut: String = c.get("defaut", "")
	if c.get("profils", {}).has(defaut):
		return defaut
	var noms: PackedStringArray = profils(console)
	return noms[0] if not noms.is_empty() else ""


## Profil choisi pour le jeu s'il existe encore, sinon celui de la console.
func profil_du_jeu(fiche: Dictionary) -> String:
	var console: String = Bibliotheque.console_de(fiche.get("id", ""))
	var choisi: Variant = fiche.get("coeur")
	if choisi != null and profils(console).has(String(choisi)):
		return choisi
	return profil_par_defaut(console)


func en_cours() -> bool:
	return _pid > 0 or _intent_actif or _copie_en_cours


func jeu_en_cours() -> String:
	return _id if en_cours() else ""


func duree_en_cours() -> int:
	return floori((Time.get_ticks_msec() - _debut_ms) / 1000.0) if en_cours() else 0


# --- Lancement ---

## Lance le jeu ; renvoie vrai si l'émulateur a démarré. En cas d'échec, le
## message est émis par lancement_echoue et noté au journal.
func lancer(id: String, reprendre: bool = false) -> bool:
	if en_cours():
		return _echec(id, tr("Une partie est déjà en cours."), "")
	var fiche: Dictionary = Bibliotheque.jeu(id)
	if fiche.is_empty():
		return _echec(id, tr("Jeu introuvable dans la bibliothèque."), "")
	var console: String = Bibliotheque.console_de(id)
	var profil: String = profil_du_jeu(fiche)
	if profil.is_empty():
		return _echec(id, tr("Aucun émulateur n'est prévu pour %s. Ajoutez un profil dans data/emulateurs_%s.json.") % [Plateformes.nom(console), systeme()], "")
	var p: Dictionary = _consoles[console]["profils"][profil]

	var rom: String = String(fiche.get("chemin", ""))
	if rom.is_empty() or not (FileAccess.file_exists(rom) or DirAccess.dir_exists_absolute(rom)):
		return _echec(id, tr("Fichier du jeu introuvable : %s. Relancez la recherche des jeux.") % (rom if not rom.is_empty() else fiche["fichier"]), "")

	if p.has("intent"):
		return _lancer_intent(id, fiche, console, profil, p["intent"], rom)

	var exe: String = trouver_executable(console, profil)
	if exe.is_empty():
		if String(p.get("exe", "")).contains("{emus}") and Config.dossiers_emulateurs.is_empty():
			return _echec(id, tr("Indiquez l'exécutable de l'émulateur dans les Paramètres (Émulateurs) ou avec « Choisir l'exécutable… » sur la fiche du jeu."), "")
		return _echec(id, tr("Émulateur introuvable : %s. Indiquez son exécutable dans les Paramètres (Émulateurs) ou avec « Choisir l'exécutable… » sur la fiche du jeu.") % [
			nom_profil(console, profil)], "")
	exe = _natif(exe)
	var args: PackedStringArray = []
	# Reprise : les arguments de « reprise » chargent l'état noté pour ce profil.
	var etat: String = etat_reprise(fiche) if reprendre else ""
	for brut: Variant in (p["reprise"]["args"] if not etat.is_empty() else p.get("args", [])):
		args.append(_remplacer(String(brut), rom, _racine_de(exe)).replace("{exe_dossier}", _natif(exe.get_base_dir())).replace("{etat}", _natif(etat)))

	args = _ajouter_filtre_ecran(console, exe, args)
	_commande = "\"%s\" %s" % [exe, " ".join(Array(args).map(func(a: String) -> String: return "\"%s\"" % a))]
	_couper_succes(p, exe)
	_separer_sauvegardes(p, exe)
	_preparer_reprise(p, exe)
	_preparer_captures(p, exe)
	_preparer_copies(console, profil, p, exe)
	var pid: int = OS.create_process(exe, args, false)
	if pid <= 0:
		_restaurer_reglages()
		return _echec(id, tr("Impossible de démarrer %s.") % nom_profil(console, profil), _commande)

	_pid = pid
	_id = id
	_debut_ms = Time.get_ticks_msec()
	Journal.info("Lancement de %s avec %s : %s" % [fiche["titre"], nom_profil(console, profil), _commande])
	# Pendant la partie, l'appli se fait oublier : plus aucun rendu inutile.
	OS.low_processor_usage_mode = true
	_minuteur.start()
	partie_lancee.emit(id)
	return true


## Vrai si le profil lance une application Android (intent) plutôt qu'un exécutable.
func par_intent(console: String, profil: String) -> bool:
	return _consoles.get(console, {}).get("profils", {}).get(profil, {}).has("intent")


## Premier paquet Android installé pour ce profil, "" si aucun (ou hors Android).
func paquet_installe(console: String, profil: String) -> String:
	if not Engine.has_singleton("AndroidRuntime"):
		return ""
	var intent_profil: Dictionary = _consoles.get(console, {}).get("profils", {}).get(profil, {}).get("intent", {})
	var gestionnaire: Object = Engine.get_singleton("AndroidRuntime").call("getActivity").call("getPackageManager")
	for paquet: Variant in intent_profil.get("paquets", []):
		# resolveActivity ne renvoie jamais null à travers JavaClassWrapper :
		# l'intent de démarrage du paquet, lui, est bien null s'il manque.
		if gestionnaire.call("getLaunchIntentForPackage", String(paquet)) != null:
			return String(paquet)
	return ""


## Exécutable d'un profil : celui choisi ou déjà trouvé, sinon l'emplacement
## prévu par le profil, sinon une recherche par nom dans le dossier des
## émulateurs (chacun range ses émulateurs à sa façon). "" si introuvable.
func trouver_executable(console: String, profil: String) -> String:
	var memorise: String = Config.executable(console, profil)
	if not memorise.is_empty() and FileAccess.file_exists(memorise):
		return memorise
	var p: Dictionary = _consoles.get(console, {}).get("profils", {}).get(profil, {})
	# Emplacement prévu par le profil, essayé dans chaque dossier d'émulateurs.
	var exe_prevu: String = String(p.get("exe", ""))
	var essais: PackedStringArray = Config.dossiers_emulateurs if exe_prevu.contains("{emus}") else PackedStringArray([""])
	for racine: String in essais:
		var prevu: String = _remplacer(exe_prevu, "", racine)
		if not prevu.is_empty() and not prevu.contains("{") and FileAccess.file_exists(prevu):
			return Fichiers.normaliser_chemin(prevu)
	if Config.dossiers_emulateurs.is_empty():
		return ""
	var motif: String = String(p.get("motif", String(p.get("exe", "")).get_file()))
	if motif.is_empty():
		return ""
	# On cherche dans chaque dossier et dans son parent : l'utilisateur a pu
	# désigner le dossier d'un seul émulateur plutôt que celui qui les contient tous.
	var racines: PackedStringArray = []
	for dossier: String in Config.dossiers_emulateurs:
		for racine: String in [dossier, dossier.get_base_dir()]:
			if not racine in racines:
				racines.append(racine)
	for racine: String in racines:
		var trouve: String = _chercher(racine, motif, 0)
		if not trouve.is_empty():
			Journal.info("Émulateur trouvé pour %s/%s : %s" % [console, profil, trouve])
			if not Config.mode_demo:
				Config.definir_executable(console, profil, trouve)
			return trouve
	return ""


const PROFONDEUR_RECHERCHE: int = 3


func _chercher(dossier: String, motif: String, profondeur: int) -> String:
	if dossier.is_empty() or not DirAccess.dir_exists_absolute(dossier):
		return ""
	for fichier: String in DirAccess.get_files_at(dossier):
		if fichier.matchn(motif):
			return dossier.path_join(fichier)
	if profondeur >= PROFONDEUR_RECHERCHE:
		return ""
	for sous: String in DirAccess.get_directories_at(dossier):
		# Inutile de fouiller les cœurs, shaders et sauvegardes des émulateurs.
		if sous.to_lower() in ["cores", "shaders", "saves", "states", "cache", "logs", "assets", "system", "bios", "roms"]:
			continue
		var trouve: String = _chercher(dossier.path_join(sous), motif, profondeur + 1)
		if not trouve.is_empty():
			return trouve
	return ""


## Ferme l'émulateur de force (il ne répond plus). La progression non sauvegardée est perdue.
func forcer_arret() -> void:
	# Android : impossible de fermer une autre appli ; on clôt la session ici.
	if _intent_actif:
		_terminer_intent()
		return
	if en_cours():
		Journal.avertissement("Arrêt forcé de l'émulateur (pid %d)" % _pid)
		OS.kill(_pid)


# --- Retour à AegisFE à la manette ---
# Select + Start maintenus pendant la partie : l'émulateur reçoit une demande de
# fermeture (comme la croix de sa fenêtre), puis est arrêté s'il ne répond pas.
# Windows seulement : sur Android, AegisFE est suspendu pendant la partie.

const BOUTONS_RETOUR: Array[JoyButton] = [JOY_BUTTON_BACK, JOY_BUTTON_START]
const DUREE_COMBO_MS: int = 1200
## Délai laissé à l'émulateur pour se fermer seul avant l'arrêt forcé.
const DELAI_FERMETURE_MS: int = 6000

var _combo_depuis_ms: int = 0
var _fermeture_depuis_ms: int = 0


func _process(_delta: float) -> void:
	if _pid <= 0 or _intent_actif:
		_combo_depuis_ms = 0
		return
	if _fermeture_depuis_ms > 0:
		if Time.get_ticks_msec() - _fermeture_depuis_ms > DELAI_FERMETURE_MS and OS.is_process_running(_pid):
			Journal.avertissement("L'émulateur ne s'est pas fermé : arrêt forcé (pid %d)" % _pid)
			OS.kill(_pid)
			_fermeture_depuis_ms = 0
		return
	if not _combo_tenu():
		_combo_depuis_ms = 0
		return
	if _combo_depuis_ms == 0:
		_combo_depuis_ms = Time.get_ticks_msec()
	elif Time.get_ticks_msec() - _combo_depuis_ms >= DUREE_COMBO_MS:
		_combo_depuis_ms = 0
		fermer_emulateur()


func _combo_tenu() -> bool:
	for manette: int in Input.get_connected_joypads():
		if BOUTONS_RETOUR.all(func(b: JoyButton) -> bool: return Input.is_joy_button_pressed(manette, b)):
			return true
	return false


## Demande poliment à l'émulateur de se fermer (sa progression non sauvegardée
## est celle qu'il perdrait avec sa propre croix), arrêt forcé ensuite.
func fermer_emulateur() -> void:
	if _pid <= 0 or _fermeture_depuis_ms > 0:
		return
	Journal.info("Fermeture de l'émulateur demandée à la manette (pid %d)" % _pid)
	_fermeture_depuis_ms = Time.get_ticks_msec()
	if systeme() == "windows":
		OS.execute("taskkill", ["/PID", str(_pid), "/T"])
	else:
		OS.kill(_pid)


func _verifier() -> void:
	if not en_cours() or OS.is_process_running(_pid):
		return
	_minuteur.stop()
	OS.low_processor_usage_mode = false
	var duree: float = (Time.get_ticks_msec() - _debut_ms) / 1000.0
	var id: String = _id
	_pid = -1
	_id = ""
	_fermeture_depuis_ms = 0
	_restaurer_reglages()
	# L'émulateur fermé, AegisFE repasse devant : la manette y retrouve la main.
	if systeme() == "windows":
		DisplayServer.window_move_to_foreground()
	if duree < DUREE_MIN_S:
		_echec(id, _message_fermeture_rapide(id), _commande)
		return
	Bibliotheque.enregistrer_session(id, roundi(duree))
	_noter_reprise(id)
	_noter_captures(id)
	_lancer_copies()
	Journal.info("Partie terminée : %s, %d s" % [id, roundi(duree)])
	partie_terminee.emit(id, roundi(duree))


# --- Android : lancement par intent ---

# Drapeaux d'android.content.Intent (valeurs fixées par l'API Android).
const DRAPEAUX_INTENT: Dictionary = {
	"new_task": 0x10000000,
	"clear_task": 0x00008000,
	"clear_top": 0x04000000,
	"no_history": 0x40000000,
}
# FLAG_GRANT_READ_URI_PERMISSION : l'émulateur peut lire le lien content:// reçu.
const DRAPEAU_LECTURE_LIEN: int = 0x00000001


## Lien du stockage Android (SAF) vers le jeu, rattaché à son dossier :
## l'émulateur le lit avec ses propres droits, s'il a reçu ce dossier (ou un
## dossier parent) dans ses réglages. Eden n'affiche l'image qu'avec ce lien.
func lien_saf(rom: String) -> String:
	var volume: String = ""
	var relatif: String = ""
	if rom.begins_with("/storage/emulated/0/"):
		volume = "primary"
		relatif = rom.trim_prefix("/storage/emulated/0/")
	elif rom.begins_with("/storage/"):
		# Carte SD : /storage/XXXX-XXXX/…
		var morceaux: PackedStringArray = rom.trim_prefix("/storage/").split("/", true, 1)
		if morceaux.size() < 2:
			return ""
		volume = morceaux[0]
		relatif = morceaux[1]
	else:
		return ""
	var arbre: String = (volume + ":" + relatif.get_base_dir()).uri_encode()
	var document: String = (volume + ":" + relatif).uri_encode()
	return "content://com.android.externalstorage.documents/tree/%s/document/%s" % [arbre, document]


# Lien content:// du jeu, par le FileProvider d'AegisFE : les émulateurs sans
# droit de stockage (Eden, Dolphin, AetherSX2) lisent ainsi le jeu, sans copie.
func _lien_rom(activite: Object, rom: String) -> Object:
	var fichier: Object = JavaClassWrapper.wrap("java.io.File").call("File", rom)
	var autorite: String = String(activite.call("getPackageName")) + ".fileprovider"
	return JavaClassWrapper.wrap("androidx.core.content.FileProvider").call("getUriForFile", activite, autorite, fichier)


func _lancer_intent(id: String, fiche: Dictionary, console: String, profil: String, intent_profil: Dictionary, rom: String) -> bool:
	var runtime: Object = Engine.get_singleton("AndroidRuntime") if Engine.has_singleton("AndroidRuntime") else null
	if runtime == null:
		return _echec(id, tr("Ce profil d'émulateur ne fonctionne que sur Android."), "")
	# Le même émulateur existe sous plusieurs paquets (site officiel, Play
	# Store) : on prend le premier installé.
	var paquet: String = paquet_installe(console, profil)
	if paquet.is_empty():
		return _echec(id, tr("%s n'est pas installé sur cet appareil.") % nom_profil(console, profil),
			"paquets essayés : " + ", ".join(PackedStringArray(intent_profil.get("paquets", []))))
	# Certains émulateurs (RetroArch du Play Store) ne lisent que leur propre
	# dossier : le jeu y est d'abord copié, en arrière-plan. L'original n'est que lu.
	var copies: Dictionary = intent_profil.get("copies", {})
	if copies.has(paquet):
		_copie_en_cours = true
		_id = id
		var tache: Dictionary = {"id": id, "fiche": fiche, "console": console, "profil": profil,
			"intent": intent_profil, "paquet": paquet, "rom": rom,
			"dossier": String(copies[paquet]).path_join(console)}
		WorkerThreadPool.add_task(_copier_fond.bind(tache))
		Journal.info("Copie de %s vers %s avant lancement" % [rom, tache["dossier"]])
		return true
	return _demarrer_intent(id, fiche, console, profil, intent_profil, paquet, rom)


## Fichiers qui accompagnent un jeu sur disque (pistes d'un .cue, disques d'un .m3u…) :
## par convention, ils commencent par le même nom dans le même dossier.
const EXTENSIONS_A_COMPAGNONS: PackedStringArray = ["cue", "m3u", "gdi", "ccd", "toc"]


# Fil secondaire : copie le jeu (et ses compagnons) s'il n'y est pas déjà.
func _copier_fond(tache: Dictionary) -> void:
	var rom: String = tache["rom"]
	var dossier: String = tache["dossier"]
	var fichiers: PackedStringArray = [rom]
	if rom.get_extension().to_lower() in EXTENSIONS_A_COMPAGNONS:
		var base: String = rom.get_file().get_basename()
		for nom: String in DirAccess.get_files_at(rom.get_base_dir()):
			if nom.begins_with(base) and rom.get_base_dir().path_join(nom) != rom:
				fichiers.append(rom.get_base_dir().path_join(nom))
	var erreur: String = ""
	DirAccess.make_dir_recursive_absolute(dossier)
	for source: String in fichiers:
		var cible: String = dossier.path_join(source.get_file())
		# Déjà copié et de même taille : rien à refaire.
		if FileAccess.file_exists(cible) and FileAccess.get_size(cible) == FileAccess.get_size(source):
			continue
		if DirAccess.copy_absolute(source, cible) != OK:
			erreur = cible
			break
	tache["erreur"] = erreur
	tache["copie"] = dossier.path_join(rom.get_file())
	_apres_copie.call_deferred(tache)


func _apres_copie(tache: Dictionary) -> void:
	_copie_en_cours = false
	_id = ""
	if not String(tache["erreur"]).is_empty():
		_echec(tache["id"], tr("Impossible de copier le jeu dans le dossier de l'émulateur. Vérifiez la place libre sur l'appareil."), "copie vers " + String(tache["erreur"]))
		return
	_demarrer_intent(tache["id"], tache["fiche"], tache["console"], tache["profil"], tache["intent"], tache["paquet"], tache["copie"])


func _demarrer_intent(id: String, fiche: Dictionary, console: String, profil: String, intent_profil: Dictionary, paquet: String, rom: String) -> bool:
	var activite: Object = Engine.get_singleton("AndroidRuntime").call("getActivity")
	var nom_activite: String = String(intent_profil.get("activite", ""))
	var intent: Object
	if nom_activite.is_empty():
		intent = activite.call("getPackageManager").call("getLaunchIntentForPackage", paquet)
	else:
		intent = JavaClassWrapper.wrap("android.content.Intent").call("Intent")
		intent.call("setClassName", paquet, nom_activite)
	intent.call("setAction", String(intent_profil.get("action", "android.intent.action.MAIN")))
	var resume: PackedStringArray = ["%s/%s" % [paquet, nom_activite]]
	var donnees: String = String(intent_profil.get("donnees", ""))
	var extras: Dictionary = intent_profil.get("extras", {})
	# {rom_uri} (données ou extra) : le jeu passe en lien content:// accordé en
	# lecture, porté par les données de l'intent pour que l'accord s'applique.
	var veut_lien: bool = donnees.contains("{rom_uri}") or JSON.stringify(extras).contains("{rom_uri}")
	var lien_rom: String = ""
	if veut_lien:
		var lien: Object = _lien_rom(activite, rom)
		if lien == null:
			return _echec(id, tr("Impossible de transmettre le jeu à l'émulateur."), "lien content:// pour " + rom)
		lien_rom = String(lien.call("toString"))
		if donnees.is_empty():
			intent.call("setData", lien)
	if not donnees.is_empty():
		var texte: String = _remplacer(donnees.replace("{rom_uri}", lien_rom).replace("{rom_saf}", lien_saf(rom)), rom, "").replace("{paquet}", paquet)
		intent.call("setData", JavaClassWrapper.wrap("android.net.Uri").call("parse", texte))
		resume.append("donnees=" + texte)
	var lecture_accordee: bool = veut_lien
	for cle: String in extras:
		var valeur: String = _remplacer(String(extras[cle]).replace("{rom_uri}", lien_rom).replace("{rom_saf}", lien_saf(rom)), rom, "").replace("{paquet}", paquet)
		intent.call("putExtra", cle, valeur)
		resume.append("%s=%s" % [cle, valeur])
	var drapeaux: int = DRAPEAUX_INTENT["new_task"]
	for nom: Variant in intent_profil.get("drapeaux", []):
		drapeaux |= int(DRAPEAUX_INTENT.get(String(nom), 0))
	if lecture_accordee:
		drapeaux |= DRAPEAU_LECTURE_LIEN
	intent.call("addFlags", drapeaux)
	_commande = " ".join(resume)
	activite.call("startActivity", intent)
	_intent_actif = true
	_intent_en_pause = false
	_id = id
	_debut_ms = Time.get_ticks_msec()
	Journal.info("Lancement de %s avec %s : %s" % [fiche["titre"], nom_profil(console, profil), _commande])
	partie_lancee.emit(id)
	return true


func _notification(quoi: int) -> void:
	if not _intent_actif:
		return
	# La partie se termine au retour d'AegisFE au premier plan, après une vraie mise en pause.
	if quoi == NOTIFICATION_APPLICATION_PAUSED:
		_intent_en_pause = true
	elif quoi == NOTIFICATION_APPLICATION_RESUMED and _intent_en_pause:
		_terminer_intent()


func _terminer_intent() -> void:
	var duree: float = (Time.get_ticks_msec() - _debut_ms) / 1000.0
	var id: String = _id
	_intent_actif = false
	_intent_en_pause = false
	_id = ""
	if duree < DUREE_MIN_S:
		_echec(id, _message_fermeture_rapide(id), _commande)
		return
	Bibliotheque.enregistrer_session(id, roundi(duree))
	_noter_reprise(id)
	_noter_captures(id)
	Journal.info("Partie terminée : %s, %d s" % [id, roundi(duree)])
	partie_terminee.emit(id, roundi(duree))


func _echec(id: String, message: String, commande: String) -> bool:
	Journal.erreur("Lancement impossible (%s) : %s" % [id, message])
	if not commande.is_empty():
		Journal.erreur("Commande : %s" % commande)
	lancement_echoue.emit(id, message)
	return false


func _remplacer(texte: String, rom: String, emus: String) -> String:
	var dossier_rom: String = rom if DirAccess.dir_exists_absolute(rom) else rom.get_base_dir()
	return texte.replace("{emus}", _natif(emus)) \
		.replace("{bios}", _natif(Config.dossier_bios)) \
		.replace("{rom_dossier}", _natif(dossier_rom)) \
		.replace("{rom}", _natif(rom))


# Certains émulateurs Windows refusent les « / » dans les chemins reçus en argument.
func _natif(chemin: String) -> String:
	return chemin.replace("/", "\\") if systeme() == "windows" else chemin


func _fusionner(donnees: Variant) -> void:
	if not donnees is Dictionary:
		return
	for console: String in donnees:
		if console.begins_with("_") or not donnees[console] is Dictionary:
			continue
		var nouveau: Dictionary = donnees[console]
		var existant: Dictionary = _consoles.get(console, {"defaut": "", "profils": {}})
		if nouveau.has("defaut"):
			existant["defaut"] = nouveau["defaut"]
		var profils_nouveaux: Dictionary = nouveau.get("profils", {})
		existant["profils"].merge(profils_nouveaux, true)
		_consoles[console] = existant


# Dossier d'émulateurs qui contient l'exécutable : c'est lui que désigne {emus}
# dans les arguments. À défaut, le premier dossier de la liste.
func _racine_de(exe: String) -> String:
	for dossier: String in Config.dossiers_emulateurs:
		if Fichiers.est_dans(exe, dossier):
			return dossier
	return Config.dossiers_emulateurs[0] if not Config.dossiers_emulateurs.is_empty() else ""


# Émulateur fermé aussitôt : la cause la plus fréquente est un BIOS absent.
func _message_fermeture_rapide(id: String) -> String:
	var console: String = Bibliotheque.console_de(id)
	if VerifBios.catalogue().has(console):
		var bios: Dictionary = VerifBios.verifier(console, Config.dossier_bios)
		if bios["etat"] == "manquant" and bool(bios["obligatoire"]):
			return tr("L'émulateur s'est fermé aussitôt : aucun BIOS %s trouvé dans le dossier des BIOS (Paramètres, Émulateurs). %s") % [Plateformes.nom(console), bios["aide"]]
	return tr("L'émulateur s'est fermé aussitôt (moins de %d s). Vérifiez l'émulateur, ses BIOS et le fichier du jeu ; la commande est notée dans le journal.") % int(DUREE_MIN_S)


# --- Reprise de partie ---
# « reprise » (JSON) : l'émulateur enregistre son état en quittant (réglage .ini
# temporaire) ; l'état le plus récent écrit pendant la partie est noté pour le
# profil, et « Reprendre » relance le jeu dessus.

var _reprise_dossier: String = ""
var _reprise_extensions: PackedStringArray = []
var _reprise_debut_unix: int = 0


func _preparer_reprise(p: Dictionary, exe: String) -> void:
	_reprise_dossier = ""
	var r: Variant = p.get("reprise")
	if not r is Dictionary:
		return
	var principal: bool = Profils.est_principal(Profils.id_actif())
	var cle: String = "dossier" if principal or not p.has("sauvegardes") else "dossier_profil"
	_reprise_dossier = _chemin_regle({"ini": String(r.get(cle, r.get("dossier", "")))}, exe).replace("{profil}", Profils.id_actif())
	_reprise_extensions = PackedStringArray(r.get("extensions", []))
	_reprise_debut_unix = int(Time.get_unix_time_from_system())
	if r.has("ini"):
		_modifier_temporairement(_chemin_regle(r, exe), String(r.get("section", "")), String(r.get("cle", "")), String(r.get("valeur", "")))


func _noter_reprise(id: String) -> void:
	if _reprise_dossier.is_empty():
		return
	var recent: String = etat_le_plus_recent(_reprise_dossier, _reprise_extensions, _reprise_debut_unix - 2)
	_reprise_dossier = ""
	if not recent.is_empty():
		Bibliotheque.definir_etat_reprise(id, recent)
		Journal.info("État de reprise noté : %s" % recent.get_file())


## Fichier d'état le plus récent du dossier, écrit après « depuis » (secondes Unix).
static func etat_le_plus_recent(dossier: String, extensions: PackedStringArray, depuis: int) -> String:
	var meilleur: String = ""
	var date: int = depuis
	for nom: String in DirAccess.get_files_at(dossier):
		if not nom.get_extension().to_lower() in extensions:
			continue
		var chemin: String = dossier.path_join(nom)
		var m: int = FileAccess.get_modified_time(chemin)
		if m >= date:
			date = m
			meilleur = chemin
	return meilleur


## État de reprise utilisable pour ce jeu et ce profil, ou "".
func etat_reprise(fiche: Dictionary) -> String:
	var chemin: String = String(fiche.get("etat_reprise", ""))
	if chemin.is_empty() or not FileAccess.file_exists(chemin):
		return ""
	var profil: String = profil_du_jeu(fiche)
	if profil.is_empty():
		return ""
	var p: Dictionary = _consoles[Bibliotheque.console_de(fiche["id"])]["profils"][profil]
	return chemin if p.get("reprise") is Dictionary else ""


## Capture contenue dans l'état (PCSX2 : archive avec Screenshot.png), ou null.
static func miniature_etat(chemin: String) -> Image:
	var zip := ZIPReader.new()
	if zip.open(chemin) != OK:
		return null
	var image: Image = null
	for nom: String in zip.get_files():
		if nom.get_file().to_lower() in ["screenshot.png", "screenshot.jpg"]:
			image = Image.new()
			var donnees: PackedByteArray = zip.read_file(nom)
			if (image.load_png_from_buffer(donnees) if nom.ends_with("png") else image.load_jpg_from_buffer(donnees)) != OK:
				image = null
			break
	zip.close()
	return image


## Règle facultative d'un profil d'émulateur (« manette », « reprise »…), ou null.
func regle(console: String, profil: String, nom: String) -> Variant:
	var c: Dictionary = _consoles.get(console, {})
	return (c.get("profils", {}) as Dictionary).get(profil, {}).get(nom)


# --- Captures d'écran de la partie ---
# Le profil d'émulateur peut indiquer où il range ses captures (« captures »).
# Celles prises pendant la partie rejoignent la galerie du jeu (copie réduite,
# l'original reste où il est).

const EXTENSIONS_CAPTURES: PackedStringArray = ["png", "jpg", "jpeg", "bmp", "webp"]

var _captures_dossier: String = ""
var _captures_debut_unix: int = 0


func _preparer_captures(p: Dictionary, exe: String) -> void:
	_captures_dossier = ""
	var d: String = String(p.get("captures", ""))
	if d.is_empty():
		return
	_captures_dossier = _chemin_regle({"ini": d}, exe)
	_captures_debut_unix = int(Time.get_unix_time_from_system())


func _noter_captures(id: String) -> void:
	if _captures_dossier.is_empty():
		return
	var nouvelles: PackedStringArray = captures_depuis(_captures_dossier, _captures_debut_unix - 2)
	_captures_dossier = ""
	if not nouvelles.is_empty():
		Journal.info("%d captures ajoutées à la galerie de %s" % [nouvelles.size(), id])
		Scraper.ajouter_images(id, nouvelles)


## Images écrites après « depuis » (secondes Unix), dans le dossier et ses sous-dossiers directs.
static func captures_depuis(dossier: String, depuis: int, profondeur: int = 0) -> PackedStringArray:
	var resultat: PackedStringArray = []
	if not DirAccess.dir_exists_absolute(dossier):
		return resultat
	for nom: String in DirAccess.get_files_at(dossier):
		var chemin: String = dossier.path_join(nom)
		if nom.get_extension().to_lower() in EXTENSIONS_CAPTURES and FileAccess.get_modified_time(chemin) >= depuis:
			resultat.append(chemin)
	if profondeur < 1:
		for sous: String in DirAccess.get_directories_at(dossier):
			resultat.append_array(captures_depuis(dossier.path_join(sous), depuis, profondeur + 1))
	return resultat


# --- Copie des sauvegardes après la partie (voir CopiesSauvegardes) ---

var _copies: Dictionary = {}


func _preparer_copies(console: String, profil: String, p: Dictionary, exe: String) -> void:
	var dossiers: PackedStringArray = []
	for d: Variant in p.get("a_copier", []):
		dossiers.append(_chemin_regle({"ini": String(d)}, exe))
	_copies = {"console": console, "profil": profil, "dossiers": dossiers}


func _lancer_copies() -> void:
	if not _copies.is_empty():
		CopiesSauvegardes.copier_apres_partie(_copies["console"], _copies["profil"], _copies["dossiers"])
	_copies = {}


# --- Recherche des émulateurs sur tout un disque ---
# Un seul parcours (fil secondaire) pour tous les profils sans exécutable ; seuls
# les noms de fichiers sont lus. Résultat : chemins mémorisés comme si
# l'utilisateur les avait choisis.

signal detection_terminee(trouves: int, cherches: int)

const PROFONDEUR_DISQUE: int = 6
const DOSSIERS_EVITES: PackedStringArray = ["windows", "$recycle.bin", "system volume information", "programdata",
	"appdata", "node_modules", ".git", "cores", "shaders", "saves", "states", "cache", "logs", "roms", "bios",
	"steamapps", "winsxs", "drivers"]

var _detection_en_cours: bool = false


func detection_en_cours() -> bool:
	return _detection_en_cours


func detecter_emulateurs(dossier: String) -> bool:
	if _detection_en_cours or systeme() != "windows" or Config.mode_demo:
		return false
	# motif -> [[console, profil]] pour les profils dont l'exécutable manque.
	var motifs: Dictionary = {}
	var cherches: int = 0
	for console: String in _consoles:
		for profil: String in profils(console):
			var p: Dictionary = _consoles[console]["profils"][profil]
			if p.has("intent") or not trouver_executable(console, profil).is_empty():
				continue
			var motif: String = String(p.get("motif", String(p.get("exe", "")).get_file()))
			if motif.is_empty() or motif.contains("{"):
				continue
			if not motifs.has(motif.to_lower()):
				motifs[motif.to_lower()] = []
			motifs[motif.to_lower()].append([console, profil])
			cherches += 1
	_detection_en_cours = true
	Journal.info("Recherche des émulateurs dans %s (%d profils)" % [dossier, cherches])
	WorkerThreadPool.add_task(func() -> void:
		var trouves: Dictionary = {}
		_parcourir_disque(dossier, motifs.keys(), trouves, 0)
		_fin_detection.call_deferred(motifs, trouves, cherches), false, "Recherche des émulateurs")
	return true


static func _parcourir_disque(dossier: String, motifs: Array, trouves: Dictionary, profondeur: int) -> void:
	if trouves.size() == motifs.size():
		return
	for fichier: String in DirAccess.get_files_at(dossier):
		for motif: String in motifs:
			if not trouves.has(motif) and fichier.matchn(motif):
				trouves[motif] = dossier.path_join(fichier)
	if profondeur >= PROFONDEUR_DISQUE:
		return
	for sous: String in DirAccess.get_directories_at(dossier):
		if sous.begins_with(".") or sous.to_lower() in DOSSIERS_EVITES:
			continue
		_parcourir_disque(dossier.path_join(sous), motifs, trouves, profondeur + 1)


func _fin_detection(motifs: Dictionary, trouves: Dictionary, cherches: int) -> void:
	_detection_en_cours = false
	var n: int = 0
	for motif: String in trouves:
		for paire: Array in motifs[motif]:
			Config.definir_executable(paire[0], paire[1], trouves[motif])
			n += 1
	Journal.info("Recherche des émulateurs : %d profils complétés sur %d" % [n, cherches])
	detection_terminee.emit(n, cherches)


# --- Filtre d'écran RetroArch (shader) choisi par console ---
# RetroArch charge le préréglage passé avec --set-shader ; on prend le premier
# qui existe dans son dossier « shaders » (slang pour Vulkan / Direct3D, glsl pour OpenGL).

const FILTRES_ECRAN: Dictionary = {
	"crt": ["crt/crt-easymode", "crt/crt-geom", "crt/crt-lottes"],
	"lisse": ["interpolation/bicubic", "bicubic/bicubic", "windowed/jinc2-sharp"],
	"net": ["pixel-art-scaling/sharp-bilinear-simple", "sharp-bilinear/sharp-bilinear-simple", "interpolation/sharp-bilinear-simple"],
}


static func est_retroarch(exe: String) -> bool:
	return exe.get_file().to_lower().begins_with("retroarch")


## Préréglage de shader pour ce filtre, ou "" s'il est introuvable.
static func preset_filtre(dossier_retroarch: String, filtre: String) -> String:
	for sous: Array in [["shaders/shaders_slang", "slangp"], ["shaders/shaders_glsl", "glslp"]]:
		for nom: String in FILTRES_ECRAN.get(filtre, []):
			var chemin: String = dossier_retroarch.path_join(sous[0]).path_join(nom + "." + sous[1])
			if FileAccess.file_exists(chemin):
				return chemin
	return ""


func _ajouter_filtre_ecran(console: String, exe: String, args: PackedStringArray) -> PackedStringArray:
	var filtre: String = String(Config.filtres_ecran.get(console, ""))
	if filtre.is_empty() or not est_retroarch(exe):
		return args
	var preset: String = preset_filtre(exe.get_base_dir(), filtre)
	if preset.is_empty():
		Journal.avertissement("Filtre d'écran « %s » introuvable dans %s/shaders : lancement sans filtre" % [filtre, exe.get_base_dir()])
		return args
	args.insert(0, _natif(preset))
	args.insert(0, "--set-shader")
	return args
