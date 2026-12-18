extends SceneTree
## Gera as texturas próprias das estruturas (estilizadas, sem licença de terceiros) em
## assets/proprios/texturas/<nome>_cor.png (1024) e _cor512.png. Claras e quase sem cor: a tinta do
## material dá a cor (o editor de materiais muda depois).
## Rodar: godot --headless --path . -s res://ferramentas/gerar_texturas.gd

const PASTA := "res://assets/proprios/texturas"
const T := 1024

var _ruido := FastNoiseLite.new()


func _init() -> void:
	_ruido.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_ruido.frequency = 0.004
	_ruido.fractal_octaves = 4
	_salvar("reboco", _reboco())
	_salvar("tabuas", _tabuas())
	_salvar("tijolos", _tijolos())
	_salvar("pedras", _pedras())
	_salvar("ardosia", _ardosia())
	_salvar("ladrilho", _ladrilho())
	print("texturas geradas")
	quit()


func _salvar(nome: String, img: Image) -> void:
	img.generate_mipmaps()
	img.save_png(PASTA.path_join(nome + "_cor.png"))
	var p := img.duplicate() as Image
	p.clear_mipmaps()
	p.resize(512, 512, Image.INTERPOLATE_LANCZOS)
	p.save_png(PASTA.path_join(nome + "_cor512.png"))


func _n(x: float, y: float, f := 1.0) -> float:
	# ruído que repete (a textura emenda sem costura): média de 4 cantos deslocados
	var u := x / T
	var v := y / T
	var a := _ruido.get_noise_2d(x * f, y * f)
	var b := _ruido.get_noise_2d((x - T) * f, y * f)
	var c := _ruido.get_noise_2d(x * f, (y - T) * f)
	var d := _ruido.get_noise_2d((x - T) * f, (y - T) * f)
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v) * 0.5 + 0.5


func _img() -> Image:
	return Image.create(T, T, false, Image.FORMAT_RGB8)


func _reboco() -> Image:
	var img := _img()
	for y in T:
		for x in T:
			var v := 0.82 + (_n(x, y, 3.0) - 0.5) * 0.18 + (_n(x, y, 12.0) - 0.5) * 0.08
			img.set_pixel(x, y, Color(v, v * 0.99, v * 0.96))
	return img


func _tabuas() -> Image:
	var img := _img()
	var linhas := 8
	var alt := T / float(linhas)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var tons: Array = []
	var cortes: Array = []
	for i in linhas:
		tons.append(rng.randf_range(0.82, 1.0))
		cortes.append(rng.randf_range(0.0, T))
	for y in T:
		var i := int(y / alt)
		var dy := fmod(y, alt)
		for x in T:
			var veio := 0.5 + 0.5 * sin((y + _n(x, y, 1.5) * 80.0) * 0.35)
			var v: float = tons[i] * (0.78 + veio * 0.12 + (_n(x, y, 6.0) - 0.5) * 0.1)
			if dy < 3.0 or absf(fposmod(x - float(cortes[i]), T) - 0.0) < 3.0:
				v *= 0.55
			img.set_pixel(x, y, Color(v, v * 0.93, v * 0.85))
	return img


func _tijolos() -> Image:
	var img := _img()
	var linhas := 16
	var alt := T / float(linhas)
	var larg := alt * 2.2
	var n_col := roundi(T / larg)
	larg = T / float(n_col)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var tons := {}
	for y in T:
		var i := int(y / alt)
		var dy := fmod(y, alt)
		var desl := larg * 0.5 if i % 2 == 1 else 0.0
		for x in T:
			var xx := fposmod(x + desl, T)
			var j := int(xx / larg)
			var dx := fmod(xx, larg)
			var chave := Vector2i(i, j)
			if not tons.has(chave):
				rng.seed = hash(chave)
				tons[chave] = rng.randf_range(0.8, 1.0)
			var junta := dy < 5.0 or dx < 5.0
			var v: float = 0.95 if junta else float(tons[chave]) * (0.78 + (_n(x, y, 8.0) - 0.5) * 0.2)
			img.set_pixel(x, y, Color(v, v * 0.97, v * 0.93) if junta else Color(v, v * 0.82, v * 0.74))
	return img


func _pedras() -> Image:
	var img := _img()
	# células de Voronoi (repetem: os pontos se copiam nos 8 vizinhos)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var pts: Array = []
	for i in 60:
		pts.append(Vector2(rng.randf() * T, rng.randf() * T))
	var tons: Array = []
	for i in pts.size():
		tons.append(rng.randf_range(0.75, 1.0))
	for y in T:
		for x in T:
			var p := Vector2(x, y)
			var d1 := INF
			var d2 := INF
			var k := 0
			for i in pts.size():
				for ox in [-T, 0, T]:
					for oy in [-T, 0, T]:
						var d := p.distance_to(pts[i] + Vector2(ox, oy))
						if d < d1:
							d2 = d1
							d1 = d
							k = i
						elif d < d2:
							d2 = d
			var borda := clampf((d2 - d1) / 12.0, 0.0, 1.0)
			var v: float = lerpf(0.45, float(tons[k]) * (0.85 + (_n(x, y, 6.0) - 0.5) * 0.2), borda)
			img.set_pixel(x, y, Color(v, v, v * 0.97))
	return img


func _ardosia() -> Image:
	var img := _img()
	var linhas := 10
	var alt := T / float(linhas)
	var larg := T / 8.0
	for y in T:
		var i := int(y / alt)
		var dy := fmod(y, alt)
		var desl := larg * 0.5 if i % 2 == 1 else 0.0
		for x in T:
			var dx := fmod(fposmod(x + desl, T), larg)
			var v := 0.8 + (_n(x, y, 5.0) - 0.5) * 0.2 - dy / alt * 0.18
			if dx < 3.0 or dy > alt - 4.0:
				v *= 0.5
			img.set_pixel(x, y, Color(v * 0.92, v * 0.95, v))
	return img


func _ladrilho() -> Image:
	var img := _img()
	var n := 4
	var lado := T / float(n)
	for y in T:
		for x in T:
			var dx := fmod(x, lado)
			var dy := fmod(y, lado)
			var junta := dx < 6.0 or dy < 6.0
			var v := 0.6 if junta else 0.9 + (_n(x, y, 4.0) - 0.5) * 0.12
			img.set_pixel(x, y, Color(v, v * 0.97, v * 0.93))
	return img
