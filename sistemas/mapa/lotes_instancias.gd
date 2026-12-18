class_name LotesInstancias
extends Node3D
## Peças repetidas desenhadas em lote: folhas de porta, vidros de janela, objetos (barril, mesa) e chamas
## de tocha. Todas que caem na mesma região e usam a mesma malha e o mesmo material viram UMA
## MultiMeshInstance3D, venha da casa que vier. Numa cidade de 140 casas eram ~1.200 desenhos (um por
## folha ou objeto); assim ficam algumas dezenas.
##
## Entrada: as folhas que a MalhaEstrutura montou e os nós de objetos e tochas (registrar/tirar), e avisos
## de que algo mexeu (sujar: porta girando, corte de andar, recorte de parede). Saída: nós Lote_x_z com
## uma MultiMesh por malha, material e sombra.
## As peças continuam na árvore (é nelas que a porta gira e o corte esconde); só não são desenhadas
## (camadas 0): o desenho de cada uma segue a de origem (posição, giro, escala, visível; cortada = some).
## Caixa (BoxMesh) vira a caixa de 1 m esticada: folhas de tamanhos diferentes ficam no mesmo lote.

const REGIAO := 32.0  ## m (padrão; o ConstrutorMapa usa a mesma dos lotes de desenho, por causa das luzes)

var regiao := REGIAO
var _caixa: BoxMesh  ## a caixa de 1 m usada por todas (escala na transformação de cada uma)
var _de_folha := {}  ## id da peça (abertura, objeto, tocha) -> [{mi, malha, tamanho, mm, i}]
var _de_construcao := {}  ## dono (construção, ou o próprio objeto) -> [ids das peças]
var _lotes := {}  ## chave (região, material, sombra) -> {no: MultiMeshInstance3D, itens: [{mi, tamanho}], sujo}
var _sujas := {}  ## id da abertura -> true (ver de novo no próximo quadro)
var _animando := {}  ## id da abertura -> msec até quando segue a folha a cada quadro (porta girando)
var _tudo_sujo := false


func _init() -> void:
	name = "Instancias"
	_caixa = BoxMesh.new()
	_caixa.size = Vector3.ONE


## Tira tudo (mapa novo).
func limpar() -> void:
	for k in _lotes:
		var no: Node = _lotes[k].no
		if is_instance_valid(no):
			no.queue_free()
	_lotes.clear()
	_de_folha.clear()
	_de_construcao.clear()
	_sujas.clear()
	_animando.clear()


## Passa as folhas da construção cid para os lotes (folhas = {id da abertura: Node3D da MalhaEstrutura}).
func registrar(cid: String, folhas: Dictionary) -> void:
	tirar(cid)
	var ids: Array = []
	for id in folhas:
		if _por_no(String(id), folhas[id]):
			ids.append(String(id))
	_de_construcao[cid] = ids


## Passa um objeto ou tocha (nó já na árvore) para os lotes; o id dele é o dono e a peça.
func registrar_no(id: String, no: Node3D) -> void:
	tirar(id)
	if _por_no(id, no):
		_de_construcao[id] = [id]


## As malhas do nó entram nos lotes (as que não dá para juntar ficam como estão). true se alguma entrou.
func _por_no(id: String, no: Node3D) -> bool:
	if not is_instance_valid(no) or not no.is_inside_tree():
		return false
	var lista: Array = []
	var malhas: Array = no.find_children("*", "MeshInstance3D", true, false)
	if no is MeshInstance3D:
		malhas.append(no)
	for mi in malhas:
		var m := mi as MeshInstance3D
		if m.mesh == null or not m.visible or _tem_material_por_superficie(m):
			continue
		var caixa := m.mesh is BoxMesh
		var malha: Mesh = _caixa if caixa else m.mesh
		# as camadas da peça seguem no lote (objeto e chama não tapam a visão do token: OlhoVisao.CAMADA_OBJETOS)
		var camadas: int = m.layers if m.layers != 0 else int(m.get_meta("camadas", 1))
		var chave := [_regiao(m.global_position), malha, m.material_override, m.cast_shadow, camadas]
		if not _lotes.has(chave):
			_lotes[chave] = {"no": null, "itens": [], "mat": m.material_override, "sombra": m.cast_shadow, "reg": chave[0], "malha": malha, "camadas": camadas}
		var lote: Dictionary = _lotes[chave]
		var item := {"mi": m, "tamanho": (m.mesh as BoxMesh).size if caixa else Vector3.ONE, "folha": id,
			"custom": m.get_meta("custom", Color(0, 0, 0, 0))}  # cores das partes (PaletaCores)
		lote.itens.append(item)
		lote["refazer"] = true
		lista.append(item)
		m.set_meta("camadas", camadas)
		m.layers = 0  # não desenha sozinha (nem nas câmeras do olho): o lote desenha
	if lista.is_empty():
		return false
	_de_folha[id] = lista
	return true


