class_name PacoteMalha
extends RefCounted


## Junta triângulos por pedaço do mapa e por material, e vira MeshInstance3D no fim (uma superfície por
## material em cada pedaço = poucas chamadas de desenho). Também tem as peças básicas que todas as malhas
## de estrutura usam: triângulo, retângulo em pé, tampa, bloco, faixa, caixa.

## Índice da parede dos triângulos que saem agora (vai no UV2.x; 0 = nunca é cortado pelo recorte das
## paredes: piso, pilar, telhado; -1 = escada). Quem muda é a MalhaEstrutura, parede por parede.
static var indice := 0


## Centro do círculo da parede curva que está sendo feita (normal pelo raio); null = parede reta.
static var centro: Variant = null
static var _mat_porta: StandardMaterial3D
static var _mat_vidro: StandardMaterial3D

var pedaco: float
var _sts := {}  # Vector2i -> {material: SurfaceTool}

func _init(pedaco_m: float) -> void:
	pedaco = maxf(pedaco_m, 0.5)

func chave(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / pedaco), floori(p.y / pedaco))

## O SurfaceTool do pedaço ch para o material mat (criado na primeira vez).
func superficie(ch: Vector2i, mat: String) -> SurfaceTool:
	if not _sts.has(ch):
		_sts[ch] = {}
	var por_mat: Dictionary = _sts[ch]
	if not por_mat.has(mat):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		por_mat[mat] = s
	return por_mat[mat]

## Cria um nó com uma MeshInstance3D por pedaço. Devolve o número de superfícies.
func montar(pai: Node3D, nome: String, mats: Dictionary, mat_padrao: Material, visivel := true, sombra := true) -> int:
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
		if not sombra:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		no.add_child(mi)
		n += malha.get_surface_count()
	return n


## Retângulo vertical de a até b, de y0 a y1, virado para "normal".
static func parede(st: SurfaceTool, a: Vector2, b: Vector2, y0: float, y1: float, normal: Vector3, u0: float) -> void:
	var L := a.distance_to(b)
	var A0 := Vector3(a.x, y0, a.y)
	var B0 := Vector3(b.x, y0, b.y)
	var A1 := Vector3(a.x, y1, a.y)
	var B1 := Vector3(b.x, y1, b.y)
	tri(st, A0, B0, B1, normal, Vector2(u0, y0), Vector2(u0 + L, y0), Vector2(u0 + L, y1))
	tri(st, A0, B1, A1, normal, Vector2(u0, y0), Vector2(u0 + L, y1), Vector2(u0, y1))


## Polígono horizontal na altura y, virado para cima ou para baixo.
static func tampa(st: SurfaceTool, P: PackedVector2Array, y: float, para_cima: bool) -> void:
	var ids := Geometry2D.triangulate_polygon(P)
	var n := Vector3.UP if para_cima else Vector3.DOWN
	for i in range(0, ids.size(), 3):
		var a := P[ids[i]]
		var b := P[ids[i + 1]]
		var c := P[ids[i + 2]]
		tri(st, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y), n, a, b, c)


## Triângulo com a frente para "n" (no Godot a frente é o sentido horário visto de frente).
static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
		var tu := ub
		ub = uc
		uc = tu
	var u2 := Vector2(indice, 0)
	st.set_uv2(u2)
	st.set_normal(liso(n, a))
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_uv2(u2)
	st.set_normal(liso(n, b))
	st.set_uv(ub)
	st.add_vertex(b)
	st.set_uv2(u2)
	st.set_normal(liso(n, c))
	st.set_uv(uc)
	st.add_vertex(c)


## Na parede curva a parte de lado da normal segue o raio no próprio vértice: a luz corre lisa pela curva
## em vez de mudar de pedacinho em pedacinho. Faces de ponta (normal ao longo da parede) ficam como estão.
static func liso(n: Vector3, v: Vector3) -> Vector3:
	if centro == null:
		return n
	var h := Vector2(n.x, n.z)
	var lh := h.length()
	if lh < 0.05:
		return n
	var r := Vector2(v.x, v.z) - (centro as Vector2)
	if r.length() < 1e-4:
		return n
	r = r.normalized()
	var cosseno := r.dot(h / lh)
	if absf(cosseno) < 0.7:
		return n
	if cosseno < 0.0:
		r = -r
	return Vector3(r.x * lh, n.y, r.y * lh).normalized()


