class_name Manette
extends RefCounted
## Manette commune : un seul réglage pour AegisFE et les émulateurs.
## - le style des boutons affichés (Xbox, PlayStation, Nintendo), deviné d'après
##   le nom de la manette ou choisi ;
## - la manette du joueur 1, appliquée aux émulateurs qui décrivent une règle
##   « manette » dans data/emulateurs_<systeme>.json.
# Godot et les émulateurs passent tous deux par SDL : l'ordre des manettes est le même.

const STYLES: Array[String] = ["auto", "xbox", "playstation", "nintendo"]
## Libellés des boutons sud, est, nord (ui_accept, ui_cancel, recherche).
const LIBELLES: Dictionary = {
	"xbox": ["A", "B", "Y"],
	"playstation": ["✕", "○", "△"],
	"nintendo": ["B", "A", "X"],
}


## Manettes branchées : [{index, nom}].
static func branchees() -> Array[Dictionary]:
	var liste: Array[Dictionary] = []
	for i: int in Input.get_connected_joypads():
		liste.append({"index": i, "nom": Input.get_joy_name(i)})
	return liste


## Manette du joueur 1 : celle choisie si elle est branchée, sinon la première.
static func joueur1() -> int:
	var branchees_idx: Array[int] = Input.get_connected_joypads()
	if Config.manette_joueur1 in branchees_idx:
		return Config.manette_joueur1
	return branchees_idx[0] if not branchees_idx.is_empty() else 0


## Famille d'une manette d'après son nom.
static func style_du_nom(nom: String) -> String:
	var n: String = nom.to_lower()
	for mot: String in ["ps3", "ps4", "ps5", "dualshock", "dualsense", "playstation", "sony"]:
		if n.contains(mot):
			return "playstation"
	for mot: String in ["nintendo", "switch", "pro controller", "joy-con", "joycon"]:
		if n.contains(mot):
			return "nintendo"
	return "xbox"


static func style() -> String:
	if Config.style_boutons != "auto" and LIBELLES.has(Config.style_boutons):
		return Config.style_boutons
	var b: Array[Dictionary] = branchees()
	return style_du_nom(Input.get_joy_name(joueur1())) if not b.is_empty() else "xbox"


## [sud, est, nord] dans le style en cours.
static func libelles() -> Array:
	return LIBELLES[style()]


# --- Émulateurs ---
# Règle « manette » : {ini, section, motif, remplacement, reglages: [{section, cle, valeur}]}.
# Dans la section, chaque valeur qui correspond au motif (expression régulière)
# est réécrite avec le remplacement ({manette} = numéro de la manette du joueur 1).

## Applique la manette du joueur 1 à chaque émulateur installé ; renvoie un message.
static func appliquer_aux_emulateurs() -> String:
	var manette: int = joueur1()
	var faits: PackedStringArray = []
	var vus: Dictionary = {}
	for console: String in Bibliotheque.consoles():
		for profil: String in Lanceur.profils(console):
			var regle: Variant = Lanceur.regle(console, profil, "manette")
			if not regle is Dictionary:
				continue
			var exe: String = Lanceur.trouver_executable(console, profil)
			if exe.is_empty():
				continue
			var ini: String = String(regle.get("ini", "")).replace("{exe_dossier}", exe.get_base_dir().replace("\\", "/"))
			if vus.has(ini) or not FileAccess.file_exists(ini):
				continue
			vus[ini] = true
			var ok: bool = reecrire_section(ini, String(regle.get("section", "")), String(regle.get("motif", "")),
				String(regle.get("remplacement", "")).replace("{manette}", str(manette)))
			for r: Variant in regle.get("reglages", []):
				if r is Dictionary:
					ok = Fichiers.ecrire_ini(ini, String(r["section"]), String(r["cle"]), String(r["valeur"]).replace("{manette}", str(manette))) and ok
			if ok:
				faits.append(Lanceur.nom_profil(console, profil))
			else:
				Journal.erreur("Manette non appliquée : %s" % ini)
	if faits.is_empty():
		return TranslationServer.translate("Aucun émulateur installé à régler.")
	Journal.info("Manette %d appliquée à : %s" % [manette, ", ".join(faits)])
	return TranslationServer.translate("Manette %d appliquée à : %s.") % [manette + 1, ", ".join(faits)]


## Réécrit les valeurs d'une section .ini qui correspondent au motif ; garde le
## reste du fichier tel quel (ordre, commentaires, fins de ligne).
static func reecrire_section(chemin: String, section: String, motif: String, remplacement: String) -> bool:
	if motif.is_empty():
		return true
	var texte: String = FileAccess.get_file_as_string(chemin)
	if texte.is_empty():
		return false
	var crlf: bool = texte.contains("\r\n")
	var lignes: PackedStringArray = texte.replace("\r\n", "\n").split("\n")
	var re := RegEx.create_from_string(motif)
	var dedans: bool = false
	for i: int in lignes.size():
		var l: String = lignes[i]
		var t: String = l.strip_edges()
		if t.begins_with("[") and t.ends_with("]"):
			dedans = t == "[%s]" % section
			continue
		var egal: int = l.find("=")
		if dedans and egal > 0:
			lignes[i] = l.left(egal + 1) + re.sub(l.substr(egal + 1), remplacement, true)
	var sortie: String = "\n".join(lignes)
	if crlf:
		sortie = sortie.replace("\n", "\r\n")
	if sortie == texte:
		return true
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(sortie)
	f.close()
	return true
