class_name Arco
extends RefCounted
## Arco de círculo entre dois pontos, descrito pela flecha (parede curva da Etapa 6).
##
## A flecha é a distância do meio da corda a-b até o meio do arco. Positiva: o arco passa à esquerda de
## quem vai de a para b (lado de Vector2(-d.y, d.x), d = direção a→b, com x para a direita e y para cima
## na conta); negativa: à direita; 0: reta. No máximo meio círculo (|flecha| <= metade da corda).
## Tudo aqui é conta pura: sem nó, sem receita.

const RETA := 0.001  ## flecha menor que isto é parede reta
const PASSOS_QUARTO := 12  ## pedacinhos por quarto de círculo (malha média; ver Qualidade)


## Esquerda de a→b (normal unitária). Zero se a == b.
static func esquerda(a: Vector2, b: Vector2) -> Vector2:
	var d := b - a
	if d.length() < 1e-9:
		return Vector2.ZERO
	d = d.normalized()
	return Vector2(-d.y, d.x)


## A flecha presa ao máximo (meio círculo).
static func flecha_valida(a: Vector2, b: Vector2, flecha: float) -> float:
	var h := a.distance_to(b) * 0.5
	return clampf(flecha, -h, h)


static func e_reta(a: Vector2, b: Vector2, flecha: float) -> bool:
	return absf(flecha) < RETA or a.distance_to(b) < RETA


## {centro, raio, varredura (ângulo com sinal de a até b, em radianos)}. Vazio para reta.
static func circulo(a: Vector2, b: Vector2, flecha: float) -> Dictionary:
	if e_reta(a, b, flecha):
		return {}
	var f := flecha_valida(a, b, flecha)
	var h := a.distance_to(b) * 0.5
	var s := absf(f)
	var R := (h * h + s * s) / (2.0 * s)
	var n := esquerda(a, b) * signf(f)
	var meio_arco := (a + b) * 0.5 + n * s
	var c := meio_arco - n * R
	var meio_ang := atan2(h, R - s)  # metade da varredura; 90° no meio círculo
	var sentido := signf((a - c).cross(meio_arco - c))
	if sentido == 0.0:
		sentido = 1.0
	return {"centro": c, "raio": R, "varredura": 2.0 * meio_ang * sentido}


## Comprimento da parede (arco ou reta).
static func comprimento(a: Vector2, b: Vector2, flecha: float) -> float:
	var k := circulo(a, b, flecha)
	if k.is_empty():
		return a.distance_to(b)
	return float(k.raio) * absf(float(k.varredura))


## Ponto na fração t (0 = a, 1 = b) do comprimento.
static func ponto(a: Vector2, b: Vector2, flecha: float, t: float) -> Vector2:
	var k := circulo(a, b, flecha)
	if k.is_empty():
		return a.lerp(b, t)
	var c: Vector2 = k.centro
	return c + (a - c).rotated(float(k.varredura) * t)


## Ponto a d metros de a, ao longo da parede.
static func ponto_na_distancia(a: Vector2, b: Vector2, flecha: float, d: float) -> Vector2:
	var L := comprimento(a, b, flecha)
	return ponto(a, b, flecha, 0.0 if L < 1e-9 else d / L)


## Direção (unitária) da parede na fração t, no sentido de a para b.
static func tangente(a: Vector2, b: Vector2, flecha: float, t: float) -> Vector2:
	var k := circulo(a, b, flecha)
	if k.is_empty():
		return (b - a).normalized()
	var c: Vector2 = k.centro
	var r := (a - c).rotated(float(k.varredura) * t).normalized()
	return Vector2(-r.y, r.x) * signf(float(k.varredura))


## Pedacinhos da parede: pontos de a até b (a e b exatos). passos_quarto = pedacinhos por 90°; a reta
## devolve [a, b]. O número depende do ângulo, não do tamanho.
static func pontos(a: Vector2, b: Vector2, flecha: float, passos_quarto := PASSOS_QUARTO) -> PackedVector2Array:
	var k := circulo(a, b, flecha)
	if k.is_empty():
		return PackedVector2Array([a, b])
	var n := maxi(1, ceili(absf(float(k.varredura)) / (PI * 0.5) * passos_quarto - 1e-6))
	var saida := PackedVector2Array()
	saida.append(a)
	for i in range(1, n):
		saida.append(ponto(a, b, flecha, float(i) / n))
	saida.append(b)
	return saida


## Pedacinhos com comprimento máximo em metros (para a consulta do jogo: igual em todo nível gráfico).
static func pontos_por_metro(a: Vector2, b: Vector2, flecha: float, passo_m := 0.5) -> PackedVector2Array:
	if e_reta(a, b, flecha):
		return PackedVector2Array([a, b])
	var n := maxi(2, ceili(comprimento(a, b, flecha) / passo_m - 1e-6))
	var saida := PackedVector2Array()
	for i in n + 1:
		saida.append(a if i == 0 else (b if i == n else ponto(a, b, flecha, float(i) / n)))
	return saida


