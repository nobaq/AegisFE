class_name Synchro
extends RefCounted
## Synchronisation PC ↔ Android par un dossier partagé (OneDrive, Google Drive,
## Syncthing, carte SD…). Chaque appareil y dépose AegisFE/<appareil>.json avec
## ses profils, favoris, statuts et SON PROPRE temps de jeu ; il lit ceux des
## autres et additionne. Aucun serveur, aucun compte.
# Le temps de jeu se compte par appareil pour ne jamais compter deux fois une
# même partie ; favori et statut suivent le changement le plus récent (« maj »).
# Les profils se retrouvent par leur nom.

const SOUS_DOSSIER: String = "AegisFE"
const ETAT: String = "synchro.json"
const VERSION: int = 1


## Synchronise maintenant ; renvoie un message pour l'utilisateur.
static func synchroniser() -> String:
	var dossier: String = Config.dossier_synchro
	if dossier.is_empty():
		return tr_("Choisissez d'abord un dossier partagé.")
	if not Profils.gere():
		return tr_("Les réglages de démonstration ne se synchronisent pas.")
	var partage: String = dossier.path_join(SOUS_DOSSIER)
	if DirAccess.make_dir_recursive_absolute(partage) != OK and not DirAccess.dir_exists_absolute(partage):
		return tr_("Dossier partagé inaccessible : %s") % dossier
	var moi: String = Config.identifiant_appareil()

	# Fichiers des autres appareils.
	var autres: Dictionary = {}
	for nom_fichier: String in DirAccess.get_files_at(partage):
		if nom_fichier.get_extension() != "json" or nom_fichier.get_basename() == moi:
			continue
		var lu: Variant = Fichiers.lire_json(partage.path_join(nom_fichier))
		if lu is Dictionary and lu.get("profils") is Dictionary:
			autres[nom_fichier.get_basename()] = lu

	var etat: Dictionary = {}
	var etat_lu: Variant = Fichiers.lire_json(Config.chemin_donnees(ETAT))
	if etat_lu is Dictionary:
		etat = etat_lu
	var deja_tous: Dictionary = etat.get("deja", {})

	# Profils connus ailleurs mais pas ici : créés, avec leur couleur.
	var crees: int = 0
	for fichier: Dictionary in autres.values():
		for p: Variant in (fichier["profils"] as Dictionary).values():
			if p is Dictionary and Profils.id_par_nom(String(p.get("nom", ""))).is_empty():
				var id: String = Profils.creer(String(p["nom"]))
				if not id.is_empty():
					crees += 1
					if String(p.get("couleur", "")).begins_with("#"):
						Profils.definir_couleur(id, String(p["couleur"]))

	var export: Dictionary = {}
	var modifies: int = 0
	for profil: Dictionary in Profils.profils():
		var cle: String = String(profil["nom"]).strip_edges().to_lower()
		var locales: Dictionary = Profils.donnees_de(profil["id"])
		var deja: Dictionary = {}
		var leurs: Dictionary = {}
		for appareil: String in deja_tous:
			deja[appareil] = (deja_tous[appareil] as Dictionary).get(cle, {})
		for appareil: String in autres:
			var p: Variant = (autres[appareil]["profils"] as Dictionary).get(cle)
			leurs[appareil] = p.get("jeux", {}) if p is Dictionary else {}
		var r: Dictionary = fusionner(locales, deja, leurs)
		if r["donnees"] != locales:
			modifies += 1
			Profils.remplacer_donnees(profil["id"], r["donnees"])
		for appareil: String in r["deja"]:
			if not deja_tous.has(appareil):
				deja_tous[appareil] = {}
			deja_tous[appareil][cle] = r["deja"][appareil]
		# Sessions (statistiques) : chacun dépose les siennes et reprend celles des autres.
		var leurs_sessions: Dictionary = {}
		for appareil: String in autres:
			var p: Variant = (autres[appareil]["profils"] as Dictionary).get(cle)
			leurs_sessions[appareil] = p.get("sessions", []) if p is Dictionary else []
		var rs: Dictionary = fusionner_sessions(Profils.sessions(profil["id"]), leurs_sessions)
		if rs["liste"].size() != Profils.sessions(profil["id"]).size():
			Profils.remplacer_sessions(profil["id"], rs["liste"])
		export[cle] = {"nom": profil["nom"], "couleur": profil.get("couleur", ""), "jeux": r["export"], "sessions": rs["export"]}

	var a_moi: Dictionary = {"version": VERSION, "appareil": moi, "nom": OS.get_model_name(),
		"date": Time.get_datetime_string_from_system(), "profils": export}
	if not Fichiers.ecrire_json(partage.path_join(moi + ".json"), a_moi):
		return tr_("Écriture impossible dans le dossier partagé : %s") % partage
	etat["deja"] = deja_tous
	etat["derniere"] = Time.get_datetime_string_from_system()
	Fichiers.ecrire_json(Config.chemin_donnees(ETAT), etat)
	Journal.info("Synchronisation : %d autre(s) appareil(s), %d profil(s) mis à jour, %d créé(s)" % [autres.size(), modifies, crees])
	if autres.is_empty():
		return tr_("Progression déposée dans le dossier partagé. Aucun autre appareil pour l'instant.")
	return tr_("Synchronisé avec %d autre(s) appareil(s) : %d profil(s) mis à jour, %d créé(s).") % [autres.size(), modifies, crees]


