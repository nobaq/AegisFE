extends Node
## Compose les musiques d'ambiance d'AegisFE par synthèse (aucun échantillon
## extérieur : œuvre originale du projet, libre de droits).
## Usage : Godot --headless --path . res://outils/generer_musiques.tscn -- <dossier de sortie>
## Produit des .wav en boucle parfaite, à convertir en .ogg avec ffmpeg.

const FREQ: int = 22050

# Accords en demi-tons au-dessus de la tonique (la tonique est en Hz).
const MORCEAUX: Dictionary = {
	# Thème du musée : ré majeur, lent et chaleureux.
	"menu": {"tonique": 146.83, "duree_accord": 5.0, "accords": [[0, 4, 7, 11], [-3, 0, 4, 7], [-7, -3, 0, 4], [-5, -1, 2, 7], [0, 4, 7, 14], [-3, 0, 7, 11], [-7, -3, 2, 4], [-5, 0, 2, 7]], "cloches": 0.55, "pas_cloche": 1.25, "graine": 11, "brillance": 0.25},
	# Nintendo : fa majeur, plus clair, cloches plus fréquentes.
	"nintendo": {"tonique": 174.61, "duree_accord": 4.0, "accords": [[0, 4, 7, 9], [5, 9, 12, 16], [-3, 0, 4, 7], [-5, 2, 5, 11], [0, 4, 7, 14], [5, 9, 12, 14], [2, 5, 9, 12], [-5, -1, 2, 7]], "cloches": 0.7, "pas_cloche": 0.75, "graine": 23, "brillance": 0.2},
	# PlayStation : la mineur, profond et feutré.
	"playstation": {"tonique": 110.0, "duree_accord": 6.0, "accords": [[0, 3, 7, 14], [-4, 0, 3, 7], [3, 7, 10, 14], [-2, 2, 5, 10], [0, 3, 7, 10], [-4, 0, 7, 11], [5, 8, 12, 15], [-5, -2, 2, 7]], "cloches": 0.4, "pas_cloche": 1.5, "graine": 37, "brillance": 0.15},
	# SEGA : mi dorien, plus rythmé.
	"sega": {"tonique": 164.81, "duree_accord": 4.0, "accords": [[0, 3, 7, 10], [5, 9, 12, 14], [0, 3, 7, 14], [-2, 2, 5, 9], [0, 3, 7, 10], [5, 9, 12, 16], [3, 7, 10, 14], [-2, 2, 5, 12]], "cloches": 0.65, "pas_cloche": 0.5, "graine": 53, "brillance": 0.35},
	# Arcade : do mineur, timbre plus « synthé ».
	"arcade": {"tonique": 130.81, "duree_accord": 4.0, "accords": [[0, 3, 7, 10], [-4, 0, 3, 8], [-7, -4, 0, 3], [-5, -1, 2, 7], [0, 3, 7, 15], [-4, 0, 3, 10], [-2, 2, 5, 10], [-5, -1, 2, 5]], "cloches": 0.6, "pas_cloche": 0.5, "graine": 71, "brillance": 0.5},
}


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var sortie: String = args[0] if not args.is_empty() else ProjectSettings.globalize_path("res://musique")
	DirAccess.make_dir_recursive_absolute(sortie)
	for nom: String in MORCEAUX:
		var t0: int = Time.get_ticks_msec()
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = FREQ
		wav.data = composer(MORCEAUX[nom])
		wav.save_to_wav(sortie.path_join(nom + ".wav"))
		print("%s : %d ms" % [nom, Time.get_ticks_msec() - t0])
	get_tree().quit()


static func _note(tonique: float, demi_tons: float) -> float:
	return tonique * pow(2.0, demi_tons / 12.0)


static func composer(m: Dictionary) -> PackedByteArray:
	var accords: Array = m["accords"]
	var d_accord: float = m["duree_accord"]
	var n: int = int(accords.size() * d_accord * FREQ)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var tonique: float = m["tonique"]
	var brillance: float = m["brillance"]
	var montee: float = 1.6
	# Nappe : chaque accord monte et redescend en chevauchant ses voisins ;
	# l'indice est pris modulo la longueur pour que la boucle soit sans couture.
	for i: int in accords.size():
		var debut: int = int((i * d_accord - montee) * FREQ)
		var longueur: int = int((d_accord + 2.0 * montee) * FREQ)
		var notes: Array = accords[i]
		var voix: Array[float] = []
		for dt: int in notes:
			voix.append(_note(tonique, dt))
		voix.append(_note(tonique, notes[0] - 12))  # basse
		for v: int in voix.size():
			var f: float = voix[v]
			var gain: float = 0.16 if v < notes.size() else 0.22
			var w1: float = TAU * f / FREQ
			var w2: float = TAU * f * 1.004 / FREQ
			var w3: float = TAU * f * 2.0 / FREQ
			var phase: float = float(v) * 1.7
			for k: int in longueur:
				var t: float = float(k) / FREQ
				var env: float = minf(1.0, minf(t / montee, (d_accord + 2.0 * montee - t) / montee))
				env = env * env * (3.0 - 2.0 * env)
				var s: float = sin(w1 * k + phase) + 0.6 * sin(w2 * k) + brillance * sin(w3 * k + phase)
				var idx: int = posmod(debut + k, n)
				buf[idx] += s * gain * env
	# Cloches : notes de l'accord en cours, au hasard (graine fixe), à décroissance lente.
	var hasard := RandomNumberGenerator.new()
	hasard.seed = int(m["graine"])
	var pas: float = m["pas_cloche"]
	var nb_pas: int = int(accords.size() * d_accord / pas)
	var dernier: int = -1
	for p: int in nb_pas:
		if hasard.randf() > float(m["cloches"]):
			continue
		var debut_s: float = p * pas
		var accord: Array = accords[int(debut_s / d_accord) % accords.size()]
		var choix: int = hasard.randi_range(0, accord.size() - 1)
		if choix == dernier:
			choix = (choix + 1) % accord.size()
		dernier = choix
		var f: float = _note(tonique, accord[choix] + 12 * (2 if hasard.randf() < 0.3 else 1))
		var longueur: int = int(3.0 * FREQ)
		var debut: int = int(debut_s * FREQ)
		var w1: float = TAU * f / FREQ
		var w2: float = TAU * f * 2.76 / FREQ
		for k: int in longueur:
			var t: float = float(k) / FREQ
			var env: float = exp(-t * 1.6) * minf(1.0, t * 200.0)
			var s: float = sin(w1 * k) + 0.25 * sin(w2 * k) * exp(-t * 3.0)
			buf[posmod(debut + k, n)] += s * 0.09 * env
	# Filtre passe-bas doux (deux tours pour que la boucle reste continue), puis normalisation.
	var y: float = 0.0
	var a: float = 0.18
	for tour: int in 2:
		for k: int in n:
			y += a * (buf[k] - y)
			if tour == 1:
				buf[k] = y
	var crete: float = 0.0
	for k: int in n:
		crete = maxf(crete, absf(buf[k]))
	var echelle: float = 0.6 / maxf(crete, 0.0001)
	var octets := PackedByteArray()
	octets.resize(n * 2)
	for k: int in n:
		octets.encode_s16(k * 2, clampi(int(buf[k] * echelle * 32767.0), -32768, 32767))
	return octets
