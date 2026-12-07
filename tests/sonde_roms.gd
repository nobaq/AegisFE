extends Node
## Sonde en lecture seule d'un vrai dossier de ROMs : ce que le scan trouverait,
## en combien de temps, et la vitesse de recherche. N'écrit rien.
# Lancement : Godot --headless --path <projet> res://tests/sonde_roms.tscn -- --racine=<dossier>


func _ready() -> void:
	var racine: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--racine="):
			racine = Fichiers.normaliser_chemin(argument.trim_prefix("--racine="))
	if racine.is_empty():
		print("Indiquez le dossier : -- --racine=<dossier de ROMs>")
		get_tree().quit(2)
		return

	var debut: int = Time.get_ticks_msec()
	var resultat: Dictionary = AnalyseRoms.new().analyser(PackedStringArray([racine]), {}, Callable())
	var duree: int = Time.get_ticks_msec() - debut
	var consoles: Dictionary = resultat["consoles"]
	var total: int = 0
	for id: String in consoles:
		var liste: Array = consoles[id]
		total += liste.size()
		var multi: int = liste.filter(func(f: Dictionary) -> bool: return not f["disques"].is_empty()).size()
		var exemples: PackedStringArray = []
		for f: Dictionary in liste.slice(0, 3):
			exemples.append(f["titre"])
		print("%-12s %4d jeux  %3d multi-disques   ex. : %s" % [id, liste.size(), multi, " | ".join(exemples)])
	# -- --detail=<console> : liste chaque jeu avec son fichier et ses disques.
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--detail="):
			for f: Dictionary in consoles.get(argument.trim_prefix("--detail="), []):
				print("  %-40s %s %s" % [f["titre"], f["fichier"], f["disques"] if not f["disques"].is_empty() else ""])
	for ignore: String in resultat["ignores"]:
		print("ignoré       %s" % ignore)
	print("--- %d jeux sur %d consoles, scan en %d ms" % [total, consoles.size(), duree])

	Config.mode_demo = true
	Bibliotheque.installer(consoles)
	for requete: String in ["sonic", "zelda", "mario kart", "pokemon", "fin fan"]:
		var t: int = Time.get_ticks_usec()
		var trouves: Array[Dictionary] = Bibliotheque.rechercher(requete)
		print("recherche « %s » : %d résultats en %.2f ms" % [requete, trouves.size(), (Time.get_ticks_usec() - t) / 1000.0])
	get_tree().quit()
