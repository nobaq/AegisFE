class_name TropheesPs3
extends RefCounted
## Trophées PlayStation 3 gagnés dans RPCS3, lus sur le disque (aucun compte en ligne).
## RPCS3 range chaque ensemble dans dev_hdd0/home/<utilisateur>/trophy/<NPWRxxxxx_00>/ :
## TROPCONF.SFM (liste en XML), TROPUSR.DAT (état, binaire grand-boutiste), TROPnnn.PNG.
## Le jeu indique ses ensembles dans PS3_GAME/TROPDIR (dossier ou image ISO).

## Points PSN par type : bronze, argent, or, platine.
const POINTS: Dictionary = {"B": 15, "S": 30, "G": 90, "P": 180}
const TAILLE_SECTEUR: int = 2048
## Secondes entre l'an 1 et 1970 : les dates de la PS3 comptent depuis l'an 1.
const DECALAGE_UNIX_S: int = 62135596800


## Dossiers « trophy » de RPCS3 (un par utilisateur de la console émulée).
static func dossiers_trophees(exe_rpcs3: String) -> PackedStringArray:
	var resultat: PackedStringArray = []
	if exe_rpcs3.is_empty():
		return resultat
	var home: String = exe_rpcs3.get_base_dir().path_join("dev_hdd0/home")
	for utilisateur: String in DirAccess.get_directories_at(home):
		var d: String = home.path_join(utilisateur).path_join("trophy")
		if DirAccess.dir_exists_absolute(d):
			resultat.append(d)
	return resultat


## Identifiants des ensembles de trophées d'un jeu (NPWRxxxxx_00), lus dans PS3_GAME/TROPDIR.
static func ensembles_du_jeu(chemin: String) -> PackedStringArray:
	if DirAccess.dir_exists_absolute(chemin):
		return DirAccess.get_directories_at(chemin.path_join("PS3_GAME/TROPDIR"))
	if chemin.get_extension().to_lower() == "iso":
		return _tropdir_iso(chemin)
	return PackedStringArray()


# Lecture minimale de l'ISO 9660 : racine -> PS3_GAME -> TROPDIR, sans rien extraire.
static func _tropdir_iso(chemin: String) -> PackedStringArray:
	var f := FileAccess.open(chemin, FileAccess.READ)
	if f == null or f.get_length() < 17 * TAILLE_SECTEUR:
		return PackedStringArray()
	f.seek(16 * TAILLE_SECTEUR)
	var pvd: PackedByteArray = f.get_buffer(TAILLE_SECTEUR)
	if pvd[0] != 1 or pvd.slice(1, 6).get_string_from_ascii() != "CD001":
		return PackedStringArray()
	var dossier: Dictionary = {"lba": pvd.decode_u32(156 + 2), "taille": pvd.decode_u32(156 + 10)}
	for nom: String in ["PS3_GAME", "TROPDIR"]:
		dossier = _entree(_lister_iso(f, dossier), nom)
		if dossier.is_empty():
			return PackedStringArray()
	var noms: PackedStringArray = []
	for e: Dictionary in _lister_iso(f, dossier):
		if e["dossier"]:
			noms.append(e["nom"])
	return noms


static func _lister_iso(f: FileAccess, dossier: Dictionary) -> Array[Dictionary]:
	var entrees: Array[Dictionary] = []
	var taille: int = mini(int(dossier["taille"]), 1024 * 1024)
	f.seek(int(dossier["lba"]) * TAILLE_SECTEUR)
	var b: PackedByteArray = f.get_buffer(taille)
	var i: int = 0
	while i < b.size():
		var longueur: int = b[i]
		if longueur == 0:
			# Fin des entrées de ce secteur : on passe au suivant.
			i = (i / TAILLE_SECTEUR + 1) * TAILLE_SECTEUR
			continue
		if i + 33 > b.size():
			break
		var lg_nom: int = b[i + 32]
		var nom: String = b.slice(i + 33, i + 33 + lg_nom).get_string_from_ascii().get_slice(";", 0)
		if lg_nom > 1 or (lg_nom == 1 and b[i + 33] > 1):
			entrees.append({"nom": nom, "lba": b.decode_u32(i + 2), "taille": b.decode_u32(i + 10), "dossier": (b[i + 25] & 2) != 0})
		i += longueur
	return entrees


static func _entree(entrees: Array[Dictionary], nom: String) -> Dictionary:
	for e: Dictionary in entrees:
		if e["dossier"] and String(e["nom"]).to_upper() == nom:
			return e
	return {}


