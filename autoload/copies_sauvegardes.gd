class_name CopiesSauvegardes
extends RefCounted
## Copie des sauvegardes de jeux (cartes mémoire, dossiers « save ») après
## chaque partie, dans <données>/sauvegardes/<console>-<émulateur>/<date>.zip.
## Les dossiers copiés sont décrits par profil d'émulateur (« a_copier » dans
## data/emulateurs_<systeme>.json). Les originaux ne sont jamais touchés.
# Rien n'est copié si rien n'a changé depuis la dernière copie ; on garde les
# COPIES_MAX plus récentes, et un dossier trop lourd est laissé de côté.

const DOSSIER: String = "sauvegardes"
const COPIES_MAX: int = 10
const TAILLE_MAX: int = 512 * 1024 * 1024


static func dossier_copies() -> String:
	return Config.chemin_donnees(DOSSIER)


## Lance la copie en arrière-plan (appelé à la fin d'une partie).
static func copier_apres_partie(console: String, profil: String, dossiers: PackedStringArray) -> void:
	if dossiers.is_empty() or not Config.copie_sauvegardes or Config.mode_demo or Config.dossier_donnees.is_empty():
		return
	var cible: String = dossier_copies().path_join("%s-%s" % [console, profil])
	WorkerThreadPool.add_task(func() -> void:
		var message: String = copier(dossiers, cible, Time.get_datetime_string_from_system().replace(":", "-"))
		if not message.is_empty():
			Journal.info.call_deferred("Sauvegardes %s/%s : %s" % [console, profil, message]), false, "Copie des sauvegardes")


## Copie bloquante (hors du fil principal) ; renvoie ce qui s'est passé, pour le journal.
static func copier(dossiers: PackedStringArray, cible: String, nom: String) -> String:
	var fichiers: Array[Array] = []  # [chemin absolu, chemin dans l'archive]
	var total: int = 0
	var signature: int = 0
	for racine: String in dossiers:
		if not DirAccess.dir_exists_absolute(racine):
			continue
		for relatif: String in _lister(racine, ""):
			var chemin: String = racine.path_join(relatif)
			var taille: int = FileAccess.get_size(chemin) if FileAccess.file_exists(chemin) else 0
			total += taille
			signature = hash([signature, relatif, taille, FileAccess.get_modified_time(chemin)])
			fichiers.append([chemin, racine.get_file().path_join(relatif)])
	if fichiers.is_empty():
		return ""
	if total > TAILLE_MAX:
		return "trop lourdes (%s), non copiées" % Affichage.taille(total)
	DirAccess.make_dir_recursive_absolute(cible)
	var fichier_signature: String = cible.path_join("derniere.txt")
	if FileAccess.get_file_as_string(fichier_signature) == str(signature):
		return ""
	var zip := ZIPPacker.new()
	var archive: String = cible.path_join(nom + ".zip")
	if zip.open(archive) != OK:
		return "archive impossible : %s" % archive
	for f: Array in fichiers:
		zip.start_file(String(f[1]))
		zip.write_file(FileAccess.get_file_as_bytes(String(f[0])))
		zip.close_file()
	zip.close()
	var s := FileAccess.open(fichier_signature, FileAccess.WRITE)
	if s != null:
		s.store_string(str(signature))
		s.close()
	_elaguer(cible)
	return "copiées dans %s" % archive


static func _lister(racine: String, sous: String) -> PackedStringArray:
	var resultat: PackedStringArray = []
	var dossier: String = racine.path_join(sous)
	for nom: String in DirAccess.get_files_at(dossier):
		resultat.append(sous.path_join(nom) if not sous.is_empty() else nom)
	for d: String in DirAccess.get_directories_at(dossier):
		resultat.append_array(_lister(racine, sous.path_join(d) if not sous.is_empty() else d))
	return resultat


# Garde les COPIES_MAX archives les plus récentes (les noms sont des dates).
static func _elaguer(cible: String) -> void:
	var archives: Array[String] = []
	for nom: String in DirAccess.get_files_at(cible):
		if nom.get_extension() == "zip":
			archives.append(nom)
	archives.sort()
	while archives.size() > COPIES_MAX:
		DirAccess.remove_absolute(cible.path_join(archives.pop_front()))
