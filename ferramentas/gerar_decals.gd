extends SceneTree
## Gera o atlas dos decals próprios (Etapa 8B, B7): 2048 px, 8×8 quadros de 256 px, estilizados e sem
## licença de terceiros. A ordem é a de Decals.IMAGENS. A cor do decal tinge (branco = como está).
## Rodar: godot --headless --path . -s res://ferramentas/gerar_decals.gd

const ARQ := "res://assets/proprios/decals/atlas_decals.png"
const Q := 256  ## lado do quadro
const N := 8

var _r := RandomNumberGenerator.new()
var _ruido := FastNoiseLite.new()


func _init() -> void:
	_ruido.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_ruido.fractal_octaves = 4
	var atlas := Image.create(Q * N, Q * N, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))
	var feitos := [_rachadura(11, 3), _rachadura(29, 1), _mancha(Color(0.18, 0.2, 0.22), 3), _mancha(Color(0.25, 0.42, 0.14), 7, 0.85),
		_fuligem(), _folhas(), _respingo(Color(0.45, 0.02, 0.02), 5), _respingo(Color(1, 1, 1), 9), _runa(), _escorrido(),
		_mancha(Color(0.33, 0.24, 0.15), 13, 0.7), _pegadas()]
	for i in feitos.size():
		atlas.blit_rect(feitos[i], Rect2i(0, 0, Q, Q), Vector2i((i % N) * Q, (i / N) * Q))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ARQ.get_base_dir()))
	atlas.save_png(ARQ)
	print("atlas de decals: %d quadros" % feitos.size())
	quit()