static func derniere() -> String:
	var lu: Variant = Fichiers.lire_json(Config.chemin_donnees(ETAT))
	return String(lu.get("derniere", "")) if lu is Dictionary else ""


## Cœur de la fusion, sans fichiers (testé à part).
## locales : jeu -> {favori, statut, temps_jeu_s, derniere_session, maj} (totaux de cet appareil)
## deja : appareil -> {jeu -> temps} déjà additionné ici lors de la synchro précédente
## leurs : appareil -> {jeu -> {temps, favori, statut, maj, derniere_session}}
## Renvoie {donnees, deja, export}.
static func fusionner(locales: Dictionary, deja: Dictionary, leurs: Dictionary) -> Dictionary:
	var jeux: Dictionary = {}
	for j: String in locales:
		jeux[j] = true
	for appareil: String in leurs:
		for j: String in leurs[appareil]:
			jeux[j] = true

	var donnees: Dictionary = {}
	var export: Dictionary = {}
	var nouveau_deja: Dictionary = deja.duplicate(true)
	for appareil: String in leurs:
		nouveau_deja[appareil] = {}
	for j: String in jeux:
		var ici: Dictionary = locales.get(j, {})
		# Temps joué sur cet appareil = total d'ici moins ce qui venait des autres.
		var deja_compte: int = 0
		for appareil: String in deja:
			deja_compte += int((deja[appareil] as Dictionary).get(j, 0))
		var mien: int = maxi(0, int(ici.get("temps_jeu_s", 0)) - deja_compte)
		var total: int = mien
		# Appareil dont le fichier a disparu : son temps reste compté.
		for appareil: String in deja:
			if not leurs.has(appareil):
				total += int((deja[appareil] as Dictionary).get(j, 0))
		var favori: bool = bool(ici.get("favori", false))
		var statut: String = String(ici.get("statut", "jamais"))
		var note: int = int(ici.get("note", 0))
		var avis: String = String(ici.get("avis", ""))
		var maj: int = int(ici.get("maj", 0))
		var session: String = String(ici.get("derniere_session", "")) if ici.get("derniere_session") != null else ""
		for appareil: String in leurs:
			var la: Variant = (leurs[appareil] as Dictionary).get(j)
			if not la is Dictionary:
				# Ce jeu n'est plus chez lui : on garde ce qu'il avait apporté.
				var ancien: int = int((deja.get(appareil, {}) as Dictionary).get(j, 0))
				total += ancien
				if ancien > 0:
					nouveau_deja[appareil][j] = ancien
				continue
			var t: int = int(la.get("temps", 0))
			total += t
			if t > 0:
				nouveau_deja[appareil][j] = t
			if int(la.get("maj", 0)) > maj:
				maj = int(la["maj"])
				favori = bool(la.get("favori", false))
				statut = String(la.get("statut", "jamais"))
				note = int(la.get("note", 0))
				avis = String(la.get("avis", ""))
			var s: String = String(la.get("derniere_session", "")) if la.get("derniere_session") != null else ""
			if s > session:
				session = s
		var entree: Dictionary = {}
		if favori:
			entree["favori"] = true
		if statut != "jamais":
			entree["statut"] = statut
		if note > 0:
			entree["note"] = note
		if not avis.is_empty():
			entree["avis"] = avis
		if total > 0:
			entree["temps_jeu_s"] = total
		if not session.is_empty():
			entree["derniere_session"] = session
		if maj > 0:
			entree["maj"] = maj
		# État de reprise : un chemin propre à cet appareil, jamais partagé.
		if not String(ici.get("etat_reprise", "")).is_empty():
			entree["etat_reprise"] = ici["etat_reprise"]
		if not entree.is_empty():
			donnees[j] = entree
		var sortie: Dictionary = {"temps": mien, "favori": favori, "statut": statut, "maj": maj, "note": note, "avis": avis}
		if not session.is_empty():
			sortie["derniere_session"] = session
		if mien > 0 or favori or statut != "jamais" or maj > 0:
			export[j] = sortie
	return {"donnees": donnees, "deja": nouveau_deja, "export": export}


static func tr_(texte: String) -> String:
	return TranslationServer.translate(texte)


## Sessions : « locales » (celles d'ici, et celles déjà reprises des autres,
## marquées « appareil ») ; « leurs » : appareil -> ses propres sessions.
## Renvoie {liste: tout, dans l'ordre chronologique ; export: les nôtres seules}.
static func fusionner_sessions(locales: Array, leurs: Dictionary) -> Dictionary:
	var export: Array = []
	var vues: Dictionary = {}
	var liste: Array = []
	for s: Variant in locales:
		if not s is Dictionary:
			continue
		liste.append(s)
		vues[_cle_session(s, String(s.get("appareil", "")))] = true
		if String(s.get("appareil", "")).is_empty():
			export.append(s)
	for appareil: String in leurs:
		for s: Variant in leurs[appareil]:
			if not s is Dictionary:
				continue
			var cle: String = _cle_session(s, appareil)
			if vues.has(cle):
				continue
			vues[cle] = true
			var copie: Dictionary = (s as Dictionary).duplicate()
			copie["appareil"] = appareil
			liste.append(copie)
	liste.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a.get("date", "")) < String(b.get("date", "")))
	return {"liste": liste, "export": export}


static func _cle_session(s: Dictionary, appareil: String) -> String:
	return "%s|%s|%s" % [appareil, s.get("jeu", ""), s.get("date", "")]
