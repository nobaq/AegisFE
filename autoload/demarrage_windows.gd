class_name DemarrageWindows
extends RefCounted
## Lancer AegisFE à l'ouverture de la session Windows, comme une console :
## une valeur « AegisFE » dans HKCU\…\Run (session de l'utilisateur seulement,
## aucun droit administrateur). Proposé seulement pour l'exécutable exporté.

const CLE: String = "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Run"
const NOM: String = "AegisFE"


static func disponible() -> bool:
	return OS.get_name() == "Windows" and OS.has_feature("template")


static func actif() -> bool:
	if not disponible():
		return false
	var sortie: Array = []
	if OS.execute("reg", ["query", CLE, "/v", NOM], sortie, true) != 0:
		return false
	# Une ancienne copie de l'exécutable ailleurs : on considère l'option éteinte.
	return "".join(sortie).to_lower().contains(OS.get_executable_path().replace("/", "\\").to_lower())


## Active ou retire le lancement au démarrage ; renvoie true si c'est fait.
static func definir(active: bool) -> bool:
	if not disponible():
		return false
	var code: int
	if active:
		var exe: String = OS.get_executable_path().replace("/", "\\")
		code = OS.execute("reg", ["add", CLE, "/v", NOM, "/t", "REG_SZ", "/d", "\"%s\"" % exe, "/f"])
	else:
		code = OS.execute("reg", ["delete", CLE, "/v", NOM, "/f"])
	Journal.info("Démarrage avec Windows : %s (code %d)" % ["activé" if active else "retiré", code])
	return code == 0
