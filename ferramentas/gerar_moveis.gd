extends SceneTree
## Gera os móveis próprios (estilizados, sem licença de terceiros) em assets/proprios/modelos/*.res e o
## catalogo.json da pasta. Cada superfície da malha é uma parte que muda de cor (Tampo, Pés...).
## Rodar: godot --headless --path . -s res://ferramentas/gerar_moveis.gd

const PASTA := "res://assets/proprios"
const JEITOS := ["reta", "ponta", "canto", "curva", "t", "cruz", "solo"]
## Braços de cada jeito (peça de 1 m; a casa vai de -0,5 a 0,5): +X = 0°, +Z = 270° (Modulares).
const BRACOS := {"reta": [Vector3.RIGHT, Vector3.LEFT], "ponta": [Vector3.RIGHT], "canto": [Vector3.RIGHT, Vector3.BACK],
	"t": [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK], "cruz": [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD], "solo": []}



func _init() -> void:
	var cat: Array = []
	cat.append(_salvar("mesa_taverna", "Mesa de taverna", "moveis", _mesa(), {"Tampo": "#8a5a3a", "Pés": "#5b3a24"}, {"tipo": "sobe"}, ["taverna", "madeira"]))
	cat.append(_salvar("mesa_redonda", "Mesa redonda", "moveis", _mesa_redonda(), {"Tampo": "#94643f", "Pé": "#5b3a24"}, {"tipo": "sobe"}, ["taverna", "madeira"]))
	cat.append(_salvar("cadeira", "Cadeira", "moveis", _cadeira(), {"Assento": "#9a6a42", "Estrutura": "#5b3a24"}, {"tipo": "sobe", "topo": 0.48}, ["taverna", "madeira"]))
	cat.append(_salvar("banco", "Banco", "moveis", _banco(), {"Assento": "#8f6240", "Pés": "#5b3a24"}, {"tipo": "sobe"}, ["taverna", "madeira"]))
	cat.append(_salvar("armario", "Armário", "moveis", _armario(), {"Corpo": "#6e4529", "Portas": "#8a5a3a", "Puxadores": "#c9a24a"}, {"tipo": "barra", "tapa_visao": true}, ["quarto", "madeira"]))
	cat.append(_salvar("estante", "Estante", "moveis", _estante(), {"Estrutura": "#6e4529", "Livros": "#7a2e2e", "Livros 2": "#2e4a7a"}, {"tipo": "barra", "tapa_visao": true}, ["biblioteca", "livros"]))
	cat.append(_salvar("cama", "Cama", "moveis", _cama(), {"Estrutura": "#6e4529", "Colchão": "#e8e0cc", "Coberta": "#7a3b3b", "Travesseiro": "#f2eee4"}, {"tipo": "sobe", "topo": 0.46}, ["quarto"]))
	cat.append(_salvar("balcao", "Balcão", "moveis", _balcao(), {"Tampo": "#8a5a3a", "Frente": "#6e4529"}, {"tipo": "barra"}, ["taverna", "loja"]))
	cat.append(_salvar("tapete", "Tapete", "diversos", _tapete(), {"Fundo": "#8c3a2e", "Borda": "#d8b25a"}, {"tipo": "passa"}, ["casa"]))
	cat.append(_salvar("barril_simples", "Barril", "recipientes", _barril(), {"Madeira": "#8a5a3a", "Aros": "#4a4a4f"}, {"tipo": "sobe"}, ["taverna", "adega"]))
	cat.append(_salvar("caixote_simples", "Caixote", "recipientes", _caixote(), {"Tábuas": "#a07a4a", "Reforços": "#6e4f2e"}, {"tipo": "sobe"}, ["armazém", "porto"]))
	cat.append(_salvar("bau", "Baú", "recipientes", _bau(), {"Madeira": "#7a4a2a", "Ferragens": "#b8963c"}, {"tipo": "sobe"}, ["tesouro"]))
	cat.append(_salvar("vaso_planta", "Vaso com planta", "natureza", _vaso(), {"Vaso": "#a8553a", "Folhas": "#4f7d3a"}, {"tipo": "barra"}, ["casa", "planta"]))
	cat.append(_salvar("pedra_baixa", "Pedra", "natureza", _pedra(0.9, 0.45, 1), {"Pedra": "#8b8a85"}, {"tipo": "sobe"}, ["rocha"]))
	cat.append(_salvar("rocha_alta", "Rocha alta", "natureza", _pedra(1.4, 1.8, 2), {"Pedra": "#7e7d78"}, {"tipo": "barra", "tapa_visao": true}, ["rocha"]))
	cat.append(_salvar("arbusto", "Arbusto", "natureza", _arbusto(), {"Folhas": "#4a7a35"}, {"tipo": "barra"}, ["planta"]))
	cat.append(_salvar("tufo_grama", "Tufo de grama", "natureza", _grama(), {"Folhas": "#6a9a40"}, {"tipo": "passa"}, ["planta", "espalhar"]))
	cat.append(_salvar("flores", "Flores", "natureza", _flores(), {"Folhas": "#5a8a3a", "Pétalas": "#e0c040"}, {"tipo": "passa"}, ["planta", "espalhar"]))
	# modulares (A7): uma peça por jeito; a de entrada (navegador) aponta para todas
	for conj in [["balcao_mod", "Balcão modular", {"Tampo": "#8a5a3a", "Frente": "#6e4529"}, {"tipo": "barra"}, ["taverna", "loja", "modular"]],
			["cerca", "Cerca", {"Postes": "#6e4f2e", "Tábuas": "#9a7448"}, {"tipo": "barra"}, ["quintal", "fazenda", "modular"]]]:
		var pecas := {}
		for jeito in JEITOS:
			var pid := "%s_%s" % [conj[0], jeito]
			var e := _salvar(pid, "%s (%s)" % [conj[1], jeito], "construcao", _modular(String(conj[0]), String(jeito)), conj[2], conj[3], conj[4])
			e["tamanho"] = [1.0, e.tamanho[1], 1.0]  # ocupa a casa inteira (a grade escala)
			e["oculto"] = true
			cat.append(e)
			pecas[jeito] = pid
		var base: Dictionary = cat[-JEITOS.size()].duplicate(true)  # a reta
		base.id = conj[0]
		base.nome = conj[1]
		base.erase("oculto")
		base["modular"] = {"pecas": pecas, "lado": 1.0}
		cat.append(base)
	var f := FileAccess.open(PASTA.path_join("catalogo.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"assets": cat}, "\t", false) + "\n")
	f.close()
	print("gerados: ", cat.size())
	quit()


# ------------------------------------------------------------------ salvar
## partes: nome -> cor (na ordem das superfícies de "malhas").
func _salvar(id: String, nome: String, cat: String, malhas: Array, partes: Dictionary, hitbox: Dictionary, tags: Array) -> Dictionary:
	var m := ArrayMesh.new()
	var nomes := partes.keys()
	var tris := 0
	for i in malhas.size():
		var st: SurfaceTool = malhas[i]
		var arr := st.commit_to_arrays()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mat := StandardMaterial3D.new()
		mat.resource_name = String(nomes[i])
		mat.albedo_color = Color.from_string(partes[nomes[i]], Color.WHITE)
		mat.roughness = 0.85
		m.surface_set_material(i, mat)
		tris += floori((arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3.0) if arr[Mesh.ARRAY_INDEX] else floori((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3.0)
	var arq := PASTA.path_join("modelos/%s.res" % id)
	var err := ResourceSaver.save(m, arq)
	if err != OK:
		push_error("não salvou %s (%d)" % [arq, err])
	var aabb := m.get_aabb()
	return {"id": id, "nome": nome, "categoria": cat, "arquivo": "modelos/" + id, "tris": tris,
		"tamanho": [snappedf(aabb.size.x, 0.01), snappedf(aabb.end.y, 0.01), snappedf(aabb.size.z, 0.01)],
		"partes": nomes, "hitbox": hitbox, "tags": tags}


func _nova() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


# ------------------------------------------------------------------ primitivas
## Caixa com chanfro pequeno nas arestas de cima (fica menos "caixa de papelão").
func _caixa(st: SurfaceTool, c: Vector3, t: Vector3, giro := 0.0) -> void:
	var h := t * 0.5
	var b := Basis(Vector3.UP, giro)
	var faces := [
		[Vector3.UP, Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1), Vector3(-1, 1, 1)],
		[Vector3.DOWN, Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, -1, -1), Vector3(-1, -1, -1)],
		[Vector3.FORWARD, Vector3(1, -1, -1), Vector3(-1, -1, -1), Vector3(-1, 1, -1), Vector3(1, 1, -1)],
		[Vector3.BACK, Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)],
		[Vector3.LEFT, Vector3(-1, -1, -1), Vector3(-1, -1, 1), Vector3(-1, 1, 1), Vector3(-1, 1, -1)],
		[Vector3.RIGHT, Vector3(1, -1, 1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1)],
	]
	for f in faces:
		var n: Vector3 = b * (f[0] as Vector3)
		var p: Array = []
		for k in range(1, 5):
			p.append(c + b * ((f[k] as Vector3) * h))
		_quad(st, p[0], p[1], p[2], p[3], n)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	# ordem dos vértices conforme a normal (o Godot desenha a frente no sentido horário)
	var tri_n := (b - a).cross(c - a)
	var pts := [a, b, c, a, c, d] if tri_n.dot(n) < 0.0 else [a, c, b, a, d, c]
	for p in pts:
		st.set_normal(n)
		st.set_uv(Vector2(p.x + p.z, p.y))
		st.add_vertex(p)


func _cilindro(st: SurfaceTool, base: Vector3, r0: float, r1: float, alt: float, lados := 12, tampa := true, bojo := 0.0) -> void:
	var aneis := 4 if bojo > 0.0 else 1
	for j in aneis:
		var t0 := float(j) / aneis
		var t1 := float(j + 1) / aneis
		var ra := lerpf(r0, r1, t0) + bojo * sin(PI * t0)
		var rb := lerpf(r0, r1, t1) + bojo * sin(PI * t1)
		for i in lados:
			var a0 := TAU * i / lados
			var a1 := TAU * (i + 1) / lados
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			var p00 := base + d0 * ra + Vector3.UP * alt * t0
			var p10 := base + d1 * ra + Vector3.UP * alt * t0
			var p11 := base + d1 * rb + Vector3.UP * alt * t1
			var p01 := base + d0 * rb + Vector3.UP * alt * t1
			var inc := (ra - rb) / maxf(alt / aneis, 0.001)
			var n0 := (d0 + Vector3.UP * inc).normalized()
			var n1 := (d1 + Vector3.UP * inc).normalized()
			_tri(st, [p00, p10, p11], [n0, n1, n1], (n0 + n1).normalized())
			_tri(st, [p00, p11, p01], [n0, n1, n0], (n0 + n1).normalized())
	if tampa:
		var topo := base + Vector3.UP * alt
		for i in lados:
			var a0 := TAU * i / lados
			var a1 := TAU * (i + 1) / lados
			_tri(st, [topo, topo + Vector3(cos(a1), 0, sin(a1)) * r1, topo + Vector3(cos(a0), 0, sin(a0)) * r1], [Vector3.UP, Vector3.UP, Vector3.UP], Vector3.UP)


## Triângulo com a frente para o lado de n_ref (o Godot desenha a frente no sentido horário).
func _tri(st: SurfaceTool, p: Array, n: Array, n_ref: Vector3) -> void:
	var ordem := [0, 1, 2] if ((p[1] - p[0]) as Vector3).cross(p[2] - p[0]).dot(n_ref) < 0.0 else [0, 2, 1]
	for k in ordem:
		st.set_normal(n[k])
		st.set_uv(Vector2((p[k] as Vector3).x + (p[k] as Vector3).z, (p[k] as Vector3).y))
		st.add_vertex(p[k])


## Bola achatada e irregular (pedra, arbusto): icosfera com ruído.
func _bolha(st: SurfaceTool, c: Vector3, raio: Vector3, semente: int, forca := 0.25, achatar_base := true) -> void:
	var sm := SphereMesh.new()
	sm.radial_segments = 10
	sm.rings = 6
	var arr := sm.get_mesh_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var rng := RandomNumberGenerator.new()
	var desloc := {}
	var pts: Array = []
	for v in vs:
		var chave := Vector3i((v * 1000.0).round())
		if not desloc.has(chave):
			rng.seed = hash(chave) + semente
			desloc[chave] = 1.0 + rng.randf_range(-forca, forca)
		var p: Vector3 = (v / 0.5) * float(desloc[chave])
		p = p * raio
		if achatar_base:
			p.y = maxf(p.y, -raio.y * 0.15)
		pts.append(c + p + Vector3.UP * raio.y * 0.15)
	var tmp := SurfaceTool.new()
	tmp.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(0, idx.size(), 3):
		for q in [idx[k], idx[k + 1], idx[k + 2]]:
			tmp.set_uv(Vector2(pts[q].x, pts[q].y))
			tmp.add_vertex(pts[q])
	tmp.generate_normals()
	var a2 := tmp.commit_to_arrays()
	var v2: PackedVector3Array = a2[Mesh.ARRAY_VERTEX]
	var n2: PackedVector3Array = a2[Mesh.ARRAY_NORMAL]
	for i in v2.size():
		st.set_normal(n2[i])
		st.set_uv(Vector2(v2[i].x + v2[i].z, v2[i].y))
		st.add_vertex(v2[i])


# ------------------------------------------------------------------ móveis
func _pes(st: SurfaceTool, larg: float, prof: float, alt: float, grossura: float, recuo: float) -> void:
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_caixa(st, Vector3(sx * (larg * 0.5 - recuo), alt * 0.5, sz * (prof * 0.5 - recuo)), Vector3(grossura, alt, grossura))


func _mesa() -> Array:
	var tampo := _nova()
	_caixa(tampo, Vector3(0, 0.74, 0), Vector3(1.6, 0.07, 0.9))
	var pes := _nova()
	_pes(pes, 1.6, 0.9, 0.705, 0.09, 0.12)
	_caixa(pes, Vector3(0, 0.62, 0.33), Vector3(1.2, 0.08, 0.04))
	_caixa(pes, Vector3(0, 0.62, -0.33), Vector3(1.2, 0.08, 0.04))
	return [tampo, pes]


func _mesa_redonda() -> Array:
	var tampo := _nova()
	_cilindro(tampo, Vector3(0, 0.7, 0), 0.6, 0.6, 0.06, 20)
	var pe := _nova()
	_cilindro(pe, Vector3(0, 0.0, 0), 0.32, 0.06, 0.08, 12)
	_cilindro(pe, Vector3(0, 0.08, 0), 0.07, 0.06, 0.62, 10, false)
	return [tampo, pe]


func _cadeira() -> Array:
	var assento := _nova()
	_caixa(assento, Vector3(0, 0.45, 0), Vector3(0.46, 0.05, 0.44))
	var estr := _nova()
	_pes(estr, 0.46, 0.44, 0.425, 0.05, 0.04)
	for sx in [-1, 1]:
		_caixa(estr, Vector3(sx * 0.19, 0.72, -0.19), Vector3(0.05, 0.5, 0.05))
	_caixa(estr, Vector3(0, 0.88, -0.19), Vector3(0.43, 0.12, 0.04))
	_caixa(estr, Vector3(0, 0.68, -0.19), Vector3(0.38, 0.06, 0.03))
	return [assento, estr]


func _banco() -> Array:
	var a := _nova()
	_caixa(a, Vector3(0, 0.43, 0), Vector3(1.4, 0.06, 0.34))
	var p := _nova()
	for sx in [-1, 1]:
		_caixa(p, Vector3(sx * 0.55, 0.2, 0), Vector3(0.06, 0.4, 0.3))
	_caixa(p, Vector3(0, 0.18, 0), Vector3(1.1, 0.05, 0.04))
	return [a, p]


func _armario() -> Array:
	var corpo := _nova()
	_caixa(corpo, Vector3(0, 0.06, 0), Vector3(1.04, 0.12, 0.54))
	_caixa(corpo, Vector3(0, 1.98, 0), Vector3(1.08, 0.06, 0.56))
	_caixa(corpo, Vector3(0, 1.02, -0.01), Vector3(1.0, 1.84, 0.5))
	var portas := _nova()
	for sx in [-1, 1]:
		_caixa(portas, Vector3(sx * 0.25, 1.02, 0.255), Vector3(0.47, 1.76, 0.03))
	var pux := _nova()
	for sx in [-1, 1]:
		_caixa(pux, Vector3(sx * 0.05, 1.05, 0.285), Vector3(0.025, 0.14, 0.03))
	return [corpo, portas, pux]


func _estante() -> Array:
	var e := _nova()
	for sx in [-1, 1]:
		_caixa(e, Vector3(sx * 0.48, 0.95, 0), Vector3(0.04, 1.9, 0.34))
	for y in [0.04, 0.5, 0.96, 1.42, 1.88]:
		_caixa(e, Vector3(0, y, 0), Vector3(0.92, 0.035, 0.34))
	_caixa(e, Vector3(0, 0.95, -0.16), Vector3(0.92, 1.9, 0.02))
	var l1 := _nova()
	var l2 := _nova()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for prat in [0.06, 0.52, 0.98, 1.44]:
		var x := -0.44
		var k := 0
		while x < 0.4:
			var w := rng.randf_range(0.03, 0.07)
			var h := rng.randf_range(0.28, 0.4)
			_caixa(l1 if k % 3 != 1 else l2, Vector3(x + w * 0.5, prat + h * 0.5 + 0.02, 0.02), Vector3(w, h, rng.randf_range(0.2, 0.26)))
			x += w + 0.005
			k += 1
	return [e, l1, l2]


func _cama() -> Array:
	var est := _nova()
	_caixa(est, Vector3(0, 0.2, 0), Vector3(1.0, 0.18, 2.0))
	_pes(est, 1.0, 2.0, 0.12, 0.08, 0.05)
	_caixa(est, Vector3(0, 0.5, -0.99), Vector3(1.04, 0.9, 0.06))
	_caixa(est, Vector3(0, 0.33, 0.99), Vector3(1.04, 0.5, 0.06))
	var colchao := _nova()
	_caixa(colchao, Vector3(0, 0.36, -0.05), Vector3(0.94, 0.14, 1.86))
	var coberta := _nova()
	_caixa(coberta, Vector3(0, 0.44, 0.3), Vector3(0.98, 0.04, 1.2))
	var trav := _nova()
	_caixa(trav, Vector3(0, 0.48, -0.75), Vector3(0.6, 0.1, 0.3))
	return [est, colchao, coberta, trav]


func _balcao() -> Array:
	var tampo := _nova()
	_caixa(tampo, Vector3(0, 1.04, 0), Vector3(1.5, 0.06, 0.62))
	var frente := _nova()
	_caixa(frente, Vector3(0, 0.505, 0.0), Vector3(1.5, 1.01, 0.5))
	_caixa(frente, Vector3(0, 0.05, 0.02), Vector3(1.5, 0.1, 0.52))
	return [tampo, frente]


# ------------------------------------------------------------------ modulares
func _modular(conj: String, jeito: String) -> Array:
	if conj == "cerca":
		return _cerca(jeito)
	var tampo := _nova()
	var frente := _nova()
	if jeito == "curva":
		_arco(tampo, Vector3(0.5, 1.01, 0.5), 0.5 - 0.31, 0.5 + 0.31, 1.01, 1.07)
		_arco(frente, Vector3(0.5, 0, 0.5), 0.25, 0.75, 0.0, 1.01)
		return [tampo, frente]
	if jeito == "solo":
		_caixa(tampo, Vector3(0, 1.04, 0), Vector3(0.9, 0.06, 0.62))
		_caixa(frente, Vector3(0, 0.505, 0), Vector3(0.9, 1.01, 0.5))
		return [tampo, frente]
	_caixa(tampo, Vector3(0, 1.04, 0), Vector3(0.62, 0.06, 0.62))
	_caixa(frente, Vector3(0, 0.505, 0), Vector3(0.5, 1.01, 0.5))
	for d: Vector3 in BRACOS[jeito]:
		var ao_longo := Vector3(absf(d.x), 0, absf(d.z))
		var de_lado := Vector3.ONE - ao_longo - Vector3.UP
		_caixa(tampo, d * (0.31 + 0.095) + Vector3.UP * 1.04, ao_longo * 0.19 + de_lado * 0.62 + Vector3.UP * 0.06)
		_caixa(frente, d * (0.25 + 0.125) + Vector3.UP * 0.505, ao_longo * 0.25 + de_lado * 0.5 + Vector3.UP * 1.01)
	return [tampo, frente]


func _cerca(jeito: String) -> Array:
	var postes := _nova()
	var tabuas := _nova()
	var meio_curva := 0.5 - 0.5 * sqrt(0.5)  # o poste da curva fica em cima do arco, não no meio da casa
	_caixa(postes, Vector3(meio_curva, 0.55, meio_curva) if jeito == "curva" else Vector3(0, 0.55, 0), Vector3(0.12, 1.1, 0.12))
	if jeito == "curva":
		for y in [0.4, 0.85]:
			_arco(tabuas, Vector3(0.5, 0, 0.5), 0.47, 0.53, y - 0.06, y + 0.06)
		return [postes, tabuas]
	var bracos: Array = BRACOS[jeito] if jeito != "solo" else [Vector3.RIGHT, Vector3.LEFT]
	var comp := 0.44 if jeito != "solo" else 0.3
	for d: Vector3 in bracos:
		var ao_longo := Vector3(absf(d.x), 0, absf(d.z))
		var de_lado := Vector3.ONE - ao_longo - Vector3.UP
		for y in [0.4, 0.85]:
			_caixa(tabuas, d * (0.06 + comp * 0.5) + Vector3.UP * y, ao_longo * comp + de_lado * 0.05 + Vector3.UP * 0.12)
	return [postes, tabuas]


## Pedaço de anel (quarto de volta de +X para +Z em volta de c, no plano): curva do balcão e da cerca.
func _arco(st: SurfaceTool, c: Vector3, r0: float, r1: float, y0: float, y1: float, passos := 8) -> void:
	for i in passos:
		var a0 := PI + PI * 0.5 * i / passos  # de (-1, 0) a (0, -1) em volta de c: liga (0, 0.5)... na casa
		var a1 := PI + PI * 0.5 * (i + 1) / passos
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var base := Vector3(c.x, 0, c.z)
		var i0 := base + d0 * r0
		var i1 := base + d1 * r0
		var o0 := base + d0 * r1
		var o1 := base + d1 * r1
		var dy0 := Vector3.UP * y0
		var dy1 := Vector3.UP * y1
		_quad(st, i0 + dy1, i1 + dy1, o1 + dy1, o0 + dy1, Vector3.UP)
		_quad(st, i0 + dy0, i1 + dy0, o1 + dy0, o0 + dy0, Vector3.DOWN)
		var nm := -((d0 + d1) * 0.5).normalized()
		_quad(st, i0 + dy0, i1 + dy0, i1 + dy1, i0 + dy1, nm)
		_quad(st, o0 + dy0, o1 + dy0, o1 + dy1, o0 + dy1, -nm)


func _tapete() -> Array:
	var f := _nova()
	_caixa(f, Vector3(0, 0.01, 0), Vector3(1.8, 0.02, 1.2))
	var b := _nova()
	for sz in [-1, 1]:
		_caixa(b, Vector3(0, 0.012, sz * 0.62), Vector3(2.0, 0.024, 0.1))
	for sx in [-1, 1]:
		_caixa(b, Vector3(sx * 0.95, 0.012, 0), Vector3(0.1, 0.024, 1.14))
	return [f, b]


func _barril() -> Array:
	var m := _nova()
	_cilindro(m, Vector3.ZERO, 0.27, 0.27, 0.86, 14, true, 0.05)
	var aros := _nova()
	for y in [0.1, 0.3, 0.56, 0.76]:
		var r := 0.27 + 0.05 * sin(PI * y / 0.86) + 0.008
		_cilindro(aros, Vector3(0, y - 0.02, 0), r, r, 0.04, 14, false)
	return [m, aros]


func _caixote() -> Array:
	var t := _nova()
	_caixa(t, Vector3(0, 0.35, 0), Vector3(0.66, 0.66, 0.66))
	var r := _nova()
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_caixa(r, Vector3(sx * 0.33, 0.35, sz * 0.33), Vector3(0.06, 0.7, 0.06))
	for sz in [-1, 1]:
		_caixa(r, Vector3(0, 0.35, sz * 0.335), Vector3(0.66, 0.06, 0.03), 0.0)
	return [t, r]


func _bau() -> Array:
	var m := _nova()
	_caixa(m, Vector3(0, 0.22, 0), Vector3(0.9, 0.44, 0.55))
	_cilindro(m, Vector3(-0.45, 0.44, 0), 0.275, 0.275, 0.0, 10, false)
	var tampa := _nova()
	# tampa arredondada: meio cilindro deitado
	var lados := 8
	for i in lados:
		var a0 := PI * i / lados
		var a1 := PI * (i + 1) / lados
		var p0 := Vector3(0, 0.44 + sin(a0) * 0.2, cos(a0) * 0.275)
		var p1 := Vector3(0, 0.44 + sin(a1) * 0.2, cos(a1) * 0.275)
		var n := Vector3(0, sin((a0 + a1) * 0.5), cos((a0 + a1) * 0.5))
		_quad(m, p0 + Vector3(-0.45, 0, 0), p0 + Vector3(0.45, 0, 0), p1 + Vector3(0.45, 0, 0), p1 + Vector3(-0.45, 0, 0), n)
		for sx in [-1, 1]:
			var c := Vector3(sx * 0.45, 0.44, 0)
			var pts := [c, c + Vector3(0, p0.y - 0.44, p0.z), c + Vector3(0, p1.y - 0.44, p1.z)]
			var nn := Vector3(sx, 0, 0)
			var tri_n: Vector3 = (pts[1] - pts[0]).cross(pts[2] - pts[0])
			var ordem := [0, 1, 2] if tri_n.dot(nn) < 0.0 else [0, 2, 1]
			for k in ordem:
				m.set_normal(nn)
				m.set_uv(Vector2(pts[k].z, pts[k].y))
				m.add_vertex(pts[k])
	for sx in [-1, 0, 1]:
		_caixa(tampa, Vector3(sx * 0.36, 0.33, 0), Vector3(0.05, 0.66, 0.57))
	_caixa(tampa, Vector3(0, 0.38, 0.285), Vector3(0.1, 0.12, 0.03))
	return [m, tampa]


func _vaso() -> Array:
	var v := _nova()
	_cilindro(v, Vector3.ZERO, 0.16, 0.22, 0.4, 12)
	var f := _nova()
	_bolha(f, Vector3(0, 0.55, 0), Vector3(0.35, 0.4, 0.35), 3, 0.3, false)
	return [v, f]


func _pedra(larg: float, alt: float, semente: int) -> Array:
	var p := _nova()
	_bolha(p, Vector3.ZERO, Vector3(larg * 0.5, alt * 0.6, larg * 0.42), semente, 0.22)
	return [p]


func _arbusto() -> Array:
	var f := _nova()
	_bolha(f, Vector3(0, 0.1, 0), Vector3(0.6, 0.6, 0.55), 11, 0.3)
	_bolha(f, Vector3(0.3, 0.2, 0.2), Vector3(0.4, 0.45, 0.4), 12, 0.3)
	return [f]


## Tufo: lâminas cruzadas (poucos triângulos: serve para o pincel de espalhar).
func _grama() -> Array:
	var f := _nova()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 7:
		var a := TAU * i / 7.0 + rng.randf_range(-0.3, 0.3)
		var d := Vector3(cos(a), 0, sin(a))
		var lado := Vector3(-d.z, 0, d.x) * 0.04
		var base := d * rng.randf_range(0.0, 0.08)
		var topo := base + d * 0.12 + Vector3.UP * rng.randf_range(0.25, 0.4)
		var n := (Vector3.UP * 0.6 + d).normalized()
		for p in [base - lado, base + lado, topo]:
			f.set_normal(n)
			f.set_uv(Vector2(p.x, p.y))
			f.add_vertex(p)
		for p in [base + lado, base - lado, topo]:
			f.set_normal(n)
			f.set_uv(Vector2(p.x, p.y))
			f.add_vertex(p)
	return [f]


func _flores() -> Array:
	var folhas: SurfaceTool = _grama()[0]
	var p := _nova()
	for i in 3:
		var a := TAU * i / 3.0
		_caixa(p, Vector3(cos(a) * 0.08, 0.32 + i * 0.03, sin(a) * 0.08), Vector3(0.07, 0.03, 0.07), a)
	return [folhas, p]
