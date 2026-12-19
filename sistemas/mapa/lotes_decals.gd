class_name LotesDecals
extends Node3D
## Desenho dos decals soltos (Etapa 8B, B7): uma MultiMesh por região de REGIAO m, todas com o mesmo
## material (atlas). Mexer num decal refaz só a região dele. Decal preso a uma forma segue a forma.
## Entrada: receita, lotes (camadas do corte de andar). Saída: nós MultiMeshInstance3D.

const REGIAO := 32.0
const SHADER := preload("res://sistemas/mapa/decal.gdshader")

var alcance_m := 60.0  ## some de longe (visibility_range)
var lotes: LotesDesenho
var material: ShaderMaterial
var _itens := {}  ## id -> {reg: Vector2i, xf: Transform3D, k: float, camada: float, cor: Color}
var _nos := {}  ## Vector2i -> MultiMeshInstance3D
var _sujas := {}
var _quad: QuadMesh
var _blocos := {}  ## id do bloco de detalhes (B8) -> MultiMeshInstance3D


func _init() -> void:
	name = "Decals"
	_quad = QuadMesh.new()
	_quad.size = Vector2.ONE
	material = ShaderMaterial.new()
	material.shader = SHADER
	if ResourceLoader.exists(Decals.ATLAS):
		material.set_shader_parameter("atlas", load(Decals.ATLAS))
	material.set_shader_parameter("lado_atlas", float(Decals.LADO_ATLAS))


## Camadas do corte de andar (a textura dos LotesDesenho; chame de novo quando ela for trocada).
func usar_camadas(t: Texture2D) -> void:
	material.set_shader_parameter("camadas", t)
	material.set_shader_parameter("com_camadas", t != null)


## Todos de novo (mapa novo, construções ou formas refeitas: as camadas e os lugares podem ter mudado).
func montar(dados: Dictionary, pular := {}) -> void:
	for reg in _nos.keys():
		_sujas[reg] = true
	_itens.clear()
	var formas := Decals.xfs_das_formas(dados)
	for d in dados.get("decals", []):
		_por(d, formas, pular)
	_refazer()


## Só os decals ids (criados, mudados ou apagados).
func atualizar(dados: Dictionary, ids: Array, pular := {}) -> void:
	var formas := Decals.xfs_das_formas(dados)
	var por_id := {}
	for d in dados.get("decals", []):
		por_id[String(d.get("id", ""))] = d
	for id in ids:
		if _itens.has(id):
			_sujas[_itens[id].reg] = true
			_itens.erase(id)
		if por_id.has(id):
			_por(por_id[id], formas, pular)
	_refazer()


## Formas mexidas: os decals presos a elas vão junto.
func formas_mudaram(dados: Dictionary, ids_formas: Array, pular := {}) -> void:
	var ids: Array = []
	for d in dados.get("decals", []):
		if String(d.get("preso_a", "")) in ids_formas:
			ids.append(String(d.get("id", "")))
	for id in _itens.keys():  # presos a forma apagada
		if not ids.has(id) and Decals.achar(dados, id).is_empty():
			ids.append(id)
	if not ids.is_empty():
		atualizar(dados, ids, pular)


func quantos() -> int:
	return _itens.size()


func desenhos() -> int:
	return _nos.size() + _blocos.size()


# ------------------------------------------------------------------ pincel de detalhes (B8)
## Todos os blocos de detalhes de novo.
func montar_detalhes(dados: Dictionary) -> void:
	for id in _blocos.keys():
		_tirar_bloco(id)
	for e in dados.get("detalhes", []):
		_por_bloco(e)


## Só os blocos ids (mudados, criados ou apagados).
func atualizar_detalhes(dados: Dictionary, ids: Array) -> void:
	var por_id := {}
	for e in dados.get("detalhes", []):
		por_id[String(e.get("id", ""))] = e
	for id in ids:
		_tirar_bloco(String(id))
		if por_id.has(id):
			_por_bloco(por_id[id])


## Quantos decals do pincel estão desenhados.
func quantos_detalhes() -> int:
	var n := 0
	for id in _blocos:
		n += (_blocos[id] as MultiMeshInstance3D).get_meta("n", 0)
	return n


