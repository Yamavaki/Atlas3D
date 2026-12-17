class_name MalhaEstrutura
extends RefCounted
## Transforma uma construção da receita (andares com nós e trechos de parede) em nós 3D.
## Entrada: dicionário da construção, materiais por nome, tamanho do pedaço (m). Saída: Node3D + contagem.
## Etapa 1: paredes retas em caixa, pilares nos cantos e piso dos cômodos. Emendas cortadas,
## curvas e aberturas entram na Etapa 2 sobre esta mesma entrada.


## A planta lógica de um andar: pontos dos nós, faces fechadas e o contorno de cada cômodo.
## Devolve {nos: {id: Vector2}, faces: [...], comodos: [{id, piso, contorno: PackedVector2Array}]}.
static func planta(andar: Dictionary) -> Dictionary:
	var nos := {}
	for n in andar.get("nos", []):
		nos[String(n.id)] = Vector2(float(n.p[0]), float(n.p[1]))
	var ligacoes: Array = []
	for t in andar.get("trechos", []):
		ligacoes.append([String(t.de), String(t.para)])
	var faces := GrafoPlanar.faces(nos, ligacoes)
	var comodos: Array = []
	for q in andar.get("comodos", []):
		var pt: Array = q.get("ponto", [0, 0])
		var f := GrafoPlanar.face_do_ponto(faces, Vector2(float(pt[0]), float(pt[1])))
		if f.is_empty():
			push_warning("Cômodo %s: o ponto não está dentro de nenhum espaço fechado." % q.get("id", "?"))
			continue
		comodos.append({"id": q.id, "piso": q.get("piso", ""), "contorno": f.pontos, "nos": f.nos})
	return {"nos": nos, "faces": faces, "comodos": comodos}


## Monta a construção. pedaco_m: paredes e pisos são cortados em pedaços deste tamanho
## (cada malha recebe poucas luzes no Compatibility, então pedaços menores iluminam melhor).
static func construir(c: Dictionary, mats: Dictionary, pedaco_m: float) -> Dictionary:
	var raiz := Node3D.new()
	raiz.name = String(c.get("id", "construcao"))
	var pos: Array = c.get("pos", [0, 0, 0])
	raiz.position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
	raiz.rotation_degrees.y = float(c.get("giro", 0))
	var pecas := 0
	for a in c.get("andares", []):
		var no_andar := Node3D.new()
		no_andar.name = "Andar_%s" % a.get("id", "?")
		no_andar.position.y = float(a.get("cota_m", 0))
		raiz.add_child(no_andar)
		var pl := planta(a)
		pecas += _paredes(no_andar, a, pl.nos, mats, pedaco_m)
		pecas += _pisos(no_andar, a, pl, mats, pedaco_m)
	return {"no": raiz, "pecas": pecas}


static func _paredes(pai: Node3D, a: Dictionary, nos: Dictionary, mats: Dictionary, pedaco_m: float) -> int:
	var no := Node3D.new()
	no.name = "Paredes"
	pai.add_child(no)
	var pe_direito := float(a.get("pe_direito_m", 3.0))
	var n := 0
	var grau := {}
	var esp_no := {}
	var dir_no := {}
	for t in a.get("trechos", []):
		var p0: Vector2 = nos.get(String(t.de), Vector2.ZERO)
		var p1: Vector2 = nos.get(String(t.para), Vector2.ZERO)
		var comp := p0.distance_to(p1)
		if comp < 1e-4:
			continue
		var dir := (p1 - p0) / comp
		var esp := float(t.get("espessura_m", 0.3))
		var alt := float(t.get("altura_m", pe_direito))
		var mat: Material = mats.get(String(t.get("material_a", "")))
		var ang := atan2(-dir.y, dir.x)
		for lado in [String(t.de), String(t.para)]:
			grau[lado] = int(grau.get(lado, 0)) + 1
			esp_no[lado] = maxf(float(esp_no.get(lado, 0.0)), esp)
			if not dir_no.has(lado):
				dir_no[lado] = ang
		# o trecho vai de face a face dos pilares: encolhe meia espessura em cada ponta
		var ini := esp * 0.5
		var fim := comp - esp * 0.5
		var feito := ini
		var i := 0
		while feito < fim - 0.001:
			var L := minf(pedaco_m, fim - feito)
			var centro := p0 + dir * (feito + L * 0.5)
			no.add_child(_caixa("Parede_%s_%d" % [t.id, i], Vector3(L, alt, esp), Vector3(centro.x, alt * 0.5, centro.y), ang, mat))
			feito += L
			i += 1
			n += 1
	# pilar quadrado em cada nó: fecha o canto sem sobrepor duas paredes (sem cintilar no topo)
	for id in grau:
		var p: Vector2 = nos[id]
		var e: float = esp_no[id]
		var mat_p: Material = null
		for t in a.get("trechos", []):
			if String(t.de) == id or String(t.para) == id:
				mat_p = mats.get(String(t.get("material_a", "")))
				break
		no.add_child(_caixa("Pilar_%s" % id, Vector3(e, pe_direito, e), Vector3(p.x, pe_direito * 0.5, p.y), dir_no[id], mat_p))
		n += 1
	return n


