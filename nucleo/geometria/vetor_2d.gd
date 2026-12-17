class_name Vetor2D
extends RefCounted
## Geometria 2D da planta (paredes, caminhos, contornos), em metros, no plano X-Z (Vector2(x, z)).
## Porte de app/batalha/vetor.js do Atlas. Só números: roda em teste sem tela e em thread.
## União e recorte de polígonos usam o Geometry2D do próprio Godot (merge_polygons, clip_polygons...).

const RAIO_PADRAO := 0.375  # cantos arredondados (o Atlas usa 0,25 quadrado = 0,375 m na grade de 1,5 m)


## Tira pontos repetidos em sequência (e o último igual ao primeiro, num laço).
static func limpa(P: PackedVector2Array, laco := false) -> PackedVector2Array:
	var O := PackedVector2Array()
	for p in P:
		if O.is_empty() or O[-1].distance_to(p) > 1e-6:
			O.append(p)
	if laco and O.size() > 1 and O[0].distance_to(O[-1]) < 1e-6:
		O.remove_at(O.size() - 1)
	return O


## Troca cada canto por um arco de raio r (limitado a 45% do trecho mais curto que chega nele).
## raios: raio por ponto (opcional; < 0 usa r).
static func arredonda(P: PackedVector2Array, r: float, laco := false, raios := PackedFloat32Array()) -> PackedVector2Array:
	P = limpa(P, laco)
	var n := P.size()
	var tem_r := false
	for x in raios:
		if x > 0:
			tem_r = true
	if (not (r > 0) and not tem_r) or n < 3:
		return P
	var O := PackedVector2Array()
	for i in n:
		var b := P[i]
		var rc := raios[i] if i < raios.size() and raios[i] >= 0 else r
		if (not laco and (i == 0 or i == n - 1)) or not (rc > 0):
			O.append(b)
			continue
		var a := P[(i + n - 1) % n]
		var c := P[(i + 1) % n]
		var u := a - b
		var v := c - b
		var d1 := u.length()
		var d2 := v.length()
		u /= d1
		v /= d2
		var th := acos(clampf(u.dot(v), -1.0, 1.0))
		if th > PI - 0.03 or th < 0.05:
			O.append(b)
			continue
		var tg := tan(th / 2.0)
		var t := minf(rc / tg, 0.45 * minf(d1, d2))
		var rr := t * tg
		var bis := (u + v).normalized()
		var dc := rr / sin(th / 2.0)
		var centro := b + bis * dc
		var p1 := b + u * t
		var p2 := b + v * t
		var a0 := atan2(p1.y - centro.y, p1.x - centro.x)
		var da := atan2(p2.y - centro.y, p2.x - centro.x) - a0
		while da > PI:
			da -= TAU
		while da < -PI:
			da += TAU
		var k := maxi(2, ceili(absf(da) / (PI / 14.0) - 1e-6))
		for j in k + 1:
			var an := a0 + da * j / k
			O.append(centro + Vector2(cos(an), sin(an)) * rr)
	return O


## As duas bordas (E = esquerda, D = direita) de uma fita de largura "larg" seguindo P, com a emenda
## calculada em cada ponto (sem fresta). Devolve {E, D}.
static func fita(P: PackedVector2Array, larg: float, laco := false) -> Dictionary:
	var n := P.size()
	var E := PackedVector2Array()
	var D := PackedVector2Array()
	if n < 2:
		return {"E": E, "D": D}
	var h := larg / 2.0
	for i in n:
		var p := P[i]
		var d0 := Vector2.ZERO
		var d1 := Vector2.ZERO
		var tem0 := laco or i > 0
		var tem1 := laco or i < n - 1
		if tem0:
			d0 = _dir(P[(i + n - 1) % n], p)
		if tem1:
			d1 = _dir(p, P[(i + 1) % n])
		if not tem0:
			d0 = d1
		if not tem1:
			d1 = d0
		var nn := Vector2(-(d0.y + d1.y), d0.x + d1.x)
		if nn.length() < 1e-6:
			nn = Vector2(-d1.y, d1.x)
		else:
			nn = nn.normalized()
		var k := h / maxf(0.35, -nn.x * d1.y + nn.y * d1.x)
		E.append(p + nn * k)
		D.append(p - nn * k)
	return {"E": E, "D": D}