func _novo() -> Image:
	var img := Image.create(Q, Q, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img


func _ponto(img: Image, p: Vector2, r: float, c: Color) -> void:
	for y in range(maxi(0, floori(p.y - r)), mini(Q, ceili(p.y + r) + 1)):
		for x in range(maxi(0, floori(p.x - r)), mini(Q, ceili(p.x + r) + 1)):
			var d := Vector2(x, y).distance_to(p) / maxf(r, 0.01)
			if d > 1.0:
				continue
			var a := c.a * (1.0 - smoothstep(0.6, 1.0, d))
			var velho := img.get_pixel(x, y)
			if a > velho.a:
				img.set_pixel(x, y, Color(c.r, c.g, c.b, a))


## Borda que some perto da beirada do quadro (nada corta seco).
func _borda(x: int, y: int) -> float:
	var d := Vector2(x, y).distance_to(Vector2(Q, Q) * 0.5) / (Q * 0.5)
	return 1.0 - smoothstep(0.75, 0.98, d)


func _rachadura(semente: int, ramos: int) -> Image:
	_r.seed = semente
	var img := _novo()
	var pilha: Array = []
	var feitos := 0
	for i in ramos + 1:
		pilha.append([Vector2(Q * 0.5, Q * 0.5), TAU * i / (ramos + 1) + _r.randf() * 0.8, 3.2, 85])
	while not pilha.is_empty():
		var it: Array = pilha.pop_back()
		var p: Vector2 = it[0]
		var ang: float = it[1]
		var larg: float = it[2]
		for k in int(it[3]):
			ang += _r.randf_range(-0.28, 0.28)
			p += Vector2.from_angle(ang) * 1.4
			if p.x < 12 or p.y < 12 or p.x > Q - 12 or p.y > Q - 12:
				break
			_ponto(img, p, larg, Color(0.06, 0.05, 0.05, 0.95))
			larg = maxf(0.7, larg * 0.985)
			if _r.randf() < 0.03 and feitos < 6:
				feitos += 1
				pilha.append([p, ang + _r.randf_range(-1.0, 1.0), larg * 0.7, 35])
	return img


func _mancha(c: Color, semente: int, forca := 0.6) -> Image:
	_ruido.seed = semente
	_ruido.frequency = 0.018
	var img := _novo()
	for y in Q:
		for x in Q:
			var d := Vector2(x, y).distance_to(Vector2(Q, Q) * 0.5) / (Q * 0.45)
			var n := _ruido.get_noise_2d(x, y) * 0.5 + 0.5
			var a := clampf((1.0 - d) * 1.6 + (n - 0.5) * 1.4, 0.0, 1.0) * forca * (0.6 + n * 0.4)
			a *= _borda(x, y)
			img.set_pixel(x, y, Color(c.r * (0.8 + n * 0.4), c.g * (0.8 + n * 0.4), c.b * (0.8 + n * 0.4), a))
	return img


func _fuligem() -> Image:
	_ruido.seed = 17
	_ruido.frequency = 0.03
	var img := _novo()
	for y in Q:
		for x in Q:
			# mais forte embaixo e subindo como fumaça
			var u := (x - Q * 0.5) / (Q * 0.5)
			var v := 1.0 - float(y) / Q
			var largura := 0.25 + v * 0.55
			var a := (1.0 - smoothstep(largura * 0.5, largura, absf(u))) * (1.0 - v * 0.7)
			a *= 0.55 + (_ruido.get_noise_2d(x, y) * 0.5 + 0.5) * 0.6
			img.set_pixel(x, y, Color(0.03, 0.03, 0.03, clampf(a, 0.0, 0.9) * _borda(x, y)))
	return img


func _folhas() -> Image:
	_r.seed = 23
	var img := _novo()
	var cores := [Color(0.55, 0.3, 0.08), Color(0.7, 0.45, 0.1), Color(0.35, 0.4, 0.12), Color(0.45, 0.18, 0.06)]
	for i in 26:
		var c: Vector2 = Vector2(_r.randf_range(30, Q - 30), _r.randf_range(30, Q - 30))
		var ang := _r.randf() * TAU
		var cor: Color = cores[_r.randi() % cores.size()]
		var comp := _r.randf_range(10, 18)
		for t in range(-int(comp), int(comp) + 1):
			var larg := (1.0 - absf(t / comp)) * comp * 0.45
			_ponto(img, c + Vector2.from_angle(ang) * t, larg, Color(cor.r, cor.g, cor.b, 0.95))
		for t in range(-int(comp), int(comp) + 1):
			_ponto(img, c + Vector2.from_angle(ang) * t, 0.6, Color(cor.r * 0.6, cor.g * 0.6, cor.b * 0.6, 1.0))
	return img


func _respingo(c: Color, semente: int) -> Image:
	_r.seed = semente
	_ruido.seed = semente
	_ruido.frequency = 0.025
	var img := _novo()
	for y in Q:
		for x in Q:
			var p := Vector2(x, y) - Vector2(Q, Q) * 0.5
			var ang := p.angle()
			var raio := 48.0 + _ruido.get_noise_1d(ang * 40.0) * 26.0
			if p.length() < raio:
				img.set_pixel(x, y, Color(c.r, c.g, c.b, 0.92))
	for i in 18:
		var ang := _r.randf() * TAU
		var dist := _r.randf_range(70, 110)
		_ponto(img, Vector2(Q, Q) * 0.5 + Vector2.from_angle(ang) * dist, _r.randf_range(3, 9), Color(c.r, c.g, c.b, 0.9))
	return img


func _runa() -> Image:
	var img := _novo()
	var c := Vector2(Q, Q) * 0.5
	var cor := Color(0.95, 0.95, 0.9, 0.95)
	for i in 360:
		var a := deg_to_rad(i)
		_ponto(img, c + Vector2.from_angle(a) * 100, 3.0, cor)
		_ponto(img, c + Vector2.from_angle(a) * 86, 1.6, cor)
	var tracos := [[Vector2(0, -70), Vector2(0, 70)], [Vector2(0, -70), Vector2(45, -25)], [Vector2(0, -10), Vector2(-45, 30)],
		[Vector2(0, 20), Vector2(40, 55)], [Vector2(-50, -40), Vector2(-20, -60)]]
	for t in tracos:
		var a: Vector2 = c + t[0]
		var b: Vector2 = c + t[1]
		for k in 80:
			_ponto(img, a.lerp(b, k / 79.0), 4.0, cor)
	return img


func _escorrido() -> Image:
	_r.seed = 31
	var img := _novo()
	for i in 22:
		var x := _r.randf_range(40, Q - 40)
		var comp := _r.randf_range(80, 220)
		var larg := _r.randf_range(2.5, 6.0)
		for y in int(comp):
			var a := 0.75 * (1.0 - y / comp)
			_ponto(img, Vector2(x + sin(y * 0.05 + i) * 2.0, 16 + y), larg * (1.0 - y / comp * 0.5), Color(0.12, 0.2, 0.08, a))
	return img


func _pegadas() -> Image:
	var img := _novo()
	var cor := Color(0.12, 0.09, 0.06, 0.75)
	for k in 4:
		var lado := -1.0 if k % 2 == 0 else 1.0
		var base := Vector2(Q * 0.5 + lado * 22, Q - 40 - k * 56)
		for t in range(-18, 19):
			var larg := 9.0 * sqrt(maxf(0.0, 1.0 - pow(t / 18.0, 2)))
			_ponto(img, base + Vector2(0, t), larg, cor)
	return img
