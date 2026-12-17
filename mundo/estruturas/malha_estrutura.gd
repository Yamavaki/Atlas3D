class_name MalhaEstrutura
extends RefCounted
## Transforma uma construção da receita (andares com nós e trechos de parede) em malhas 3D.
## Entrada: dicionário da construção, materiais por nome, tamanho do pedaço (m) e material padrão.
## Saída: {no: Node3D, pecas: número de superfícies (= chamadas de desenho)}.
##
## Cada andar vira poucas malhas: paredes, pisos e tetos são juntados por pedaço do mapa e por material
## (uma superfície por material em cada pedaço). Pedaço pequeno = cada malha recebe só as luzes perto
## dela, o que importa no Compatibility (limite de luzes por malha). A malha é gerada por código,
## sem CSG: as emendas vêm de Emendas e o piso de cada cômodo vem da Planta.

const PISO_Y := 0.0
const SOBRA := 0.6


static func construir(c: Dictionary, mats: Dictionary, pedaco_m: float, mat_padrao: Material = null) -> Dictionary:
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
		var pl := Planta.do_andar(a)
		var pe := float(a.get("pe_direito_m", 3.0))
		var paredes := Pacote.new(pedaco_m)
		_paredes(paredes, pl, pe)
		pecas += paredes.montar(no_andar, "Paredes", mats, mat_padrao)
		var pisos := Pacote.new(pedaco_m)
		var tetos := Pacote.new(pedaco_m)
		for q in pl.comodos:
			_plano(pisos, q.contorno, q.furos, PISO_Y, true, q.piso)
			_plano(tetos, q.contorno, q.furos, pe, false, q.teto)
		pecas += pisos.montar(no_andar, "Piso", mats, mat_padrao)
		# o teto só aparece com o corte de visão (Etapa 5); fica pronto e escondido
		tetos.montar(no_andar, "Teto", mats, mat_padrao, false)
	return {"no": raiz, "pecas": pecas}


# ---------------------------------------------------------------- paredes
static func _paredes(pac: Pacote, pl: Dictionary, pe_direito: float) -> void:
	var em: Dictionary = pl.emendas
	var alturas := {}
	for id in em.trechos:
		var t: Dictionary = pl.trechos[id]
		var g: Dictionary = em.trechos[id]
		var alt := float(t.get("altura_m", pe_direito))
		alturas[id] = alt
		var ini: Vector2 = pl.nos[String(t.de)]
		var d: Vector2 = g.dir
		var nE := Vector2(-d.y, d.x)
		var mat_a := String(t.get("material_a", ""))
		var mat_b := String(t.get("material_b", mat_a))
		var poli: PackedVector2Array = g.poli
		var x0 := INF
		var x1 := -INF
		for p in poli:
			var x := (p - ini).dot(d)
			x0 = minf(x0, x)
			x1 = maxf(x1, x)
		var n := maxi(1, ceili((x1 - x0) / pac.pedaco - 1e-6))
		var passo := (x1 - x0) / n
		var larg := float(t.get("espessura_m", 0.3)) + 2.0
		for k in n:
			var s0 := x0 + passo * k
			var s1 := s0 + passo
			var meio := ini + d * (s0 + s1) * 0.5
			var chave := pac.chave(meio)
			# topo: o polígono da parede recortado na faixa do pedaço
			var faixa := PackedVector2Array([ini + d * s0 - nE * larg, ini + d * s1 - nE * larg, ini + d * s1 + nE * larg, ini + d * s0 + nE * larg])
			for parte in Geometry2D.intersect_polygons(poli, faixa):
				_tampa(pac.st(chave, mat_a), parte, alt, true)
			# lados A e B
			_lado(pac.st(chave, mat_a), g.a[0], g.a[1], ini, d, s0, s1, alt, Vector3(nE.x, 0, nE.y))
			_lado(pac.st(chave, mat_b), g.b[0], g.b[1], ini, d, s0, s1, alt, Vector3(-nE.x, 0, -nE.y))
			# tampas das pontas soltas
			if k == 0 and g.ponta_de:
				_parede(pac.st(chave, mat_a), g.a[0], g.b[0], 0.0, alt, Vector3(-d.x, 0, -d.y), 0.0)
			if k == n - 1 and g.ponta_para:
				_parede(pac.st(chave, mat_a), g.b[1], g.a[1], 0.0, alt, Vector3(d.x, 0, d.y), 0.0)
	# miolos (onde 3 ou mais paredes se encontram): só o topo, os lados são as pontas das paredes
	for id_no in em.miolos:
		var m: Dictionary = em.miolos[id_no]
		var alt := 0.0
		var mat := ""
		for tid in m.trechos:
			alt = maxf(alt, float(alturas.get(tid, pe_direito)))
			if mat == "":
				mat = String(pl.trechos[tid].get("material_a", ""))
		_tampa(pac.st(pac.chave(pl.nos[id_no]), mat), m.poli, alt, true)