static func _dir(a: Vector2, b: Vector2) -> Vector2:
	var d := b - a
	var l := d.length()
	return d / l if l > 0 else Vector2.RIGHT


## Meia-lua que fecha a ponta solta de uma fita: p = ponta, q = ponto vizinho.
static func tampa(p: Vector2, q: Vector2, larg: float) -> PackedVector2Array:
	var h := larg / 2.0
	var a0 := atan2(p.y - q.y, p.x - q.x)
	var O := PackedVector2Array()
	for j in 7:
		var an := a0 - PI / 2.0 + PI * j / 6.0
		O.append(p + Vector2(cos(an), sin(an)) * h)
	return O


static func dist_seg(x: Vector2, a: Vector2, b: Vector2) -> float:
	return x.distance_to(Geometry2D.get_closest_point_to_segment(x, a, b))


static func dist_poli(P: PackedVector2Array, x: Vector2, laco := false) -> float:
	var n := P.size()
	if n == 0:
		return INF
	if n == 1:
		return x.distance_to(P[0])
	var m := INF
	for i in n - (0 if laco else 1):
		m = minf(m, dist_seg(x, P[i], P[(i + 1) % n]))
	return m


## Ponto dentro do polígono (regra par-ímpar, como o Atlas).
static func dentro(P: PackedVector2Array, x: Vector2) -> bool:
	var c := false
	var j := P.size() - 1
	for i in P.size():
		var a := P[i]
		var b := P[j]
		if (a.y > x.y) != (b.y > x.y) and x.x < (b.x - a.x) * (x.y - a.y) / (b.y - a.y) + a.x:
			c = not c
		j = i
	return c


## Caixa que envolve os pontos, com folga f. Devolve Rect2.
static func caixa(P: PackedVector2Array, f := 0.0) -> Rect2:
	if P.is_empty():
		return Rect2()
	var r := Rect2(P[0], Vector2.ZERO)
	for p in P:
		r = r.expand(p)
	return r.grow(f)


## Área com sinal (positiva no sentido anti-horário de x para y).
static func area(P: PackedVector2Array) -> float:
	var s := 0.0
	for i in P.size():
		var a := P[i]
		var b := P[(i + 1) % P.size()]
		s += a.x * b.y - b.x * a.y
	return s / 2.0


## Maior virada entre dois trechos seguidos, em graus.
static func maior_virada(P: PackedVector2Array, laco := false) -> float:
	var m := 0.0
	var n := P.size()
	for i in range(0 if laco else 1, n - (0 if laco else 1)):
		var a := P[(i + n - 1) % n]
		var b := P[i]
		var c := P[(i + 1) % n]
		var d := atan2(c.y - b.y, c.x - b.x) - atan2(b.y - a.y, b.x - a.x)
		var t := absf(d)
		if t > PI:
			t = TAU - t
		m = maxf(m, t)
	return rad_to_deg(m)


static func comprimento(P: PackedVector2Array, laco := false) -> float:
	var L := 0.0
	var n := P.size()
	for i in n - (0 if laco else 1):
		L += P[i].distance_to(P[(i + 1) % n])
	return L


## Ponto a distância d do começo da linha, e a direção nele. Devolve {p, dir}.
## Portas e janelas ficam presas à parede por essa distância.
static func ponto_em(P: PackedVector2Array, d: float, laco := false) -> Dictionary:
	var n := P.size()
	var x := P[0]
	var dir := Vector2.RIGHT
	for i in n - (0 if laco else 1):
		var a := P[i]
		var b := P[(i + 1) % n]
		var L := a.distance_to(b)
		if L < 1e-9:
			continue
		dir = (b - a) / L
		if d <= L:
			return {"p": a + dir * d, "dir": dir}
		d -= L
		x = b
	return {"p": x, "dir": dir}