static func _tem_material_por_superficie(m: MeshInstance3D) -> bool:
	for s in m.get_surface_override_material_count():
		if m.get_surface_override_material(s) != null:
			return true
	return false


## Tira as peças do dono (construção ou objeto); os lotes delas são refeitos no próximo quadro.
func tirar(cid: String) -> void:
	for id in _de_construcao.get(cid, []):
		for item in _de_folha.get(id, []):
			for k in _lotes:
				var lote: Dictionary = _lotes[k]
				var i: int = lote.itens.find(item)
				if i >= 0:
					lote.itens.remove_at(i)
					lote["refazer"] = true
		_de_folha.erase(id)
		_sujas.erase(id)
		_animando.erase(id)
	_de_construcao.erase(cid)


## A folha mexeu (porta abriu, foi cortada): o desenho dela é refeito no próximo quadro. ms > 0: segue a
## folha a cada quadro por esse tempo (animação).
func sujar(id: String, ms := 0) -> void:
	_sujas[id] = true
	if ms > 0:
		_animando[id] = Time.get_ticks_msec() + ms


## As folhas de uma construção mexeram (corte do andar dela).
func sujar_construcao(cid: String) -> void:
	for id in _de_construcao.get(cid, []):
		_sujas[id] = true


## Tudo pode ter mexido (recorte das paredes).
func sujar_tudo() -> void:
	_tudo_sujo = true


## Desenhos que os lotes fazem (para o painel e as medidas).
func desenhos() -> int:
	var n := 0
	for k in _lotes:
		if is_instance_valid(_lotes[k].no) and not _lotes[k].itens.is_empty():
			n += 1
	return n


func _process(_d: float) -> void:
	atualizar()


## Leva ao desenho o que mudou (o ConstrutorMapa chama a cada quadro; os testes, quando querem).
func atualizar() -> void:
	PaletaCores.padrao().subir()
	for k in _lotes.keys():
		var lote: Dictionary = _lotes[k]
		if lote.get("refazer", false):
			_montar(k, lote)
	if _tudo_sujo:
		_tudo_sujo = false
		for k in _lotes:
			_por_todas(_lotes[k])
		_sujas.clear()
		return
	var agora := Time.get_ticks_msec()
	for id in _animando.keys():
		if agora > int(_animando[id]):
			_animando.erase(id)
		_sujas[id] = true
	if _sujas.is_empty():
		return
	for id in _sujas:
		for item in _de_folha.get(id, []):
			if item.has("mm"):
				(item.mm as MultiMesh).set_instance_transform(int(item.i), _xf(item))
	_sujas.clear()


func _montar(k: Variant, lote: Dictionary) -> void:
	lote.erase("refazer")
	var no: MultiMeshInstance3D = lote.no
	if lote.itens.is_empty():
		if is_instance_valid(no):
			no.queue_free()
		_lotes.erase(k)
		return
	if not is_instance_valid(no):
		no = MultiMeshInstance3D.new()
		var reg: Vector2i = lote.reg
		no.name = "Lote_%d_%d" % [reg.x, reg.y]
		no.material_override = lote.mat
		no.cast_shadow = lote.sombra
		no.layers = lote.camadas
		no.multimesh = MultiMesh.new()
		no.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		no.multimesh.use_custom_data = true  # números das cores das partes dos objetos (material_asset)
		no.multimesh.mesh = lote.malha
		add_child(no)
		lote.no = no
	var mm := no.multimesh
	mm.instance_count = lote.itens.size()
	for i in lote.itens.size():
		var item: Dictionary = lote.itens[i]
		item["mm"] = mm
		item["i"] = i
	_por_todas(lote)


func _por_todas(lote: Dictionary) -> void:
	for item in lote.itens:
		if item.has("mm"):
			(item.mm as MultiMesh).set_instance_transform(int(item.i), _xf(item))
			(item.mm as MultiMesh).set_instance_custom_data(int(item.i), item.custom)


## Onde a caixa vai: a da folha de origem, na medida dela; escondida ou cortada (só sombra) = some.
static func _xf(item: Dictionary) -> Transform3D:
	var mi: MeshInstance3D = item.mi
	if not is_instance_valid(mi) or not mi.is_inside_tree():
		return Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	var xf := mi.global_transform
	if not mi.is_visible_in_tree() or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		return Transform3D(Basis.from_scale(Vector3.ZERO), xf.origin)  # no lugar: não estica a caixa do lote
	return Transform3D(xf.basis * Basis.from_scale(item.tamanho), xf.origin)


func _regiao(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / regiao), floori(p.z / regiao))