## Flecha do arco que passa por a, b e p (arco por três pontos). Presa ao meio círculo.
static func flecha_por_ponto(a: Vector2, b: Vector2, p: Vector2) -> float:
	var n := esquerda(a, b)
	if n == Vector2.ZERO:
		return 0.0
	var h := a.distance_to(b) * 0.5
	var m := (a + b) * 0.5
	var x := (p - m).dot((b - a).normalized())  # ao longo da corda
	var y := (p - m).dot(n)  # para a esquerda
	if absf(y) < 1e-6:
		return 0.0
	# círculo com centro (0, yc) pelos pontos (±h, 0) e (x, y): h² + yc² = x² + (y - yc)²
	var yc := (x * x + y * y - h * h) / (2.0 * y)
	var R := sqrt(h * h + yc * yc)
	# o meio do arco do lado de p: y = yc + R (p à esquerda) ou yc - R (p à direita)
	var f := yc + R if y > 0.0 else yc - R
	return flecha_valida(a, b, f)


## Flecha para que o meio do arco fique no ponto p projetado na mediatriz (alça do meio).
static func flecha_pela_alca(a: Vector2, b: Vector2, p: Vector2) -> float:
	return flecha_valida(a, b, (p - (a + b) * 0.5).dot(esquerda(a, b)))


## Ponto mais perto de p na parede: {t, d (metros desde a), ponto, dist}.
static func projeta(a: Vector2, b: Vector2, flecha: float, p: Vector2) -> Dictionary:
	var k := circulo(a, b, flecha)
	var t := 0.0
	if k.is_empty():
		var ab := b - a
		var L2 := ab.length_squared()
		t = 0.0 if L2 < 1e-12 else clampf((p - a).dot(ab) / L2, 0.0, 1.0)
	else:
		var c: Vector2 = k.centro
		var v := float(k.varredura)
		var ang := (a - c).angle_to(p - c)  # de -PI a PI
		# leva para o sentido da varredura, de 0 a 2PI
		var rel := ang * signf(v)
		if rel < 0.0:
			rel += TAU
		var tot := absf(v)
		if rel <= tot:
			t = rel / tot
		else:
			# fora do arco: a ponta mais perto
			t = 0.0 if p.distance_to(a) <= p.distance_to(b) else 1.0
	var q := ponto(a, b, flecha, t)
	return {"t": t, "d": t * comprimento(a, b, flecha), "ponto": q, "dist": q.distance_to(p)}


## Flecha do pedaço do arco entre as frações t0 e t1 (o mesmo círculo). Reta continua reta.
static func flecha_parte(a: Vector2, b: Vector2, flecha: float, t0: float, t1: float) -> float:
	var k := circulo(a, b, flecha)
	if k.is_empty():
		return 0.0
	var R := float(k.raio)
	var c := ponto(a, b, flecha, t0).distance_to(ponto(a, b, flecha, t1))
	var s := R - sqrt(maxf(R * R - c * c * 0.25, 0.0))
	return s * signf(flecha)


## Pontos onde o segmento p-q cruza a parede (arco ou reta), em ordem ao longo de p-q.
static func cruzamentos(a: Vector2, b: Vector2, flecha: float, p: Vector2, q: Vector2) -> Array[Vector2]:
	var saida: Array[Vector2] = []
	var P := pontos_por_metro(a, b, flecha, 0.25)
	for i in P.size() - 1:
		var x = Geometry2D.segment_intersects_segment(p, q, P[i], P[i + 1])
		if x != null and (saida.is_empty() or (x as Vector2).distance_to(saida[-1]) > 1e-4):
			saida.append(x)
	saida.sort_custom(func(u: Vector2, v: Vector2) -> bool: return u.distance_squared_to(p) < v.distance_squared_to(p))
	return saida


## Flecha do arco de a até b que chega em b andando na direção u (alça puxada no fim, jeito Illustrator):
## a tangente no fim faz o ângulo φ com a corda e a flecha é (corda/2)·tan(φ/2). Até meio círculo.
static func flecha_pela_tangente(a: Vector2, b: Vector2, u: Vector2) -> float:
	var c := b - a
	var L := c.length()
	if L < 1e-6 or u.length() < 1e-6:
		return 0.0
	var phi := atan2(c.cross(u), c.dot(u))
	phi = clampf(phi, -PI * 0.5, PI * 0.5)
	return -L * 0.5 * tan(phi * 0.5)