## Lado da parede entre p e q, recortado na faixa [s0, s1] (medida ao longo de d a partir de ini).
static func _lado(st: SurfaceTool, p: Vector2, q: Vector2, ini: Vector2, d: Vector2, s0: float, s1: float, alt: float, normal: Vector3) -> void:
	var ap := (p - ini).dot(d)
	var aq := (q - ini).dot(d)
	if absf(aq - ap) < 1e-9:
		return
	var u0 := clampf((s0 - ap) / (aq - ap), 0.0, 1.0)
	var u1 := clampf((s1 - ap) / (aq - ap), 0.0, 1.0)
	if absf(u1 - u0) < 1e-6:
		return
	var a := p.lerp(q, minf(u0, u1))
	var b := p.lerp(q, maxf(u0, u1))
	_parede(st, a, b, 0.0, alt, normal, (a - ini).dot(d))


## Retângulo vertical de a até b, de y0 a y1, virado para "normal".
static func _parede(st: SurfaceTool, a: Vector2, b: Vector2, y0: float, y1: float, normal: Vector3, u0: float) -> void:
	var L := a.distance_to(b)
	var A0 := Vector3(a.x, y0, a.y)
	var B0 := Vector3(b.x, y0, b.y)
	var A1 := Vector3(a.x, y1, a.y)
	var B1 := Vector3(b.x, y1, b.y)
	_tri(st, A0, B0, B1, normal, Vector2(u0, y0), Vector2(u0 + L, y0), Vector2(u0 + L, y1))
	_tri(st, A0, B1, A1, normal, Vector2(u0, y0), Vector2(u0 + L, y1), Vector2(u0, y1))


## Polígono horizontal na altura y, virado para cima ou para baixo.
static func _tampa(st: SurfaceTool, P: PackedVector2Array, y: float, para_cima: bool) -> void:
	var tri := Geometry2D.triangulate_polygon(P)
	var n := Vector3.UP if para_cima else Vector3.DOWN
	for i in range(0, tri.size(), 3):
		var a := P[tri[i]]
		var b := P[tri[i + 1]]
		var c := P[tri[i + 2]]
		_tri(st, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y), n, a, b, c)


## Triângulo com a frente para "n" (no Godot a frente é o sentido horário visto de frente).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
		var tu := ub
		ub = uc
		uc = tu
	st.set_normal(n)
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_uv(ub)
	st.add_vertex(b)
	st.set_normal(n)
	st.set_uv(uc)
	st.add_vertex(c)


# ---------------------------------------------------------------- pisos e tetos
## Piso (ou teto) de um cômodo, cortado nos pedaços do mapa, com furo onde há ilha de paredes dentro.
static func _plano(pac: Pacote, contorno: PackedVector2Array, furos: Array, y: float, para_cima: bool, mat: String) -> void:
	var cx := Vetor2D.caixa(contorno)
	var P := pac.pedaco
	# sobras finas (até SOBRA m) nas bordas vão para o pedaço vizinho: menos malhas por nada
	var ix0 := floori((cx.position.x + SOBRA) / P)
	var iz0 := floori((cx.position.y + SOBRA) / P)
	var ix1 := maxi(ix0, floori((cx.end.x - SOBRA) / P))
	var iz1 := maxi(iz0, floori((cx.end.y - SOBRA) / P))
	for ix in range(ix0, ix1 + 1):
		for iz in range(iz0, iz1 + 1):
			var x0 := minf(ix * P, cx.position.x - 1.0) if ix == ix0 else ix * P
			var x1 := maxf((ix + 1) * P, cx.end.x + 1.0) if ix == ix1 else (ix + 1) * P
			var z0 := minf(iz * P, cx.position.y - 1.0) if iz == iz0 else iz * P
			var z1 := maxf((iz + 1) * P, cx.end.y + 1.0) if iz == iz1 else (iz + 1) * P
			var ret := PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)])
			var ret_caixa := Rect2(x0, z0, x1 - x0, z1 - z0)
			var meus: Array = []
			for f in furos:
				if Vetor2D.caixa(f).intersects(ret_caixa):
					meus.append(f)
			for parte in Geometry2D.intersect_polygons(contorno, ret):
				if Geometry2D.is_polygon_clockwise(parte) != Geometry2D.is_polygon_clockwise(contorno):
					continue  # furo devolvido pelo recorte
				for limpo in _sem_furos(parte, meus, 0):
					_tampa(pac.st(Vector2i(ix, iz), mat), limpo, y, para_cima)


