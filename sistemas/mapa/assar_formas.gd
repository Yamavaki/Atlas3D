class_name AssarFormas
extends Node
## Assa as formas modeladas (Formas) em malhas, com o CSG do Godot (Manifold), sem travar o quadro:
## o CSG só calcula dentro da árvore e no quadro seguinte, na linha principal (8 peças ~5 ms, 64 ~140 ms),
## então cada pedido entra numa fila e só um é montado por quadro. Grupos de peças assam à parte e
## entram prontos (CSGMesh3D) na forma: mexer numa peça refaz só o grupo dela e a soma final.
## Cache por hash (Formas.hash_peca/hash_forma) em memória e em disco (user://cache/formas).
## Entrada: peças da forma. Saída: ArrayMesh (superfícies com material de nome = material da peça).

signal assou(chave: String, malha: ArrayMesh)

const PASTA_CACHE := "user://cache/formas"
## Muda quando o jeito de assar muda (o cache em disco antigo deixa de valer).
const VERSAO := 2
const MATERIAL_PADRAO := "pedra"

## Usar disco (testes desligam para medir o CSG de verdade).
var com_disco := true

static var _memoria := {}  ## chave -> ArrayMesh
static var _materiais := {}  ## nome -> material de marcação (resource_name = nome)

var _fila: Array = []  ## [{chave, pecas, baixo}]
var _pedidos := {}  ## chave -> true (na fila ou assando)
var _assando: Dictionary = {}  ## {chave, no, quadros}


## Malha já pronta para as peças (memória ou disco); null se ainda não.
func pronta(pecas: Array, baixo: bool) -> ArrayMesh:
	return _do_cache(_chave(pecas, baixo))


## Pede a malha das peças. Já pronta: devolve na hora. Senão entra na fila e o sinal assou avisa.
func pedir(pecas: Array, baixo: bool) -> ArrayMesh:
	var ch := _chave(pecas, baixo)
	var m := _do_cache(ch)
	if m != null:
		return m
	if not _pedidos.has(ch):
		_pedidos[ch] = true
		# grupos antes (cada um no seu quadro), a forma por último
		for g in _grupos_sem_cache(pecas, baixo):
			var cg := chave(g.get("pecas", []), baixo)
			if not _pedidos.has(cg):
				_pedidos[cg] = true
				_fila.append({"chave": cg, "pecas": (g.get("pecas", []) as Array).duplicate(true), "baixo": baixo})
		_fila.append({"chave": ch, "pecas": pecas.duplicate(true), "baixo": baixo})
	return null


## Chave da malha das peças (o hash da forma).
static func chave(pecas: Array, baixo: bool) -> String:
	return "%s_%d" % [Formas.hash_forma({"pecas": pecas}, baixo), VERSAO]


## Quantos pedidos ainda faltam.
func pendentes() -> int:
	return _fila.size() + (1 if not _assando.is_empty() else 0)


## Esquece o cache da memória (o do disco fica).
static func esquecer() -> void:
	_memoria.clear()


func _process(_delta: float) -> void:
	if not _assando.is_empty():
		_assando.quadros += 1
		var no: CSGCombiner3D = _assando.no
		var m := no.bake_static_mesh()
		if m == null and _assando.quadros < 4:
			return
		var ch: String = _assando.chave
		no.queue_free()
		_assando = {}
		_pedidos.erase(ch)
		if m == null:
			m = ArrayMesh.new()  # nada sobrou (subtraiu tudo): malha vazia
		_guardar(ch, m)
		assou.emit(ch, m)
		return
	if _fila.is_empty():
		return
	var job: Dictionary = _fila.pop_front()
	var pronta_ja := _do_cache(job.chave)
	if pronta_ja != null:
		_pedidos.erase(job.chave)
		assou.emit(job.chave, pronta_ja)
		return
	var raiz := CSGCombiner3D.new()
	raiz.visible = false
	_montar(raiz, job.pecas, job.baixo)
	add_child(raiz)
	_assando = {"chave": job.chave, "no": raiz, "quadros": 0}


