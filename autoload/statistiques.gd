class_name Statistiques
extends RefCounted
## Calcul des statistiques d'un profil à partir de son historique de sessions
## et du temps de jeu total de chaque fiche. Sans effet de bord (testé à part).
# Les dates des sessions sont des chaînes locales « AAAA-MM-JJTHH:MM:SS » :
# on les lit comme si elles étaient UTC, ce qui garde jours et semaines justes.

const SEMAINES: int = 8
const MOIS: Array[String] = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]


static func _jour(date: String) -> int:
	return floori(Time.get_unix_time_from_datetime_string(date) / 86400.0)


## aujourdhui : « AAAA-MM-JJ… » (date locale du jour).
static func calculer(sessions: Array, fiches: Array, aujourdhui: String) -> Dictionary:
	var jour_actuel: int = _jour(aujourdhui.left(10) + "T12:00:00")
	# Lundi de la semaine en cours (le 1er janvier 1970 était un jeudi).
	var lundi: int = jour_actuel - posmod(jour_actuel + 3, 7)
	var semaines: Array[int] = []
	semaines.resize(SEMAINES)
	semaines.fill(0)
	var jours: Dictionary = {}
	var annee: String = aujourdhui.left(4)
	var annee_s: int = 0
	var annee_sessions: int = 0
	var annee_jeux: Dictionary = {}
	var annee_mois: Dictionary = {}
	for s: Variant in sessions:
		if not s is Dictionary:
			continue
		var date: String = String(s.get("date", ""))
		var duree: int = int(s.get("duree_s", 0))
		if date.length() < 10 or duree <= 0:
			continue
		var j: int = _jour(date)
		jours[j] = true
		var rang: int = floori((lundi - j) / 7.0) + 1 if j < lundi else 0
		if rang >= 0 and rang < SEMAINES:
			semaines[SEMAINES - 1 - rang] += duree
		if date.begins_with(annee):
			annee_s += duree
			annee_sessions += 1
			var id: String = String(s.get("jeu", ""))
			annee_jeux[id] = int(annee_jeux.get(id, 0)) + duree
			var mois: int = date.substr(5, 2).to_int()
			annee_mois[mois] = int(annee_mois.get(mois, 0)) + duree

	# Séries : jours consécutifs avec au moins une partie.
	var liste_jours: Array = jours.keys()
	liste_jours.sort()
	var meilleure: int = 0
	var courante: int = 0
	var precedent: int = -10
	for j: int in liste_jours:
		courante = courante + 1 if j == precedent + 1 else 1
		meilleure = maxi(meilleure, courante)
		precedent = j
	# Série en cours : elle tient si l'on a joué aujourd'hui ou hier.
	var serie: int = courante if not liste_jours.is_empty() and int(liste_jours[-1]) >= jour_actuel - 1 else 0

	# Totaux par console et jeux les plus joués : temps de jeu des fiches.
	var par_console: Dictionary = {}
	var classement: Array = []
	var total: int = 0
	for f: Variant in fiches:
		var t: int = int(f.get("temps_jeu_s", 0))
		if t <= 0:
			continue
		total += t
		var console: String = String(f["id"]).get_slice("/", 0)
		par_console[console] = int(par_console.get(console, 0)) + t
		classement.append([String(f["id"]), t])
	classement.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])

	var prefere: String = ""
	for id: String in annee_jeux:
		if prefere.is_empty() or annee_jeux[id] > annee_jeux[prefere]:
			prefere = id
	var mois_fort: int = 0
	for m: int in annee_mois:
		if mois_fort == 0 or annee_mois[m] > annee_mois[mois_fort]:
			mois_fort = m
	return {
		"total_s": total, "semaines": semaines, "cette_semaine_s": semaines[SEMAINES - 1],
		"serie": serie, "meilleure_serie": meilleure, "jours_joues": jours.size(),
		"par_console": par_console, "plus_joues": classement.slice(0, 10),
		"annee": {"annee": annee.to_int(), "secondes": annee_s, "sessions": annee_sessions,
			"jeux": annee_jeux.size(), "jeu_prefere": prefere, "mois": mois_fort},
	}
