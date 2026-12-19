class_name Perfil2D
extends RefCounted
## Perfis 2D de curvas Bézier (como o vetor do Illustrator) e booleanas 2D entre elas.
## Só dados e contas, roda em qualquer thread. Entrada: perfil da receita. Saída: polígonos (metros).
##
## Perfil: {curvas: [{pontos: [[x, y, ix, iy, ox, oy], ...], fechado: true, op: "somar"|"subtrair"|"cruzar"}]}
##   (x, y) = ponto; (ix, iy) alça de entrada e (ox, oy) alça de saída, relativas ao ponto (0 = sem alça,
##   canto vivo). Ponto com só [x, y] = sem alças. As curvas combinam em ordem, como as peças da forma.

const PASSOS := 12  ## pontos por trecho curvo


## Pontos da curva (trecho sem alças = reta; com alças = Bézier cúbica em PASSOS pedaços).
static func pontos(curva: Dictionary, passos := PASSOS) -> PackedVector2Array:
	var P: Array = curva.get("pontos", [])
	var O := PackedVector2Array()
	var n := P.size()
	if n == 0:
		return O
	var fechado: bool = curva.get("fechado", true)
	var trechos := n if fechado else n - 1
	for i in trechos:
		var a := _ponto(P[i])
		var b := _ponto(P[(i + 1) % n])
		var c1 := a + _alca(P[i], 4)
		var c2 := b + _alca(P[(i + 1) % n], 2)
		O.append(a)
		if c1 == a and c2 == b:
			continue
		for k in range(1, passos):
			var t := float(k) / passos
			var u := 1.0 - t
			O.append(a * (u * u * u) + c1 * (3.0 * u * u * t) + c2 * (3.0 * u * t * t) + b * (t * t * t))
	if not fechado:
		O.append(_ponto(P[n - 1]))
	return O


## Combina as curvas fechadas do perfil: [{pontos, buraco: bool}]. O resultado é a união dos de fora menos
## a união dos buracos (o Geometry2D devolve buracos no sentido horário; quem assa subtrai os buracos).
static func poligonos(perfil: Variant, passos := PASSOS) -> Array:
	var atual: Array = []  ## PackedVector2Array, como o Geometry2D devolve
	for c in _curvas(perfil):
		if not c.get("fechado", true):
			continue
		var p := pontos(c, passos)
		if p.size() < 3 or absf(_area(p)) < 1e-6:
			continue
		if _area(p) < 0.0:
			p.reverse()
		var o := String(c.get("op", "somar"))
		if atual.is_empty():
			if o == "somar":
				atual = [p]
			continue
		var novo: Array = []
		match o:
			"somar":
				novo = _somar(atual, p)
			"subtrair", "cruzar":
				# conjunto = (união dos de fora) - (união dos buracos): buracos ficam; os de fora são cortados
				for a in atual:
					var pa: PackedVector2Array = a
					if Geometry2D.is_polygon_clockwise(pa):
						novo.append(pa)
					elif o == "subtrair":
						novo.append_array(Geometry2D.clip_polygons(pa, p))
					else:
						novo.append_array(Geometry2D.intersect_polygons(pa, p))
		atual = novo
	var saida: Array = []
	for a in atual:
		var pa: PackedVector2Array = a
		saida.append({"pontos": pa, "buraco": Geometry2D.is_polygon_clockwise(pa)})
	return saida


## Caixa de todos os pontos (curvas abertas também).
static func caixa(perfil: Variant) -> Rect2:
	var r := Rect2()
	var tem := false
	for c in _curvas(perfil):
		for q in pontos(c, 4):
			if not tem:
				r = Rect2(q, Vector2.ZERO)
				tem = true
			else:
				r = r.expand(q)
	return r


## Curva fechada de um retângulo, círculo (4 Béziers) ou polígono regular, para começar a desenhar.
static func retangulo(tam: Vector2, centro := Vector2.ZERO) -> Dictionary:
	var h := tam * 0.5
	return {"pontos": [[centro.x - h.x, centro.y - h.y], [centro.x + h.x, centro.y - h.y],
		[centro.x + h.x, centro.y + h.y], [centro.x - h.x, centro.y + h.y]], "fechado": true}


static func circulo(raio: float, centro := Vector2.ZERO) -> Dictionary:
	var k := raio * 0.5523  # alça do círculo por 4 cúbicas
	var P: Array = []
	for i in 4:
		var a := i * PI * 0.5
		var d := Vector2(cos(a), sin(a))
		var t := Vector2(-d.y, d.x) * k  # tangente
		var q := centro + d * raio
		P.append([q.x, q.y, -t.x, -t.y, t.x, t.y])
	return {"pontos": P, "fechado": true}


# ------------------------------------------------------------------ apoio
static func _curvas(perfil: Variant) -> Array:
	if typeof(perfil) == TYPE_DICTIONARY:
		return (perfil.get("curvas", []) as Array).filter(func(c): return typeof(c) == TYPE_DICTIONARY)
	return []


static func _ponto(v: Variant) -> Vector2:
	return Vector2(float(v[0]), float(v[1])) if typeof(v) == TYPE_ARRAY and (v as Array).size() >= 2 else Vector2.ZERO


static func _alca(v: Variant, i: int) -> Vector2:
	return Vector2(float(v[i]), float(v[i + 1])) if typeof(v) == TYPE_ARRAY and (v as Array).size() >= i + 2 else Vector2.ZERO


static func _area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5


## União de p com os polígonos de fora (buracos ficam com quem os tem): junta tudo o que encosta em p.
static func _somar(atual: Array, p: PackedVector2Array) -> Array:
	var junto := p
	var resto: Array = []
	var buracos: Array = []
	for a in atual:
		var pa: PackedVector2Array = a
		if Geometry2D.is_polygon_clockwise(pa):
			buracos.append(pa)
			continue
		var u := Geometry2D.merge_polygons(junto, pa)
		var fora := u.filter(func(x): return not Geometry2D.is_polygon_clockwise(x))
		if fora.size() == 1:
			junto = fora[0]
			for x in u:
				if Geometry2D.is_polygon_clockwise(x):
					buracos.append(x)
		else:
			resto.append(pa)
	# o que foi somado tapa os buracos que ele cobre
	var buracos_restantes: Array = []
	for b in buracos:
		var r := b as PackedVector2Array
		var rr := r.duplicate()
		rr.reverse()
		var sobra := Geometry2D.clip_polygons(rr, p)
		for s in sobra:
			if not Geometry2D.is_polygon_clockwise(s):
				var cw := (s as PackedVector2Array).duplicate()
				cw.reverse()
				buracos_restantes.append(cw)
	return [junto] + resto + buracos_restantes
