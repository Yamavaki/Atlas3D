class_name MalhaCaverna
extends RefCounted
## Peças de malha só das cavernas: chão com relevo e a capa de rocha por cima de cada salão (o "telhado"
## da caverna, que some quando o foco entra, como o telhado das casas). As paredes são as de sempre.
## Contas puras com SurfaceTool (sem nó nem recurso de render): podem rodar em qualquer thread.

const CAPA_ESPESSURA := 0.6  ## m: a capa passa da parede para tapar o topo dela
const CAPA_RUIDO := 0.5  ## m de sobe e desce na capa


## Superfície do polígono P (espaço da construção) com furos, em grade de "celula" m, altura y0 + altura do
## relevo + ruído (amplitude amp). Triângulos por pedaço do pac, virados para cima.
static func superficie(pac: PacoteMalha, P: PackedVector2Array, furos: Array, rel: Relevo, y0: float, mat: String, celula: float, ruido: FastNoiseLite = null, amp := 0.0) -> void:
	if P.size() < 3:
		return
	var pts := PackedVector2Array()
	for p in P:
		pts.append(p)
	for f in furos:
		for p in f:
			pts.append(p)
	var polis: Array = [P]
	polis.append_array(furos)
	var reg := RegiaoRapida.de(polis, false, celula, maxf(2.0, celula * 2.0))
	var margem := celula * 0.35
	var cx := reg.caixa
	var y := floorf(cx.position.y / celula) * celula
	while y <= cx.end.y:
		var iv := reg.intervalos(y)
		for k in range(0, iv.size(), 2):
			var x := ceilf(iv[k] / celula) * celula
			while x <= iv[k + 1]:
				var q := Vector2(x, y)
				if x - iv[k] >= margem and iv[k + 1] - x >= margem and reg.longe(q, margem):
					pts.append(q)
				x += celula
		y += celula
	var ids := Geometry2D.triangulate_delaunay(pts)
	var alturas := PackedFloat32Array()
	alturas.resize(pts.size())
	for i in pts.size():
		var p := pts[i]
		var h := y0 + (rel.altura_em(p) if rel else 0.0)
		if ruido and amp > 0.0:
			h += ruido.get_noise_2d(p.x, p.y) * amp
		alturas[i] = h
	for i in range(0, ids.size(), 3):
		var a := pts[ids[i]]
		var b := pts[ids[i + 1]]
		var c := pts[ids[i + 2]]
		var m := (a + b + c) / 3.0
		if not reg.dentro(m):
			continue
		var A := Vector3(a.x, alturas[ids[i]], a.y)
		var B := Vector3(b.x, alturas[ids[i + 1]], b.y)
		var C := Vector3(c.x, alturas[ids[i + 2]], c.y)
		var n := (B - A).cross(C - A).normalized()
		if n.y < 0.0:
			n = -n
		if n.length_squared() < 0.5:
			continue
		PacoteMalha.tri(pac.superficie(pac.chave(m), mat), A, B, C, n, a, b, c)


## A capa de cima do salão: o contorno crescido pela parede, na altura do teto (y0) com ruído.
static func capa(pac: PacoteMalha, contorno: PackedVector2Array, rel: Relevo, y0: float, mat: String, celula: float, semente: int) -> void:
	var cresc := Geometry2D.offset_polygon(contorno, CAPA_ESPESSURA, Geometry2D.JOIN_ROUND)
	if cresc.is_empty():
		return
	var ruido := FastNoiseLite.new()
	ruido.seed = semente
	ruido.frequency = 0.3
	for P: PackedVector2Array in cresc:
		if Geometry2D.is_polygon_clockwise(P) == Geometry2D.is_polygon_clockwise(cresc[0]):
			superficie(pac, P, [], rel, y0 + CAPA_RUIDO * 0.5, mat, celula * 2.0, ruido, CAPA_RUIDO)