func _tirar_bloco(id: String) -> void:
	var no: MultiMeshInstance3D = _blocos.get(id)
	if is_instance_valid(no):
		no.queue_free()
	_blocos.erase(id)


func _por_bloco(e: Dictionary) -> void:
	var lista := Detalhes.itens(e)
	if lista.is_empty():
		return
	var id := String(e.get("id", ""))
	var no := MultiMeshInstance3D.new()
	no.name = "Detalhes_" + id
	no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	no.material_override = material
	no.visibility_range_end = alcance_m
	no.visibility_range_end_margin = 5.0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _quad
	mm.instance_count = lista.size()
	var camadas := {}
	var cx := AABB()
	for i in lista.size():
		var it: Dictionary = lista[i]
		var p: Vector3 = it.pos
		var n: Vector3 = it.normal
		var xf: Transform3D = Decals.xf({"pos": [p.x, p.y, p.z], "normal": [n.x, n.y, n.z], "giro": it.giro, "tamanho": it.tamanho}, {})
		mm.set_instance_transform(i, xf)
		var tom := 0.82 + 0.18 * float(hash(i * 7919 + int(p.x * 100.0)) % 1000) / 1000.0
		mm.set_instance_color(i, Color(tom, tom, tom, 1.0))
		var k := 0
		var ch := String(it.camada)
		if ch != "" and lotes:
			if not camadas.has(ch):
				camadas[ch] = lotes.indice(ch)
			k = camadas[ch]
		mm.set_instance_custom_data(i, Color(float(it.quadro), float(k), 0, 0))
		cx = AABB(p, Vector3.ZERO) if i == 0 else cx.expand(p)
	no.multimesh = mm
	no.custom_aabb = cx.grow(3.0)
	no.set_meta("n", lista.size())
	add_child(no)
	_blocos[id] = no


func _por(d: Dictionary, formas: Dictionary, pular: Dictionary) -> void:
	var id := String(d.get("id", ""))
	if pular.has(id) or pular.has(String(d.get("preso_a", ""))):
		return
	var x: Variant = Decals.xf(d, formas)
	if x == null:
		return
	var xf: Transform3D = x
	var camada := 0
	if lotes and String(d.get("camada", "")) != "":
		camada = lotes.indice(String(d.camada))
	var reg := Vector2i(floori(xf.origin.x / REGIAO), floori(xf.origin.z / REGIAO))
	_itens[id] = {"reg": reg, "xf": xf, "k": float(Decals.indice(String(d.get("imagem", "")))), "camada": float(camada),
		"cor": Decals.cor(d)}
	_sujas[reg] = true


func _refazer() -> void:
	if _sujas.is_empty():
		return
	var por_reg := {}
	for reg in _sujas:
		por_reg[reg] = []
	for id in _itens:
		var it: Dictionary = _itens[id]
		if por_reg.has(it.reg):
			por_reg[it.reg].append(it)
	for reg: Vector2i in por_reg:
		var lista: Array = por_reg[reg]
		var no: MultiMeshInstance3D = _nos.get(reg)
		if lista.is_empty():
			if is_instance_valid(no):
				no.queue_free()
			_nos.erase(reg)
			continue
		if not is_instance_valid(no):
			no = MultiMeshInstance3D.new()
			no.name = "Regiao_%d_%d" % [reg.x, reg.y]
			no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			no.material_override = material
			no.visibility_range_end = alcance_m
			no.visibility_range_end_margin = 5.0
			add_child(no)
			_nos[reg] = no
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = _quad
		mm.instance_count = lista.size()
		for i in lista.size():
			var it: Dictionary = lista[i]
			mm.set_instance_transform(i, it.xf)
			mm.set_instance_color(i, it.cor)
			mm.set_instance_custom_data(i, Color(it.k, it.camada, 0, 0))
		no.multimesh = mm
		# sem placa (headless) a MultiMesh não guarda nada: a caixa vem das transformações
		var cx := AABB()
		for i in lista.size():
			var p: Vector3 = (lista[i].xf as Transform3D).origin
			cx = AABB(p, Vector3.ZERO) if i == 0 else cx.expand(p)
		no.custom_aabb = cx.grow(3.0)
	_sujas.clear()
