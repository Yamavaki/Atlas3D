class_name RegiaoRapida
extends RefCounted
## Área feita de polígonos com consultas rápidas para contornos de milhares de pontos (cavernas): ponto
## dentro, trechos de uma linha horizontal que ficam dentro e "longe da borda". As arestas ficam em faixas
## horizontais (dentro, linhas) e numa grade (borda), então cada consulta olha só as arestas de perto.
## Modo "par" (par ou ímpar: polígono dentro de polígono é buraco) ou "uniao" (qualquer polígono conta,
## todos no mesmo sentido). Contas puras: pode rodar em qualquer thread.

var _ax := PackedFloat32Array()
var _ay := PackedFloat32Array()
var _bx := PackedFloat32Array()
var _by := PackedFloat32Array()
var _uniao := false
var _y0 := 0.0
var _faixa := 1.0
var _faixas: Array[PackedInt32Array] = []
var _g0 := Vector2.ZERO
var _lado := 2.0
var _gn := Vector2i.ZERO
var _grade: Array[PackedInt32Array] = []
var caixa := Rect2()


static func de(polis: Array, uniao := false, faixa := 1.0, lado := 2.0) -> RegiaoRapida:
	var r := RegiaoRapida.new()
	r._uniao = uniao
	r._faixa = maxf(faixa, 0.05)
	r._lado = maxf(lado, 0.1)
	var primeiro := true
	for P: PackedVector2Array in polis:
		var n := P.size()
		if n < 3:
			continue
		var horario := Geometry2D.is_polygon_clockwise(P) if uniao else false
		for i in n:
			var a := P[i]
			var b := P[(i + 1) % n]
			if horario:
				var t := a
				a = b
				b = t
			r._ax.append(a.x)
			r._ay.append(a.y)
			r._bx.append(b.x)
			r._by.append(b.y)
			r.caixa = Rect2(a, Vector2.ZERO) if primeiro else r.caixa.expand(a)
			primeiro = false
	if primeiro:
		return r
	var cx := r.caixa
	r._y0 = cx.position.y
	var nf := int(ceil(cx.size.y / r._faixa)) + 1
	r._faixas.resize(nf)
	r._g0 = cx.position
	r._gn = Vector2i(int(ceil(cx.size.x / r._lado)) + 1, int(ceil(cx.size.y / r._lado)) + 1)
	r._grade.resize(r._gn.x * r._gn.y)
	for e in r._ax.size():
		var ylo := minf(r._ay[e], r._by[e])
		var yhi := maxf(r._ay[e], r._by[e])
		for f in range(clampi(int((ylo - r._y0) / r._faixa), 0, nf - 1), clampi(int((yhi - r._y0) / r._faixa), 0, nf - 1) + 1):
			r._faixas[f].append(e)
		var xlo := minf(r._ax[e], r._bx[e])
		var xhi := maxf(r._ax[e], r._bx[e])
		for gj in range(clampi(int((ylo - r._g0.y) / r._lado), 0, r._gn.y - 1), clampi(int((yhi - r._g0.y) / r._lado), 0, r._gn.y - 1) + 1):
			for gi in range(clampi(int((xlo - r._g0.x) / r._lado), 0, r._gn.x - 1), clampi(int((xhi - r._g0.x) / r._lado), 0, r._gn.x - 1) + 1):
				r._grade[gj * r._gn.x + gi].append(e)
	return r


func vazia() -> bool:
	return _ax.is_empty()


## As arestas que cruzam a linha y, como pares [x, sentido] ordenados por x.
func _cortes(y: float) -> Array:
	var saida: Array = []
	if vazia():
		return saida
	var f := int(floor((y - _y0) / _faixa))
	if f < 0 or f >= _faixas.size():
		return saida
	for e in _faixas[f]:
		var ay := _ay[e]
		var by := _by[e]
		if (ay <= y) == (by <= y):
			continue
		var x := _ax[e] + (y - ay) / (by - ay) * (_bx[e] - _ax[e])
		saida.append(Vector2(x, 1.0 if by > ay else -1.0))
	saida.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
	return saida


## Trechos [x0, x1, x0, x1, ...] da linha y que ficam dentro.
func intervalos(y: float) -> PackedFloat32Array:
	var saida := PackedFloat32Array()
	var conta := 0
	var aberto := 0.0
	for c: Vector2 in _cortes(y):
		var antes := _dentro_de(conta)
		conta += int(c.y) if _uniao else 1
		var depois := _dentro_de(conta)
		if not antes and depois:
			aberto = c.x
		elif antes and not depois:
			saida.append(aberto)
			saida.append(c.x)
	return saida


func _dentro_de(conta: int) -> bool:
	return conta != 0 if _uniao else conta % 2 == 1


func dentro(p: Vector2) -> bool:
	if vazia() or not caixa.has_point(p):
		return false
	var iv := intervalos(p.y)
	for k in range(0, iv.size(), 2):
		if p.x >= iv[k] and p.x <= iv[k + 1]:
			return true
	return false


## Nenhuma aresta a menos de d (d <= lado da grade).
func longe(p: Vector2, d: float) -> bool:
	if vazia():
		return true
	var gi0 := clampi(int(floor((p.x - d - _g0.x) / _lado)), 0, _gn.x - 1)
	var gi1 := clampi(int(floor((p.x + d - _g0.x) / _lado)), 0, _gn.x - 1)
	var gj0 := clampi(int(floor((p.y - d - _g0.y) / _lado)), 0, _gn.y - 1)
	var gj1 := clampi(int(floor((p.y + d - _g0.y) / _lado)), 0, _gn.y - 1)
	var d2 := d * d
	for gj in range(gj0, gj1 + 1):
		for gi in range(gi0, gi1 + 1):
			for e in _grade[gj * _gn.x + gi]:
				var a := Vector2(_ax[e], _ay[e])
				var b := Vector2(_bx[e], _by[e])
				if Geometry2D.get_closest_point_to_segment(p, a, b).distance_squared_to(p) < d2:
					return false
	return true
