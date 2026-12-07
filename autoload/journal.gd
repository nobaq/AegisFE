extends Node
## Trace des actions et des erreurs.
# En V1 le journal reste en mémoire et dans la console : le fichier
# <données>/journal.log arrive avec le dossier de données (étape V2).

signal ligne_ajoutee(ligne: String)

# Évite que le journal en mémoire grossisse sans fin pendant une longue session.
const MAX_LIGNES: int = 500

var _lignes: PackedStringArray = []


func info(message: String) -> void:
	_ajouter("INFO", message)


func avertissement(message: String) -> void:
	_ajouter("AVERT", message)


func erreur(message: String) -> void:
	_ajouter("ERREUR", message)


func lignes() -> PackedStringArray:
	return _lignes


func _ajouter(niveau: String, message: String) -> void:
	var ligne: String = "%s [%s] %s" % [Time.get_datetime_string_from_system(), niveau, message]
	_lignes.append(ligne)
	if _lignes.size() > MAX_LIGNES:
		_lignes.remove_at(0)
	if niveau == "ERREUR":
		printerr(ligne)
	else:
		print(ligne)
	ligne_ajoutee.emit(ligne)
