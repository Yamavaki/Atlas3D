class_name Fundacao
extends RefCounted
## Fundação automática: onde o chão desce embaixo de uma casa, uma saia de pedra vai do piso do andar de
## baixo até o terreno (um pouco para dentro dele). Nada disso é gravado: sai da casa e do terreno.
## Entrada: a construção e o Terreno. Saída: ArrayMesh no mundo, ou null (casa encostada no chão).

const PASSO := 0.5  ## m entre amostras ao longo da borda
const ENTERRA := 0.25  ## m: a saia entra no chão (o pincel mexe o chão sem abrir fresta)
const MINIMO := 0.05  ## m: abaixo disto de vão, não faz fundação


static func malha(c: Dictionary, t: Terreno) -> ArrayMesh:
	return de_arrays(arrays(c, t))


## A malha a partir de arrays() (na linha principal); null se vazio.
static func de_arrays(a: Array) -> ArrayMesh:
	if a.is_empty():
		return null
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


## Só as contas (sem recurso de render): pode rodar em qualquer thread. [] = sem fundação.
static func arrays(c: Dictionary, t: Terreno) -> Array:
	if EdicaoCavernas.e_caverna(c):
		return []  # a caverna fica no chão (ou embaixo dele): sem saia de pedra
	var A := Construcoes.andar_de_baixo(c)
	if A.is_empty() or t == null:
		return []
	var topo := Construcoes.cota_mundo(c, A)
	var meia := 0.1
	for tf in EdicaoAndares.trechos_de_fora(A):
		meia = maxf(meia, float(tf.get("espessura_m", 0.2)) * 0.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tem := false
	for P0 in Construcoes.pegada(c):
		var cresc := Geometry2D.offset_polygon(P0, meia + 0.005, Geometry2D.JOIN_MITER)
		if cresc.is_empty():
			continue
		var P: PackedVector2Array = cresc[0]
		var ccw := Vetor2D.area(P) > 0.0
		var u := 0.0
		for i in P.size():
			var a := P[i]
			var b := P[(i + 1) % P.size()]
			var L := a.distance_to(b)
			if L < 1e-4:
				continue
			var d := (b - a) / L
			# normal para fora: à direita de a→b num contorno anti-horário (x, y)
			var n2 := Vector2(d.y, -d.x) if ccw else Vector2(-d.y, d.x)
			var n := Vector3(n2.x, 0.0, n2.y)
			var k := maxi(1, ceili(L / PASSO))
			for s in k:
				var p := a.lerp(b, float(s) / k)
				var q := a.lerp(b, float(s + 1) / k)
				var hp := t.altura_em(p)
				var hq := t.altura_em(q)
				if topo - hp < MINIMO and topo - hq < MINIMO:
					continue
				var up := u + L * float(s) / k
				var uq := u + L * float(s + 1) / k
				_quad(st, p, q, topo, hp - ENTERRA, hq - ENTERRA, n, up, uq, ccw)
				tem = true
			u += L
	if not tem:
		return []
	st.generate_tangents()
	return st.commit_to_arrays()


## Pedra em fiadas, feita no shader (fundacao.gdshader): não precisa de textura de arquivo.
static func material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://mundo/terreno/fundacao.gdshader")
	return m


static func _quad(st: SurfaceTool, p: Vector2, q: Vector2, topo: float, bp: float, bq: float, n: Vector3, up: float, uq: float, ccw: bool) -> void:
	var v := [Vector3(p.x, topo, p.y), Vector3(q.x, topo, q.y), Vector3(q.x, bq, q.y), Vector3(p.x, bp, p.y)]
	var uv := [Vector2(up, 0.0), Vector2(uq, 0.0), Vector2(uq, topo - bq), Vector2(up, topo - bp)]
	# frente para fora (o Godot desenha a face com os vértices no sentido horário visto de frente)
	var ordem := [0, 2, 1, 0, 3, 2] if ccw else [0, 1, 2, 0, 2, 3]
	for i in ordem:
		st.set_normal(n)
		st.set_uv(uv[i])
		st.add_vertex(v[i])