static func _caixa(nome: String, tam: Vector3, pos: Vector3, ang: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nome
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = ang
	return mi


## Piso de cada cômodo, recortado na face de dentro das paredes e dividido em pedaços.
static func _pisos(pai: Node3D, a: Dictionary, pl: Dictionary, mats: Dictionary, pedaco_m: float) -> int:
	var no := Node3D.new()
	no.name = "Piso"
	pai.add_child(no)
	var esp_trecho := {}
	for t in a.get("trechos", []):
		esp_trecho[_chave(String(t.de), String(t.para))] = float(t.get("espessura_m", 0.3))
	var n := 0
	for q in pl.comodos:
		# recua o contorno meia espessura (a maior das paredes do cômodo, por enquanto)
		var esp := 0.0
		var ids: Array = q.nos
		for i in ids.size():
			esp = maxf(esp, float(esp_trecho.get(_chave(ids[i], ids[(i + 1) % ids.size()]), 0.0)))
		var contornos := Geometry2D.offset_polygon(q.contorno, -esp * 0.5, Geometry2D.JOIN_MITER)
		var mat: Material = mats.get(String(q.piso))
		for cont in contornos:
			if Geometry2D.is_polygon_clockwise(cont):
				continue  # furo
			var cx := Vetor2D.caixa(cont)
			var x0 := floorf(cx.position.x / pedaco_m) * pedaco_m
			var z0 := floorf(cx.position.y / pedaco_m) * pedaco_m
			var x := x0
			while x < cx.end.x - 1e-4:
				var z := z0
				while z < cx.end.y - 1e-4:
					var ret := PackedVector2Array([Vector2(x, z), Vector2(x + pedaco_m, z), Vector2(x + pedaco_m, z + pedaco_m), Vector2(x, z + pedaco_m)])
					for parte in Geometry2D.intersect_polygons(cont, ret):
						var mi := _malha_plana(parte, mat)
						if mi:
							mi.name = "Piso_%s_%d_%d" % [q.id, roundi(x / pedaco_m), roundi(z / pedaco_m)]
							no.add_child(mi)
							n += 1
					z += pedaco_m
				x += pedaco_m
	return n


## Polígono plano no chão (y = 0), virado para cima.
static func _malha_plana(P: PackedVector2Array, mat: Material) -> MeshInstance3D:
	var tri := Geometry2D.triangulate_polygon(P)
	if tri.is_empty():
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in range(0, tri.size(), 3):
		var a := P[tri[i]]
		var b := P[tri[i + 1]]
		var c := P[tri[i + 2]]
		# o Godot desenha a frente no sentido horário: visto de cima, (b-a)x(c-a) tem de apontar para baixo
		var va := Vector3(a.x, 0, a.y)
		var vb := Vector3(b.x, 0, b.y)
		var vc := Vector3(c.x, 0, c.y)
		if (vb - va).cross(vc - va).y > 0:
			var tmp := vb
			vb = vc
			vc = tmp
		for v in [va, vb, vc]:
			st.set_uv(Vector2(v.x, v.z))
			st.add_vertex(v)
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	return mi


static func _chave(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a
