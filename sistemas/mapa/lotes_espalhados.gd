class_name LotesEspalhados
extends Node3D
## Desenho dos espalhados (Espalhar): grama, flores e pedras direto em MultiMesh, sem nó por item. Um nó por
## bloco de 32 m (Esp_x_z) com uma MultiMesh por asset e peça do modelo. Os pequenos somem de longe
## (visibility_range: Qualidade "espalhados_m") e não fazem sombra.
##
## Entrada: a receita e o terreno (altura de cada item). Saída: os nós de desenho. Quem muda a receita avisa
## os blocos tocados (atualizar) ou os blocos do terreno que mexeram (no_terreno): o resto fica como está.

const PEQUENO_M := 0.6  ## mais baixo que isto: some de longe e não faz sombra
const PEDACO_M := 16.0

var alcance_m := 35.0  ## distância (da câmera) em que os pequenos somem; 0 = nunca
var modelo_baixo := false
var _blocos := {}  ## chave do bloco (Vector2i) -> Node3D


func _init() -> void:
	name = "Espalhados"


func limpar() -> void:
	for k in _blocos:
		if is_instance_valid(_blocos[k]):
			_blocos[k].queue_free()
	_blocos.clear()


## Monta todos os blocos da receita.
func montar(dados: Dictionary, terreno: Terreno) -> void:
	limpar()
	for e in dados.get("espalhados", []):
		_montar_bloco(e, terreno)


## Refaz os blocos de ids dados (os que o Desfazer mexeu) e tira os que saíram da receita.
func atualizar(dados: Dictionary, terreno: Terreno, ids: Array) -> void:
	var existem := {}
	for e in dados.get("espalhados", []):
		var k := Espalhar._chave(e)
		existem[k] = true
		if String(e.get("id", "")) in ids or not _blocos.has(k):
			_montar_bloco(e, terreno)
	for k in _blocos.keys():
		if not existem.has(k):
			_tirar(k)


## O relevo mudou nos blocos do terreno de ids dados ("b<x>_<z>"): os espalhados em cima deles descem ou sobem.
func no_terreno(dados: Dictionary, terreno: Terreno, ids_terreno: Array) -> void:
	if _blocos.is_empty():
		return
	var caixas: Array = []
	var lado := Terreno.BLOCO * terreno.lado
	for id in ids_terreno:
		var k = Terreno.chave_do_id(String(id))
		if k != null:
			caixas.append(Rect2(Vector2(k) * lado, Vector2(lado, lado)))
	if caixas.is_empty():
		montar(dados, terreno)  # terreno inteiro trocado (gerador)
		return
	for e in dados.get("espalhados", []):
		var k := Espalhar._chave(e)
		var r := Rect2(Vector2(k) * Espalhar.BLOCO, Vector2.ONE * Espalhar.BLOCO)
		if caixas.any(func(c): return c.intersects(r)):
			_montar_bloco(e, terreno)


## Desenhos feitos (para o painel).
func desenhos() -> int:
	var n := 0
	for k in _blocos:
		if is_instance_valid(_blocos[k]):
			n += _blocos[k].get_child_count()
	return n


func _tirar(k: Vector2i) -> void:
	if is_instance_valid(_blocos.get(k)):
		_blocos[k].queue_free()
	_blocos.erase(k)


func _montar_bloco(e: Dictionary, terreno: Terreno) -> void:
	var k := Espalhar._chave(e)
	_tirar(k)
	var lista := Espalhar.itens(e)
	if lista.is_empty():
		return
	var no := Node3D.new()
	no.name = "Esp_%d_%d" % [k.x, k.y]
	add_child(no)
	_blocos[k] = no
	var por_asset := {}
	for it in lista:
		if not por_asset.has(it.asset):
			por_asset[it.asset] = []
		por_asset[it.asset].append(it)
	var custom := PaletaCores.padrao().custom_de(null)
	for asset: String in por_asset:
		var mod := BibliotecaAssets.modelo(asset, modelo_baixo)
		if mod.is_empty():
			continue
		var cat := Catalogo.padrao().de(asset)
		var esc := float(cat.get("escala", 1.0))
		var pequeno := Catalogo.tamanho(cat).y < PEQUENO_M and alcance_m > 0.0
		# os pequenos em pedaços de 16 m: o alcance vale por pedaço (o bloco inteiro sumiria de uma vez)
		var pedacos := {}
		for it in por_asset[asset]:
			var p: Vector2 = it.pos
			var sub := Vector2i(floori(p.x / PEDACO_M), floori(p.y / PEDACO_M)) if pequeno else Vector2i.ZERO
			var y := terreno.altura_em(p) if terreno != null else 0.0
			var b := Basis(Vector3.UP, deg_to_rad(float(it.giro))).scaled(Vector3.ONE * float(it.escala) * esc)
			if not pedacos.has(sub):
				pedacos[sub] = []
			pedacos[sub].append(Transform3D(b, Vector3(p.x, y, p.y)))
		for sub in pedacos:
			for pc in mod.pecas:
				no.add_child(_multimesh(pedacos[sub], pc, custom, pequeno))


func _multimesh(xfs: Array, pc: Dictionary, custom: Color, pequeno: bool) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = pc.malha
	mm.instance_count = xfs.size()
	var pxf: Transform3D = pc.xf
	for i in xfs.size():
		mm.set_instance_transform(i, (xfs[i] as Transform3D) * pxf)
		mm.set_instance_custom_data(i, custom)
	mmi.multimesh = mm
	mmi.layers = OlhoVisao.CAMADA_OBJETOS
	if pequeno:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = alcance_m
		mmi.visibility_range_end_margin = alcance_m * 0.1
	return mmi
