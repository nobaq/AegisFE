extends Node
## Trace des actions et des erreurs, en mémoire, dans la console et dans
## <données>/journal.log dès que le dossier de données est connu.

signal ligne_ajoutee(ligne: String)

# Évite que le journal en mémoire grossisse sans fin pendant une longue session.
const MAX_LIGNES: int = 500
# Au-delà, l'ancien journal est renommé journal.1.log au démarrage.
const TAILLE_MAX_FICHIER: int = 1_000_000

var _lignes: PackedStringArray = []
var _fichier: String = ""


func info(message: String) -> void:
	_ajouter("INFO", message)


func avertissement(message: String) -> void:
	_ajouter("AVERT", message)


func erreur(message: String) -> void:
	_ajouter("ERREUR", message)


func lignes() -> PackedStringArray:
	return _lignes


## Écrit désormais dans ce fichier, en y recopiant ce qui a déjà été noté.
func definir_fichier(chemin: String) -> void:
	if chemin == _fichier:
		return
	_fichier = chemin
	if chemin.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(chemin.get_base_dir())
	if FileAccess.file_exists(chemin):
		var existant := FileAccess.open(chemin, FileAccess.READ)
		if existant != null and existant.get_length() > TAILLE_MAX_FICHIER:
			existant.close()
			var archive: String = chemin.get_basename() + ".1.log"
			DirAccess.remove_absolute(archive)
			DirAccess.rename_absolute(chemin, archive)
	_ecrire(_lignes)


func _ajouter(niveau: String, message: String) -> void:
	var ligne: String = "%s [%s] %s" % [Time.get_datetime_string_from_system(), niveau, message]
	_lignes.append(ligne)
	if _lignes.size() > MAX_LIGNES:
		_lignes.remove_at(0)
	if niveau == "ERREUR":
		printerr(ligne)
	else:
		print(ligne)
	if not _fichier.is_empty():
		_ecrire(PackedStringArray([ligne]))
	ligne_ajoutee.emit(ligne)


func _ecrire(lignes_a_ecrire: PackedStringArray) -> void:
	var mode: FileAccess.ModeFlags = FileAccess.READ_WRITE if FileAccess.file_exists(_fichier) else FileAccess.WRITE
	var f := FileAccess.open(_fichier, mode)
	if f == null:
		return
	f.seek_end()
	for ligne: String in lignes_a_ecrire:
		f.store_line(ligne)
	f.close()
