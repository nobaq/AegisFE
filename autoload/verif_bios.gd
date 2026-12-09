class_name VerifBios
extends RefCounted
## Vérification des BIOS par console (data/bios.json) : reconnu par son
## empreinte MD5, présent sans empreinte connue, ou manquant.
# Lecture seule : les BIOS de l'utilisateur ne sont jamais modifiés. Aucune
# dépendance à l'arbre de scènes : utilisable hors du fil principal.

const FICHIER: String = "res://data/bios.json"
## Au-delà, un fichier n'est pas un BIOS : inutile d'en calculer l'empreinte.
const TAILLE_MAX: int = 16 * 1024 * 1024

static var _catalogue: Dictionary = {}


static func catalogue() -> Dictionary:
	if _catalogue.is_empty():
		var lu: Variant = Fichiers.lire_json(FICHIER)
		if lu is Dictionary:
			for cle: String in lu:
				if not cle.begins_with("_") and lu[cle] is Dictionary:
					_catalogue[cle] = lu[cle]
	return _catalogue


## Consoles du catalogue parmi « consoles », dans l'ordre donné.
static func consoles_concernees(consoles: Array[String]) -> Array[String]:
	var resultat: Array[String] = []
	for c: String in consoles:
		if catalogue().has(c):
			resultat.append(c)
	return resultat


## État du BIOS d'une console : {etat: "reconnu" | "present" | "manquant",
## detail (nom reconnu ou fichier trouvé), fichier, obligatoire, aide}.
static func verifier(console: String, dossier_bios: String) -> Dictionary:
	var regle: Dictionary = catalogue().get(console, {})
	var resultat: Dictionary = {
		"etat": "manquant", "detail": "", "fichier": "",
		"obligatoire": bool(regle.get("obligatoire", false)), "aide": String(regle.get("aide", "")),
	}
	if regle.is_empty() or dossier_bios.is_empty():
		return resultat
	var md5: Dictionary = regle.get("md5", {})
	var noms: Array = (regle.get("noms", []) as Array).map(func(n: Variant) -> String: return String(n).to_lower())
	var taille: int = int(regle.get("taille", 0))
	for dossier: String in dossiers_candidats(dossier_bios, regle.get("dossiers", [])):
		for nom: String in DirAccess.get_files_at(dossier):
			var chemin: String = dossier.path_join(nom)
			var f := FileAccess.open(chemin, FileAccess.READ)
			if f == null:
				continue
			var longueur: int = f.get_length()
			f.close()
			if longueur <= 0 or longueur > TAILLE_MAX:
				continue
			var par_nom: bool = nom.to_lower() in noms
			var par_taille: bool = taille > 0 and longueur == taille and nom.get_extension().to_lower() in ["bin", "rom"]
			if not md5.is_empty() or par_nom or par_taille:
				var empreinte: String = FileAccess.get_md5(chemin)
				if md5.has(empreinte):
					return resultat.merged({"etat": "reconnu", "detail": String(md5[empreinte]), "fichier": chemin}, true)
			if (par_nom or par_taille) and resultat["etat"] == "manquant":
				resultat.merge({"etat": "present", "detail": nom, "fichier": chemin}, true)
	return resultat


## Dossiers où chercher : celui des BIOS, ses sous-dossiers au nom de la
## console, et les dossiers voisins de ce nom (BIOS rangés par console).
static func dossiers_candidats(dossier_bios: String, noms: Array) -> Array[String]:
	var resultat: Array[String] = []
	var racines: Array[String] = [dossier_bios, dossier_bios.get_base_dir()]
	for racine: String in racines:
		if racine == dossier_bios and DirAccess.dir_exists_absolute(racine) and not racine in resultat:
			resultat.append(racine)
		for nom: Variant in noms:
			for reel: String in _sous_dossiers(racine):
				if reel.to_lower() == String(nom).to_lower():
					var chemin: String = racine.path_join(reel)
					if not chemin in resultat:
						resultat.append(chemin)
	return resultat


static func _sous_dossiers(dossier: String) -> PackedStringArray:
	if dossier.is_empty() or not DirAccess.dir_exists_absolute(dossier):
		return PackedStringArray()
	return DirAccess.get_directories_at(dossier)