## Projeta x na linha. Devolve {d (distância ao longo), dist (até a linha), seg, ini, fim}.
static func projeta(P: PackedVector2Array, x: Vector2, laco := false) -> Dictionary:
	var n := P.size()
	var m := {"d": 0.0, "dist": INF, "seg": 0, "ini": 0.0, "fim": 0.0}
	var acc := 0.0
	for i in n - (0 if laco else 1):
		var a := P[i]
		var b := P[(i + 1) % n]
		var e := b - a
		var l2 := e.length_squared()
		var L := sqrt(l2)
		if L < 1e-9:
			continue
		var t := clampf((x - a).dot(e) / l2, 0.0, 1.0)
		var ds := x.distance_to(a + e * t)
		if ds < m.dist:
			m = {"d": acc + t * L, "dist": ds, "seg": i, "ini": acc, "fim": acc + L}
		acc += L
	return m


## Formas prontas: "ret", "tri", "circ" ou polígono regular (lados). a e b = cantos ou centro e raio.
static func forma_pontos(modo: String, a: Vector2, b: Vector2, lados := 6) -> PackedVector2Array:
	var mn := Vector2(minf(a.x, b.x), minf(a.y, b.y))
	var mx := Vector2(maxf(a.x, b.x), maxf(a.y, b.y))
	if modo == "ret":
		return PackedVector2Array([mn, Vector2(mx.x, mn.y), mx, Vector2(mn.x, mx.y)])
	if modo == "tri":
		return PackedVector2Array([Vector2((mn.x + mx.x) / 2.0, mn.y), mx, Vector2(mn.x, mx.y)])
	var R := a.distance_to(b)
	if R < 1e-6:
		return PackedVector2Array()
	var n := clampi(ceili(TAU * R / 0.675), 16, 96) if modo == "circ" else maxi(3, lados)
	var a0 := 0.0 if modo == "circ" else atan2(b.y - a.y, b.x - a.x)
	var O := PackedVector2Array()
	for i in n:
		var an := a0 + i * TAU / n
		O.append(Vector2(snappedf(a.x + cos(an) * R, 0.0001), snappedf(a.y + sin(an) * R, 0.0001)))
	return O


## Tira pontos no meio de trechos retos (num laço).
static func simplifica(P: PackedVector2Array) -> PackedVector2Array:
	var O := P.duplicate()
	var mudou := true
	while mudou and O.size() > 3:
		mudou = false
		for i in O.size():
			var a := O[(i + O.size() - 1) % O.size()]
			var b := O[i]
			var c := O[(i + 1) % O.size()]
			var cr := (b - a).cross(c - a)
			if absf(cr) < 1e-9 or a.distance_to(b) < 1e-7:
				O.remove_at(i)
				mudou = true
				break
	return O


## Curvas de Bézier: cv[i] é a alça de saída do ponto i (a de entrada é o espelho). Sem alças o trecho fica reto.
## cv com Vector2.ZERO = sem alça naquele ponto.
static func curva(P: PackedVector2Array, cv: PackedVector2Array, laco := false, passos := 16) -> PackedVector2Array:
	var tem := false
	for h in cv:
		if h != Vector2.ZERO:
			tem = true
	if not tem or P.size() < 2:
		return P
	var n := P.size()
	var O := PackedVector2Array()
	for i in n - (0 if laco else 1):
		var a := P[i]
		var b := P[(i + 1) % n]
		var h1 := cv[i] if i < cv.size() else Vector2.ZERO
		var h2 := cv[(i + 1) % n] if (i + 1) % n < cv.size() else Vector2.ZERO
		O.append(a)
		if h1 == Vector2.ZERO and h2 == Vector2.ZERO:
			continue
		var c1 := a + h1
		var c2 := b - h2
		for k in range(1, passos):
			var t := float(k) / passos
			var u := 1.0 - t
			O.append(a * (u * u * u) + c1 * (3 * u * u * t) + c2 * (3 * u * t * t) + b * (t * t * t))
	if not laco:
		O.append(P[n - 1])
	return O
