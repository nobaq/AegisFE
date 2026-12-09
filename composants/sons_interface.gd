class_name SonsInterface
extends Node
## Petits sons de l'interface : déplacement du focus, validation, retour, erreur.
## Sons fournis dans res://sons/ (synthétisés pour AegisFE, libres) ; l'utilisateur
## peut les remplacer par les siens dans <données>/sons/ (même nom, .ogg ou .wav).
# Silence pendant une partie, et un seul son de déplacement par rafale de focus
# (une page qui se reconstruit déplace le focus plusieurs fois d'affilée).

const NOMS: Array[String] = ["deplacement", "valider", "retour", "erreur"]
const VOLUME_DB: float = -10.0
const ECART_MIN_MS: int = 60

var _flux: Dictionary = {}
var _lecteurs: Array[AudioStreamPlayer] = []
var _dernier_ms: int = 0
var _muet_jusqu_a: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i: int in 4:
		var l := AudioStreamPlayer.new()
		l.volume_db = VOLUME_DB
		add_child(l)
		_lecteurs.append(l)
	recharger()
	get_viewport().gui_focus_changed.connect(func(_c: Control) -> void: jouer("deplacement"))


## Relit les sons (après un changement de dossier de données).
func recharger() -> void:
	_flux.clear()
	for nom: String in NOMS:
		var flux: AudioStream = _charger_perso(nom)
		if flux == null:
			for ext: String in ["ogg", "wav"]:
				var chemin: String = "res://sons/%s.%s" % [nom, ext]
				if ResourceLoader.exists(chemin):
					flux = load(chemin)
					break
		if flux != null:
			_flux[nom] = flux


func _charger_perso(nom: String) -> AudioStream:
	if Config.dossier_donnees.is_empty() or Config.mode_demo:
		return null
	var base: String = Config.chemin_donnees("sons").path_join(nom)
	if FileAccess.file_exists(base + ".ogg"):
		return AudioStreamOggVorbis.load_from_file(base + ".ogg")
	if FileAccess.file_exists(base + ".wav"):
		return AudioStreamWAV.load_from_file(base + ".wav")
	return null


## Coupe les sons un court instant (ouverture d'une page, focus posé par le code).
func taire(ms: int = 250) -> void:
	_muet_jusqu_a = Time.get_ticks_msec() + ms


func jouer(nom: String) -> void:
	if not Config.sons_interface or Lanceur.en_cours() or not _flux.has(nom):
		return
	var maintenant: int = Time.get_ticks_msec()
	if maintenant < _muet_jusqu_a:
		return
	if nom == "deplacement" and maintenant - _dernier_ms < ECART_MIN_MS:
		return
	_dernier_ms = maintenant
	for l: AudioStreamPlayer in _lecteurs:
		if not l.playing:
			l.stream = _flux[nom]
			l.play()
			return
