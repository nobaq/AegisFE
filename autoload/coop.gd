class_name Coop
extends RefCounted
## Jeu jouable à deux en coopération sur le même écran ?
## ScreenScraper donne le nombre de joueurs mais pas le mode (ensemble ou chacun
## son tour) : on en déduit « coop probable » avec le genre, et l'utilisateur
## confirme ou corrige sur la fiche (champ « coop » : true / false).

const CONFIRMEE: String = "confirmee"
const PROBABLE: String = "probable"
const NON: String = ""

# Genres où l'on joue en général ensemble, du même côté.
const GENRES_COOP: PackedStringArray = ["beat'em all", "shoot'em up", "tir", "action", "aventure",
	"jeu de rôles", "plateforme", "run and gun", "action-aventure"]


## Nombre maximal de joueurs (« 1-4 » → 4, « 8+ » → 8, « » → 1).
static func joueurs_max(joueurs: String) -> int:
	var maxi_j: int = 1
	for morceau: String in joueurs.replace("+", "").split("-"):
		if morceau.strip_edges().is_valid_int():
			maxi_j = maxi(maxi_j, int(morceau.strip_edges()))
	return maxi_j


## CONFIRMEE, PROBABLE ou NON.
static func etat(fiche: Dictionary) -> String:
	var choix: Variant = fiche.get("coop")
	if choix is bool:
		return CONFIRMEE if choix else NON
	if joueurs_max(String(fiche.get("joueurs", ""))) < 2:
		return NON
	var genre: String = String(fiche.get("genre", "")).to_lower()
	for g: String in GENRES_COOP:
		if genre.contains(g):
			return PROBABLE
	return NON


## Libellé du badge, ou "" s'il n'y en a pas.
static func libelle(fiche: Dictionary) -> String:
	match etat(fiche):
		CONFIRMEE:
			return TranslationServer.translate("Coop à 2")
		PROBABLE:
			return TranslationServer.translate("Coop à 2 ?")
	return ""
