extends Node
## Conversion des vidéos des jeux en .ogv (Theora + Vorbis), le seul format que
## Godot lit sans module ; ffmpeg fait la conversion, hors du fil principal.
# Vidéos restées en MP4 : converties en fond, au démarrage et après chaque
# passage de ScreenScraper, seulement si ffmpeg est connu.

signal conversion_progression(fait: int, total: int)
signal conversion_terminee(converties: int, total: int)

## Hauteur maximale des vidéos converties : assez pour la fiche, légère à lire.
const HAUTEUR_VIDEO: int = 540
const DELAI_CONVERSION_AUTO_S: float = 15.0

var _tache_conversion: int = -1
var _conversion_en_cours: bool = false


func _ready() -> void:
	get_tree().create_timer(DELAI_CONVERSION_AUTO_S).timeout.connect(convertir_videos_auto)
	Scraper.ss_termine.connect(func(_m: String) -> void: convertir_videos_auto())


## Convertit une vidéo (bloquant : à appeler hors du fil principal). Vrai si réussi.
static func convertir_en_ogv(ffmpeg: String, source: String, cible: String) -> bool:
	if ffmpeg.is_empty() or not FileAccess.file_exists(source):
		return false
	DirAccess.make_dir_recursive_absolute(cible.get_base_dir())
	var temporaire: String = cible + ".tmp.ogv"
	var sortie: Array = []
	var code: int = OS.execute(ffmpeg, [
		"-y", "-loglevel", "error", "-i", source,
		"-vf", "scale=-2:'min(%d,ih)'" % HAUTEUR_VIDEO,
		"-c:v", "libtheora", "-q:v", "7",
		"-c:a", "libvorbis", "-q:a", "4",
		temporaire,
	], sortie, true)
	if code != 0 or not FileAccess.file_exists(temporaire):
		if FileAccess.file_exists(temporaire):
			DirAccess.remove_absolute(temporaire)
		return false
	if FileAccess.file_exists(cible):
		DirAccess.remove_absolute(cible)
	return DirAccess.rename_absolute(temporaire, cible) == OK


func conversion_en_cours() -> bool:
	return _conversion_en_cours


## Nombre de jeux dont la vidéo n'est pas encore en .ogv.
func videos_a_convertir() -> int:
	return _travaux_conversion().size()


## Conversion silencieuse : seulement si ffmpeg est connu et qu'il reste des vidéos.
func convertir_videos_auto() -> void:
	if _conversion_en_cours or Config.mode_demo or Config.chemin_ffmpeg().is_empty() or videos_a_convertir() == 0:
		return
	convertir_videos()


## Convertit toutes les vidéos de la collection qui ne sont pas en .ogv.
## Renvoie une erreur ou "".
func convertir_videos() -> String:
	if _conversion_en_cours:
		return tr("Conversion déjà en cours.")
	var ffmpeg: String = Config.chemin_ffmpeg()
	if ffmpeg.is_empty():
		return tr("Indiquez d'abord le programme ffmpeg.")
	var travaux: Array[Dictionary] = _travaux_conversion()
	if travaux.is_empty():
		return tr("Toutes les vidéos sont déjà au format .ogv.")
	_conversion_en_cours = true
	Journal.info("Conversion de %d vidéos en .ogv" % travaux.size())
	_tache_conversion = WorkerThreadPool.add_task(func() -> void:
		var resultats: Dictionary = {}
		for i: int in travaux.size():
			# Pas de conversion pendant une partie : le processeur est pour le jeu.
			while Lanceur.en_cours():
				OS.delay_msec(2000)
			var t: Dictionary = travaux[i]
			if convertir_en_ogv(ffmpeg, Config.chemin_donnees(t["source"]), Config.chemin_donnees(t["cible"])):
				# Seules nos propres copies sont effacées (jamais un fichier de l'utilisateur).
				if String(t["source"]).begins_with("medias/"):
					DirAccess.remove_absolute(Config.chemin_donnees(t["source"]))
				resultats[t["id"]] = {"video": t["cible"]}
				for autre: String in t.get("autres", []):
					resultats[autre] = {"video": t["cible"]}
			conversion_progression.emit.call_deferred(i + 1, travaux.size())
		_conversion_finie.call_deferred(resultats, travaux.size())
	, false, "Conversion des vidéos")
	return ""


func _travaux_conversion() -> Array[Dictionary]:
	var travaux: Array[Dictionary] = []
	var reparations: Dictionary = {}
	for console: String in Bibliotheque.consoles():
		for fiche: Dictionary in Bibliotheque.jeux(console):
			var video: String = String(fiche["medias"].get("video", "")) if fiche["medias"] is Dictionary else ""
			if video.is_empty() or video.get_extension().to_lower() == "ogv":
				continue
			var cible: String = video.get_basename() + ".ogv"
			# Déjà converti (autre fiche du même jeu, par exemple un doublon) : on pointe sur l'.ogv.
			if FileAccess.file_exists(Config.chemin_donnees(cible)):
				reparations[fiche["id"]] = {"video": cible}
				continue
			if FileAccess.file_exists(Config.chemin_donnees(video)):
				travaux.append({"id": fiche["id"], "source": video, "cible": cible})
	if not reparations.is_empty():
		Bibliotheque.definir_medias(reparations)
	# Plusieurs fiches pour une même vidéo : une seule conversion, puis toutes à jour.
	var par_source: Dictionary = {}
	var uniques: Array[Dictionary] = []
	for t: Dictionary in travaux:
		if par_source.has(t["source"]):
			(par_source[t["source"]] as Dictionary)["autres"].append(t["id"])
		else:
			t["autres"] = []
			par_source[t["source"]] = t
			uniques.append(t)
	return uniques


func _conversion_finie(resultats: Dictionary, total: int) -> void:
	WorkerThreadPool.wait_for_task_completion(_tache_conversion)
	_conversion_en_cours = false
	Bibliotheque.definir_medias(resultats)
	Journal.info("Conversion terminée : %d vidéos sur %d" % [resultats.size(), total])
	conversion_terminee.emit(resultats.size(), total)
