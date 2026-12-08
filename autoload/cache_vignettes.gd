class_name CacheVignettes
extends RefCounted
## Vignettes des grilles regroupées dans un seul fichier par dossier de médias et
## par palier (cache/vignettes/<palier>/<dossier>.paquet), avec son index JSON.
## Sur un disque exFAT, chaque petit fichier occupe au moins 256 Ko : 1 000
## vignettes de 18 Ko en prenaient 250 Mo. Appelé depuis plusieurs fils à la
## fois, d'où le verrou ; le décodage, lui, se fait hors du verrou.

const VERSION: int = 1
## L'index est réécrit toutes les N vignettes ajoutées, et à la fermeture.
const ENREGISTRER_TOUS_LES: int = 25
## Au-delà, la place perdue par les vignettes refaites justifie de repartir de zéro.
const PERTE_MAX: int = 1024 * 1024

var _racine: String
var _verrou := Mutex.new()
## nom du paquet -> {fichier: FileAccess, index: {clé: [début, taille, date source]}, perdus, modifs}
var _paquets: Dictionary = {}


func _init(racine: String) -> void:
	_racine = racine


func racine() -> String:
	return _racine


## Paquet d'une image : un par dossier de médias (une console, un type) et par palier.
static func nom_paquet(relatif: String, palier: int) -> String:
	return "%d/%s" % [palier, relatif.get_base_dir().replace("/", "_").validate_filename()]


## Octets de la vignette, ou vide si elle manque ou si la source est plus récente.
func lire(paquet: String, cle: String, date_source: int) -> PackedByteArray:
	var resultat := PackedByteArray()
	_verrou.lock()
	var p: Dictionary = _ouvrir(paquet)
	var entree: Variant = (p["index"] as Dictionary).get(cle)
	if p["fichier"] != null and entree is Array and int(entree[2]) >= date_source:
		var f: FileAccess = p["fichier"]
		f.seek(int(entree[0]))
		resultat = f.get_buffer(int(entree[1]))
	_verrou.unlock()
	return resultat


## Ajoute (ou remplace) une vignette ; l'ancienne version devient de la place perdue.
func ecrire(paquet: String, cle: String, date_source: int, octets: PackedByteArray) -> void:
	if octets.is_empty():
		return
	_verrou.lock()
	var p: Dictionary = _ouvrir(paquet)
	var f: FileAccess = p["fichier"]
	if f != null:
		var ancienne: Variant = (p["index"] as Dictionary).get(cle)
		if ancienne is Array:
			p["perdus"] = int(p["perdus"]) + int(ancienne[1])
		f.seek_end()
		var debut: int = f.get_position()
		f.store_buffer(octets)
		p["index"][cle] = [debut, octets.size(), date_source]
		p["modifs"] = int(p["modifs"]) + 1
		if int(p["modifs"]) >= ENREGISTRER_TOUS_LES:
			_enregistrer_index(paquet, p)
	_verrou.unlock()


## Enregistre les index et ferme les fichiers (fermeture de l'appli, changement de dossier).
func fermer() -> void:
	_verrou.lock()
	for paquet: String in _paquets:
		var p: Dictionary = _paquets[paquet]
		if p["fichier"] == null:
			continue
		if int(p["modifs"]) > 0:
			_enregistrer_index(paquet, p)
		(p["fichier"] as FileAccess).close()
	_paquets.clear()
	_verrou.unlock()


func _chemin(paquet: String, extension: String) -> String:
	return _racine.path_join(paquet + extension)


# À appeler sous le verrou.
func _ouvrir(paquet: String) -> Dictionary:
	if _paquets.has(paquet):
		return _paquets[paquet]
	var donnees: String = _chemin(paquet, ".paquet")
	var chemin_index: String = _chemin(paquet, ".index.json")
	var index: Dictionary = {}
	var perdus: int = 0
	var f: FileAccess = null
	var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(chemin_index)) if FileAccess.file_exists(chemin_index) else null
	if lu is Dictionary and int(lu.get("version", 0)) == VERSION and FileAccess.file_exists(donnees):
		f = FileAccess.open(donnees, FileAccess.READ_WRITE)
		index = lu.get("vignettes", {}) if lu.get("vignettes") is Dictionary else {}
		perdus = int(lu.get("perdus", 0))
		if f != null and perdus > PERTE_MAX and perdus * 2 > f.get_length():
			f.close()
			f = null
	if f == null:
		# Pas de paquet valide (premier passage, index perdu, trop de place perdue) :
		# on repart d'un paquet vide, les vignettes se refont à l'affichage.
		DirAccess.make_dir_recursive_absolute(donnees.get_base_dir())
		f = FileAccess.open(donnees, FileAccess.WRITE_READ)
		index = {}
		perdus = 0
	else:
		# Arrêt brutal : l'index peut citer des octets jamais écrits.
		var longueur: int = f.get_length()
		for cle: String in index.keys():
			var e: Variant = index[cle]
			if not e is Array or (e as Array).size() < 3 or int(e[0]) + int(e[1]) > longueur:
				index.erase(cle)
	var p: Dictionary = {"fichier": f, "index": index, "perdus": perdus, "modifs": 0}
	_paquets[paquet] = p
	return p


# À appeler sous le verrou. Les données sont écrites sur le disque avant l'index.
func _enregistrer_index(paquet: String, p: Dictionary) -> void:
	(p["fichier"] as FileAccess).flush()
	var f := FileAccess.open(_chemin(paquet, ".index.json"), FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"version": VERSION, "perdus": p["perdus"], "vignettes": p["index"]}))
	f.close()
	p["modifs"] = 0
