class_name Visao
extends RefCounted
## O que se vê (ou o que a luz alcança) a partir de um ponto: polígono de visão no plano X-Z.
## Entrada: Bloqueios, origem (m, mundo), alcance (m), máscara (VISAO ou LUZ), cota do andar.
## Saída: PackedVector2Array em volta da origem, em ordem de ângulo. Sem nós do Godot: testável sem tela.
##
## Método: raios até cada ponta de parede perto (e um pouco antes e depois dela) mais um anel de raios
## no alcance; cada raio para na primeira parede. É o mesmo cálculo para visão de token e para luz.

const ANEL := 48  ## raios do círculo do alcance (sem parede, o polígono é um círculo de 48 lados)
const DESVIO := 0.0005  ## radianos: raio "raspando" cada ponta, para ver atrás do canto


static func poligono(bl: Bloqueios, origem: Vector2, alcance: float, mascara := Bloqueios.VISAO, cota := 0.0) -> PackedVector2Array:
	var caixa := Rect2(origem - Vector2.ONE * alcance, Vector2.ONE * alcance * 2.0)
	var segs := bl.perto(caixa, mascara, cota) if bl else []
	# pontas relativas à origem, em listas compactas (o laço de dentro é o que pesa)
	var pa := PackedVector2Array()
	var pe := PackedVector2Array()
	var angulos := PackedFloat32Array()
	for i in ANEL:
		angulos.append(TAU * i / ANEL)
	var r2 := alcance * alcance
	for s in segs:
		var a: Vector2 = s.a - origem
		var b: Vector2 = s.b - origem
		pa.append(a)
		pe.append(b - a)
		for p in [a, b]:
			if p.length_squared() > r2:
				continue
			var ang := fposmod(p.angle(), TAU)  # mesma faixa do anel (0..TAU), senão a ordem se perde
			angulos.append(fposmod(ang - DESVIO, TAU))
			angulos.append(ang)
			angulos.append(fposmod(ang + DESVIO, TAU))
	angulos.sort()
	var n := pa.size()
	var saida := PackedVector2Array()
	var ultimo := Vector2.INF
	var ang_ant := -1.0
	for ang in angulos:
		if ang - ang_ant < 1e-6:
			continue  # pontas repetidas (paredes que se encostam)
		ang_ant = ang
		var d := Vector2.from_angle(ang)
		var t_min := alcance
		for k in n:
			# raio origem + t·d contra o segmento pa + u·pe (produto vetorial 2D)
			var e := pe[k]
			var den := d.x * e.y - d.y * e.x
			if absf(den) < 1e-12:
				continue
			var w := pa[k]
			var t := (w.x * e.y - w.y * e.x) / den
			if t < 0.0 or t >= t_min:
				continue
			var u := (w.x * d.y - w.y * d.x) / den
			if u >= 0.0 and u <= 1.0:
				t_min = t
		var p := origem + d * t_min
		if p.distance_squared_to(ultimo) > 1e-8:
			saida.append(p)
			ultimo = p
	return saida


## A linha de a até b está livre para a máscara (visão por padrão)?
static func ve(bl: Bloqueios, a: Vector2, b: Vector2, mascara := Bloqueios.VISAO, cota := 0.0) -> bool:
	return bl == null or not bl.cruza(a, b, mascara, cota)


## O ponto está dentro do polígono (de visão ou de luz)?
static func dentro(poli: PackedVector2Array, p: Vector2) -> bool:
	return poli.size() >= 3 and Geometry2D.is_point_in_polygon(p, poli)


## Um vê o outro? Olho a "olho" m acima do piso de cada um (andares diferentes, de fora para dentro).
## Usa Bloqueios.cruza_3d. Serve para ataque e para "quem está à vista" entre andares.
static func ve_entre(bl: Bloqueios, a: Vector2, cota_a: float, b: Vector2, cota_b: float, olho := 1.6) -> bool:
	if bl == null:
		return true
	return not bl.cruza_3d(Vector3(a.x, cota_a + olho, a.y), Vector3(b.x, cota_b + olho, b.y))