## Tira os furos do polígono. Quando o furo fica inteiro dentro (o Godot devolveria um contorno com
## buraco, que não dá para triangular), corta o polígono ao meio pelo furo e trata cada metade.
static func _sem_furos(P: PackedVector2Array, furos: Array, nivel: int) -> Array:
	var partes: Array = [P]
	for f in furos:
		var novas: Array = []
		for parte in partes:
			var r := Geometry2D.clip_polygons(parte, f)
			var tem_buraco := false
			for x in r:
				if Geometry2D.is_polygon_clockwise(x) != Geometry2D.is_polygon_clockwise(parte):
					tem_buraco = true
			if not tem_buraco:
				novas.append_array(r)
			elif nivel < 6:
				var meio_x := Vetor2D.caixa(f).get_center().x
				var c := Vetor2D.caixa(parte)
				var esq := PackedVector2Array([Vector2(c.position.x - 1, c.position.y - 1), Vector2(meio_x, c.position.y - 1), Vector2(meio_x, c.end.y + 1), Vector2(c.position.x - 1, c.end.y + 1)])
				var dir := PackedVector2Array([Vector2(meio_x, c.position.y - 1), Vector2(c.end.x + 1, c.position.y - 1), Vector2(c.end.x + 1, c.end.y + 1), Vector2(meio_x, c.end.y + 1)])
				for metade in Geometry2D.intersect_polygons(parte, esq) + Geometry2D.intersect_polygons(parte, dir):
					novas.append_array(_sem_furos(metade, [f], nivel + 1))
		partes = novas
	return partes


## Junta triângulos por pedaço do mapa e por material, e vira MeshInstance3D no fim.
class Pacote:
	var pedaco: float
	var _sts := {}  # Vector2i -> {material: SurfaceTool}

	func _init(pedaco_m: float) -> void:
		pedaco = maxf(pedaco_m, 0.5)

	func chave(p: Vector2) -> Vector2i:
		return Vector2i(floori(p.x / pedaco), floori(p.y / pedaco))

	func st(ch: Vector2i, mat: String) -> SurfaceTool:
		if not _sts.has(ch):
			_sts[ch] = {}
		var por_mat: Dictionary = _sts[ch]
		if not por_mat.has(mat):
			var s := SurfaceTool.new()
			s.begin(Mesh.PRIMITIVE_TRIANGLES)
			por_mat[mat] = s
		return por_mat[mat]

	## Cria um nó com uma MeshInstance3D por pedaço. Devolve o número de superfícies.
	func montar(pai: Node3D, nome: String, mats: Dictionary, mat_padrao: Material, visivel := true) -> int:
		var no := Node3D.new()
		no.name = nome
		no.visible = visivel
		pai.add_child(no)
		var n := 0
		for ch in _sts:
			var malha := ArrayMesh.new()
			for mat in _sts[ch]:
				var s: SurfaceTool = _sts[ch][mat]
				var antes := malha.get_surface_count()
				s.generate_tangents()
				s.commit(malha)
				if malha.get_surface_count() > antes:
					malha.surface_set_material(antes, mats.get(mat, mat_padrao))
			if malha.get_surface_count() == 0:
				continue
			var mi := MeshInstance3D.new()
			mi.name = "%s_%d_%d" % [nome, ch.x, ch.y]
			mi.mesh = malha
			no.add_child(mi)
			n += malha.get_surface_count()
		return n