## Nós CSG das peças (grupos já assados entram como CSGMesh3D).
func _montar(pai: Node, pecas: Array, baixo: bool) -> void:
	var primeira := true
	for p in Formas.visiveis(pecas):
		var no := _no_da_peca(p, baixo)
		if no == null:
			continue
		no.transform = Formas.xf_da_peca(p)
		var o := Formas.op(p)
		no.operation = CSGShape3D.OPERATION_UNION if primeira or o == "somar" else (
			CSGShape3D.OPERATION_SUBTRACTION if o == "subtrair" else CSGShape3D.OPERATION_INTERSECTION)
		primeira = false
		pai.add_child(no)


func _no_da_peca(p: Dictionary, baixo: bool) -> CSGShape3D:
	var mat := _material(String(p.get("material", MATERIAL_PADRAO)))
	match String(p.get("tipo", "caixa")):
		"caixa":
			var b := CSGBox3D.new()
			b.size = Formas._v3(Formas.param(p, "tam"), Vector3.ONE)
			b.material = mat
			return b
		"cilindro", "cone":
			var c := CSGCylinder3D.new()
			c.radius = float(Formas.param(p, "raio"))
			c.height = float(Formas.param(p, "altura"))
			c.sides = Formas.lados(p, "lados", baixo)
			c.cone = String(p.tipo) == "cone"
			c.material = mat
			var topo := float(Formas.param(p, "raio_topo")) if p.tipo == "cilindro" else -1.0
			if topo >= 0.0 and not is_equal_approx(topo, c.radius):
				return _tronco(c.radius, topo, c.height, c.sides, mat)
			return c
		"prisma":
			var pr := CSGCylinder3D.new()
			pr.radius = float(Formas.param(p, "raio"))
			pr.height = float(Formas.param(p, "altura"))
			pr.sides = clampi(int(Formas.param(p, "lados")), 3, 64)
			pr.smooth_faces = false
			pr.material = mat
			return pr
		"esfera":
			var e := CSGSphere3D.new()
			e.radius = float(Formas.param(p, "raio"))
			e.radial_segments = Formas.lados(p, "lados", baixo)
			e.rings = Formas.lados(p, "aneis", baixo)
			e.material = mat
			return e
		"extrusao":
			return _extrusao(p, mat)
		"torno":
			return _torno(p, mat, baixo)
		"varredura":
			return _varredura(p, mat)
		"grupo":
			var m := _do_cache(chave(p.get("pecas", []), baixo))
			if m != null and m.get_surface_count() > 0:
				var cm := CSGMesh3D.new()
				cm.mesh = m
				return cm
			var g := CSGCombiner3D.new()  # grupo ainda sem cache: entra inteiro
			_montar(g, p.get("pecas", []), baixo)
			return g
	return null


## Tronco de cone (raios diferentes embaixo e em cima): polígono girado no eixo y.
func _tronco(r0: float, r1: float, h: float, lados_n: int, mat: Material) -> CSGShape3D:
	var t := CSGPolygon3D.new()
	t.polygon = PackedVector2Array([Vector2(0, -h * 0.5), Vector2(r0, -h * 0.5), Vector2(r1, h * 0.5), Vector2(0, h * 0.5)])
	t.mode = CSGPolygon3D.MODE_SPIN
	t.spin_degrees = 360.0
	t.spin_sides = lados_n
	t.material = mat
	return t


## Perfil extrudado em z (centro em z 0); buracos do perfil subtraem.
func _extrusao(p: Dictionary, mat: Material) -> CSGShape3D:
	var d := float(Formas.param(p, "profundidade"))
	return _de_perfil(p, mat, func(poly: PackedVector2Array, buraco: bool) -> CSGShape3D:
		var e := CSGPolygon3D.new()
		e.polygon = poly
		e.mode = CSGPolygon3D.MODE_DEPTH
		e.depth = d + (0.02 if buraco else 0.0)
		e.position.z = e.depth * 0.5  # a extrusão vai para -z: centro em z 0
		return e)