## Bloco reto: tampa em cima e os lados de y0 a y1 (o fundo não aparece).
static func bloco(st: SurfaceTool, P: PackedVector2Array, y0: float, y1: float) -> void:
	var lado := sentido(P)
	var u := 0.0
	for i in P.size():
		var p := P[i]
		var q := P[(i + 1) % P.size()]
		if p.distance_to(q) < 1e-5:
			continue
		var d := (q - p).normalized()
		parede(st, p, q, y0, y1, Vector3(d.y, 0, -d.x) * lado, u)
		u += p.distance_to(q)
	tampa(st, P, y1, true)
	if y0 > 0.01:
		tampa(st, P, y0, false)


## Faixa em pé no lado a-b, de t0 a t1, com o pé em (ya0, yb0) e o topo em (ya1, yb1). Pula se não tem altura.
static func faixa(st: SurfaceTool, a: Vector2, b: Vector2, t0: float, t1: float, ya0: float, yb0: float, ya1: float, yb1: float, nf: Vector3) -> void:
	if ya1 - ya0 < 0.005 and yb1 - yb0 < 0.005:
		return
	var p := a.lerp(b, t0)
	var q := a.lerp(b, t1)
	var L0 := a.distance_to(b) * t0
	var L1 := a.distance_to(b) * t1
	var A0 := Vector3(p.x, ya0, p.y)
	var B0 := Vector3(q.x, yb0, q.y)
	var A1 := Vector3(p.x, maxf(ya1, ya0), p.y)
	var B1 := Vector3(q.x, maxf(yb1, yb0), q.y)
	tri(st, A0, B0, B1, nf, Vector2(L0, -ya0), Vector2(L1, -yb0), Vector2(L1, -B1.y))
	tri(st, A0, B1, A1, nf, Vector2(L0, -ya0), Vector2(L1, -B1.y), Vector2(L0, -A1.y))


## Quadrado de lado l (ao longo de d) por w, centrado em c (planta).
static func quadrado(c: Vector2, d: Vector2, l: float, w: float) -> PackedVector2Array:
	var n := d.orthogonal()
	return PackedVector2Array([c - d * l * 0.5 - n * w * 0.5, c + d * l * 0.5 - n * w * 0.5, c + d * l * 0.5 + n * w * 0.5, c - d * l * 0.5 + n * w * 0.5])


## Retângulo de a até b com largura w (planta).
static func retangulo(a: Vector2, b: Vector2, w: float) -> PackedVector2Array:
	var n := (b - a).normalized().orthogonal() * w * 0.5
	return PackedVector2Array([a - n, b - n, b + n, a + n])


## Prisma em pé (laterais e tampa de cima) de um polígono anti-horário, de y0 a y1.
static func caixa_em_pe(st: SurfaceTool, P: PackedVector2Array, y0: float, y1: float) -> void:
	var lado := 1.0 if Vetor2D.area(P) > 0.0 else -1.0
	var h := y1 - y0
	for i in P.size():
		var a := P[i]
		var b := P[(i + 1) % P.size()]
		var d := (b - a).normalized() * lado
		var nf := Vector3(d.y, 0, -d.x)
		var L := a.distance_to(b)
		tri(st, Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), nf, Vector2(0, h), Vector2(L, h), Vector2(L, 0))
		tri(st, Vector3(a.x, y0, a.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y), nf, Vector2(0, h), Vector2(L, 0), Vector2(0, 0))
	var ids := Geometry2D.triangulate_polygon(P)
	for i in range(0, ids.size(), 3):
		var q0 := P[ids[i]]
		var q1 := P[ids[i + 1]]
		var q2 := P[ids[i + 2]]
		tri(st, Vector3(q0.x, y1, q0.y), Vector3(q1.x, y1, q1.y), Vector3(q2.x, y1, q2.y), Vector3.UP, q0, q1, q2)


static func material_porta() -> StandardMaterial3D:
	if _mat_porta == null:
		_mat_porta = StandardMaterial3D.new()
		_mat_porta.albedo_color = Color(0.42, 0.27, 0.16)
		_mat_porta.roughness = 0.85
	return _mat_porta


static func material_vidro() -> StandardMaterial3D:
	# opaco de propósito: transparente não escreve profundidade, ficaria fora da névoa e custa mais no celular
	if _mat_vidro == null:
		_mat_vidro = StandardMaterial3D.new()
		_mat_vidro.albedo_color = Color(0.42, 0.55, 0.62)
		_mat_vidro.metallic = 0.4
		_mat_vidro.roughness = 0.15
		_mat_vidro.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mat_vidro


## +1 se o polígono gira no sentido em que (d.y, -d.x) aponta para fora; -1 se não.
static func sentido(P: PackedVector2Array) -> float:
	return -1.0 if Geometry2D.is_polygon_clockwise(P) else 1.0