## Progression d'un ensemble : même forme que les succès RetroAchievements
## ({titre, total, obtenus, points_total, points_obtenus, succes: [...]}), ou {} si absent.
static func lire_ensemble(dossier: String) -> Dictionary:
	var conf: PackedByteArray = FileAccess.get_file_as_bytes(dossier.path_join("TROPCONF.SFM"))
	if conf.is_empty():
		return {}
	var etats: Dictionary = lire_etats(FileAccess.get_file_as_bytes(dossier.path_join("TROPUSR.DAT")))
	var titre: String = ""
	var liste: Array[Dictionary] = []
	var xml := XMLParser.new()
	if xml.open_buffer(conf) != OK:
		return {}
	var courant: Dictionary = {}
	var balise: String = ""
	while xml.read() == OK:
		match xml.get_node_type():
			XMLParser.NODE_ELEMENT:
				balise = xml.get_node_name()
				if balise == "trophy":
					var id: int = int(xml.get_named_attribute_value_safe("id"))
					var type: String = xml.get_named_attribute_value_safe("ttype")
					var etat: Dictionary = etats.get(id, {})
					courant = {"id": id, "type": type, "points": int(POINTS.get(type, 0)), "titre": "", "description": "",
						"cache": xml.get_named_attribute_value_safe("hidden") == "yes",
						"obtenu": bool(etat.get("obtenu", false)), "date": String(etat.get("date", "")),
						"badge": dossier.path_join("TROP%03d.PNG" % id), "ordre": id}
					liste.append(courant)
			XMLParser.NODE_TEXT:
				var texte: String = xml.get_node_data().xml_unescape().strip_edges()
				if texte.is_empty():
					continue
				if balise == "title-name" and titre.is_empty():
					titre = texte
				elif balise == "name" and not courant.is_empty():
					courant["titre"] = texte
				elif balise == "detail" and not courant.is_empty():
					courant["description"] = texte
			XMLParser.NODE_ELEMENT_END:
				balise = ""
	var points_total: int = 0
	var points_obtenus: int = 0
	var obtenus: int = 0
	for t: Dictionary in liste:
		points_total += int(t["points"])
		if t["obtenu"]:
			obtenus += 1
			points_obtenus += int(t["points"])
		elif t["cache"]:
			# Trophée caché pas encore gagné : on ne révèle rien.
			t["titre"] = TranslationServer.translate("Trophée caché")
			t["description"] = ""
	liste.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		if x["obtenu"] != y["obtenu"]:
			return x["obtenu"]
		if x["obtenu"]:
			return String(x["date"]) > String(y["date"])
		return int(x["ordre"]) < int(y["ordre"]))
	return {"titre": titre, "total": liste.size(), "obtenus": obtenus,
		"points_total": points_total, "points_obtenus": points_obtenus, "succes": liste,
		"icone": dossier.path_join("ICON0.PNG")}


## TROPUSR.DAT -> {id du trophée: {obtenu, date}} ; table de type 6 (états).
static func lire_etats(d: PackedByteArray) -> Dictionary:
	var etats: Dictionary = {}
	if d.size() < 48 or _u32(d, 0) != 0x818F54AD:
		return etats
	var nb_tables: int = _u32(d, 8)
	for t: int in nb_tables:
		var h: int = 48 + t * 32
		if h + 32 > d.size():
			break
		if _u32(d, h) != 6:
			continue
		var pas: int = _u32(d, h + 4) + 16
		var nombre: int = _u32(d, h + 12)
		var debut: int = int(_u64(d, h + 16))
		for i: int in nombre:
			var o: int = debut + i * pas
			if o + 0x28 > d.size():
				break
			var obtenu: bool = _u32(d, o + 0x14) == 1
			var date: String = ""
			var tick: int = _u64(d, o + 0x20)
			if obtenu and tick > 0:
				date = Time.get_datetime_string_from_unix_time(tick / 1000000 - DECALAGE_UNIX_S, true)
			etats[_u32(d, o + 0x10)] = {"obtenu": obtenu, "date": date}
	return etats


static func _u32(d: PackedByteArray, o: int) -> int:
	return (d[o] << 24) | (d[o + 1] << 16) | (d[o + 2] << 8) | d[o + 3]


static func _u64(d: PackedByteArray, o: int) -> int:
	return (_u32(d, o) << 32) | _u32(d, o + 4)


## Tous les ensembles de trophées d'un jeu présents dans RPCS3 (bloquant : hors fil principal).
static func progression(chemin_jeu: String, exe_rpcs3: String) -> Array[Dictionary]:
	var resultats: Array[Dictionary] = []
	var dossiers: PackedStringArray = dossiers_trophees(exe_rpcs3)
	for ensemble: String in ensembles_du_jeu(chemin_jeu):
		for racine: String in dossiers:
			var p: Dictionary = lire_ensemble(racine.path_join(ensemble))
			if not p.is_empty():
				resultats.append(p)
				break
	return resultats