## Perfil (x >= 0 = raio, y = altura) girado no eixo y.
func _torno(p: Dictionary, mat: Material, baixo: bool) -> CSGShape3D:
	var ang := clampf(float(Formas.param(p, "angulo")), 1.0, 360.0)
	var n := Formas.lados(p, "lados", baixo)
	return _de_perfil(p, mat, func(poly: PackedVector2Array, _buraco: bool) -> CSGShape3D:
		var t := CSGPolygon3D.new()
		var q := PackedVector2Array()
		for v in poly:
			q.append(Vector2(maxf(v.x, 0.0), v.y))
		t.polygon = q
		t.mode = CSGPolygon3D.MODE_SPIN
		t.spin_degrees = ang
		t.spin_sides = n
		return t)


## Perfil andando pelo caminho (curva no chão da forma, x e z). Cada polígono leva o seu Path3D (filho).
func _varredura(p: Dictionary, mat: Material) -> CSGShape3D:
	var cam: Dictionary = Formas.param(p, "caminho")
	var pts := Perfil2D.pontos(cam)
	if pts.size() < 2:
		return null
	var fechado := bool(cam.get("fechado", false))
	return _de_perfil(p, mat, func(poly: PackedVector2Array, _buraco: bool) -> CSGShape3D:
		var curva := Curve3D.new()
		for q in pts:
			curva.add_point(Vector3(q.x, 0.0, q.y))
		var path := Path3D.new()
		path.name = "Caminho"
		path.curve = curva
		var v := CSGPolygon3D.new()
		v.polygon = poly
		v.mode = CSGPolygon3D.MODE_PATH
		v.path_joined = fechado
		v.path_local = true
		v.path_rotation = CSGPolygon3D.PATH_ROTATION_PATH_FOLLOW
		v.add_child(path)
		v.path_node = NodePath("Caminho")
		return v)


## Um nó por polígono do perfil: os de fora somam, os buracos subtraem (num combinador).
func _de_perfil(p: Dictionary, mat: Material, criar: Callable) -> CSGShape3D:
	var polis := Perfil2D.poligonos(Formas.param(p, "perfil"))
	if polis.is_empty():
		return null
	if polis.size() == 1 and not polis[0].buraco:
		var so: CSGShape3D = criar.call(polis[0].pontos, false)
		so.set("material", mat)
		return so
	var comb := CSGCombiner3D.new()
	for fora in [true, false]:
		for pl in polis:
			if bool(pl.buraco) == fora:
				continue
			var pts: PackedVector2Array = pl.pontos
			if pl.buraco:
				pts = pts.duplicate()
				pts.reverse()
			var n: CSGShape3D = criar.call(pts, pl.buraco)
			n.set("material", mat)
			n.operation = CSGShape3D.OPERATION_UNION if fora else CSGShape3D.OPERATION_SUBTRACTION
			comb.add_child(n)
	return comb


static func _material(nome: String) -> Material:
	if not _materiais.has(nome):
		var m := StandardMaterial3D.new()
		m.resource_name = nome
		_materiais[nome] = m
	return _materiais[nome]


## Grupos (de qualquer profundidade, de dentro para fora) que ainda não têm malha.
func _grupos_sem_cache(pecas: Array, baixo: bool) -> Array:
	var saida: Array = []
	for p in Formas.visiveis(pecas):
		if String(p.get("tipo", "")) != "grupo":
			continue
		saida.append_array(_grupos_sem_cache(p.get("pecas", []), baixo))
		if _do_cache(chave(p.get("pecas", []), baixo)) == null:
			saida.append(p)
	return saida


func _chave(pecas: Array, baixo: bool) -> String:
	return chave(pecas, baixo)


func _do_cache(ch: String) -> ArrayMesh:
	if _memoria.has(ch):
		return _memoria[ch]
	if com_disco:
		var arq := "%s/%s.res" % [PASTA_CACHE, ch]
		if ResourceLoader.exists(arq):
			var m := ResourceLoader.load(arq, "ArrayMesh", ResourceLoader.CACHE_MODE_IGNORE) as ArrayMesh
			if m != null:
				_memoria[ch] = m
				return m
	return null


func _guardar(ch: String, m: ArrayMesh) -> void:
	_memoria[ch] = m
	if com_disco and m.get_surface_count() > 0:
		DirAccess.make_dir_recursive_absolute(PASTA_CACHE)
		ResourceSaver.save(m, "%s/%s.res" % [PASTA_CACHE, ch])
