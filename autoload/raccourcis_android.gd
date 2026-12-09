class_name RaccourcisAndroid
extends RefCounted
## Raccourcis épinglés (Android 8+) : un jeu posé sur l'écran d'accueil ouvre
## AegisFE directement sur sa fiche. Le raccourci relance l'activité d'AegisFE
## avec l'extra « aegis_jeu » ; principal.gd le lit au démarrage et au retour.
# Tout passe par JavaClassWrapper : pas de module Android à compiler.

const EXTRA: String = "aegis_jeu"
const TAILLE_ICONE: int = 192


static func _activite() -> Object:
	if not Engine.has_singleton("AndroidRuntime"):
		return null
	return Engine.get_singleton("AndroidRuntime").call("getActivity")


static func disponible() -> bool:
	return _activite() != null


## Demande au lanceur d'Android d'épingler le jeu ; renvoie un message pour l'utilisateur.
static func epingler(fiche: Dictionary) -> String:
	var activite: Object = _activite()
	if activite == null:
		return tr_("Les raccourcis n'existent que sur Android.")
	var gestionnaire: Object = activite.call("getSystemService", "shortcut")
	if gestionnaire == null or not bool(gestionnaire.call("isRequestPinShortcutSupported")):
		return tr_("Le lanceur de cet appareil n'accepte pas les raccourcis épinglés.")
	var id_jeu: String = String(fiche["id"])
	var intent: Object = JavaClassWrapper.wrap("android.content.Intent").call("Intent")
	intent.call("setComponent", activite.call("getComponentName"))
	intent.call("setAction", "android.intent.action.VIEW")
	intent.call("putExtra", EXTRA, id_jeu)
	var classe: JavaClass = JavaClassWrapper.wrap("android.content.pm.ShortcutInfo$Builder")
	var constructeur: Object = null
	for nom: String in ["Builder", "ShortcutInfo$Builder"]:
		if constructeur == null and classe != null and classe.has_java_method(nom):
			constructeur = classe.call(nom, activite, "jeu_" + str(hash(id_jeu)))
	if constructeur == null:
		Journal.erreur("Raccourci : ShortcutInfo.Builder inaccessible")
		return tr_("Impossible de créer le raccourci sur cet appareil.")
	var titre: String = String(fiche.get("titre", id_jeu))
	constructeur.call("setShortLabel", titre.left(24))
	constructeur.call("setLongLabel", titre.left(48))
	constructeur.call("setIntent", intent)
	var icone: Object = _icone(fiche)
	if icone != null:
		constructeur.call("setIcon", icone)
	gestionnaire.call("requestPinShortcut", constructeur.call("build"), null)
	Journal.info("Raccourci demandé : %s" % id_jeu)
	return tr_("Confirmez l'ajout de « %s » sur l'écran d'accueil.") % titre


## Jeu demandé par un raccourci (une seule fois), ou "".
static func jeu_demande() -> String:
	var activite: Object = _activite()
	if activite == null:
		return ""
	var intent: Object = activite.call("getIntent")
	if intent == null:
		return ""
	var id: Variant = intent.call("getStringExtra", EXTRA)
	if id == null or String(id).is_empty():
		return ""
	intent.call("removeExtra", EXTRA)
	return String(id)


# Icône carrée : la jaquette (ou l'icône d'AegisFE) centrée sur fond sombre.
static func _icone(fiche: Dictionary) -> Object:
	var image := Image.new()
	var jaquette: String = String((fiche.get("medias", {}) as Dictionary).get("jaquette", ""))
	if jaquette.is_empty() or image.load(Config.chemin_donnees(jaquette)) != OK:
		image = (load("res://images/icone_android_192.png") as Texture2D).get_image()
	image.convert(Image.FORMAT_RGBA8)
	var echelle: float = float(TAILLE_ICONE) / maxf(image.get_width(), image.get_height())
	image.resize(maxi(1, roundi(image.get_width() * echelle)), maxi(1, roundi(image.get_height() * echelle)), Image.INTERPOLATE_LANCZOS)
	var carre := Image.create_empty(TAILLE_ICONE, TAILLE_ICONE, false, Image.FORMAT_RGBA8)
	carre.fill(Color("#0D1520"))
	carre.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), (Vector2i(TAILLE_ICONE, TAILLE_ICONE) - image.get_size()) / 2)
	var chemin: String = OS.get_user_data_dir().path_join("raccourci_icone.png")
	if carre.save_png(chemin) != OK:
		return null
	var bitmap: Object = JavaClassWrapper.wrap("android.graphics.BitmapFactory").call("decodeFile", chemin)
	if bitmap == null:
		return null
	return JavaClassWrapper.wrap("android.graphics.drawable.Icon").call("createWithBitmap", bitmap)


static func tr_(texte: String) -> String:
	return TranslationServer.translate(texte)
