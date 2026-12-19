class_name MontagemTerreno
extends RefCounted
## Nós do terreno de um mapa: pedaços da malha, água e a fundação (saia) de cada casa acima do chão.
## Entrada: receita, nó onde pendurar, materiais e passo da malha (qualidade). Saída: nós 3D.
## Refaz só o que um lote mexeu (blocos tocados e vizinhos, água, cores). Sem regra de jogo.

## Terreno da receita, como foi montado (null antes de montar).
var terreno: Terreno
## Material único do terreno (cores das camadas nos uniforms); null sem terreno.
var material: ShaderMaterial

var _raiz: Node3D
var _mats: Dictionary
var _passo := 1
## Lado das texturas das camadas (512 no baixo, 1024 nos outros; ConstrutorMapa põe).
var lado_textura := 1024
var _no: Node3D  ## "Terreno": pedaços TP_x_y e "Agua"
var _area := Rect2()
var _pedacos := {}  ## Vector2i -> MeshInstance3D
var _fundacoes := {}  ## id da construção -> true (a malha mora nos lotes de desenho, por região)
## Lotes de desenho do ConstrutorMapa: as fundações vão para eles (uma cidade de 140 casas tinha um desenho
## por fundação). Sem lotes (null), cada fundação é um nó.
var lotes: LotesDesenho
var _mat_fundacao: ShaderMaterial
var _mascaras: MascarasTerreno  ## pintura numa textura (pintar não refaz malha)


func _init(raiz: Node3D, mats: Dictionary, passo: int) -> void:
	_raiz = raiz
	_mats = mats
	_passo = passo


## Monta tudo. casas = caixa das construções (o terreno vai até 16 m em volta delas).
func montar(dados: Dictionary, casas: AABB) -> void:
	if is_instance_valid(_no):
		_no.queue_free()
	_no = null
	material = null
	_pedacos.clear()
	terreno = Terreno.de(dados)
	_area = _area_de(dados, terreno, casas)
	if _area.size == Vector2.ZERO:
		return
	_no = Node3D.new()
	_no.name = "Terreno"
	_raiz.add_child(_no)
	material = _material(terreno)
	TexturasTerreno.aplicar(material, terreno.camadas, lado_textura)
	_mascaras = MascarasTerreno.new()
	_mascaras.montar(terreno, _area, material)
	for kp in MalhaTerreno.pedacos_da_area(terreno, _area):
		_montar_pedaco(kp)
	_montar_agua()


## Refaz só o que mudou: pintura = só a textura dos blocos tocados; relevo = os pedaços que usam pontos do
## bloco (o dele e, na borda, o vizinho); água; cores.
## Depois, as fundações das casas perto do que mudou.
func atualizar(dados: Dictionary, lote: Dictionary, casas: AABB) -> void:
	_atualizar_malha(dados, lote, casas)
	_fundacoes_perto(dados, lote)


func _atualizar_malha(dados: Dictionary, lote: Dictionary, casas: AABB) -> void:
	var novo := Terreno.de(dados)
	var area := _area_de(dados, novo, casas)
	if not is_instance_valid(_no) or area != _area:
		montar(dados, casas)
		return
	var velho := terreno
	terreno = novo
	var refazer := {}
	var pintados: Array = []
	var agua := false
	var cores := false
	var todos := false  ## ordem, visibilidade ou camada apagada: o que vai em cada canal da pintura muda
	for o in lote.get("ops", []):
		var cam: Array = o.get("alvo", o.get("lista", []))
		if cam.size() < 2 or String(cam[0]) != "terreno":
			continue
		match String(cam[1]):
			"blocos":
				var k: Variant = Terreno.chave_do_id(_id_do_bloco(o, cam))
				if k == null:
					continue
				pintados.append(k)
				if velho == null or velho.alturas_do_bloco(k) != novo.alturas_do_bloco(k):
					for kp in MalhaTerreno.pedacos_do_bloco(k, _passo):
						refazer[kp] = true
			"aguas":
				agua = true
			"camadas":
				cores = true
				var so_cor: bool = String(o.get("op", "")) == "muda" and cam.size() > 2 and o.get("para", {}).keys().all(func(x): return x in ["cor", "cor2", "nome", "material", "textura", "metros", "giro"])
				if not so_cor:
					todos = true
			_:
				montar(dados, casas)
				return
	if cores:
		_cores(material, terreno)
		TexturasTerreno.aplicar(material, terreno.camadas, lado_textura)
	if todos:
		_mascaras.atualizar(terreno, [])
	elif not pintados.is_empty():
		_mascaras.atualizar(terreno, pintados)
	var da_area := MalhaTerreno.pedacos_da_area(terreno, _area)
	for kp in refazer:
		if da_area.has(kp):
			_montar_pedaco(kp)
	if agua:
		_montar_agua()


static func _id_do_bloco(o: Dictionary, cam: Array) -> String:
	return String(cam[2]) if cam.size() > 2 else String(o.get("item", {}).get("id", ""))


## Área do terreno: a da receita (ou dos blocos) somada às casas, com folga. Rect2() = sem terreno.
static func _area_de(dados: Dictionary, t: Terreno, casas: AABB) -> Rect2:
	if typeof(dados.get("terreno")) != TYPE_DICTIONARY:
		return Rect2()
	var r := t.area()
	if casas.size != Vector3.ZERO:
		var em_volta := Rect2(Vector2(casas.position.x, casas.position.z), Vector2(casas.size.x, casas.size.z)).grow(16.0)
		r = em_volta if r.size == Vector2.ZERO else r.merge(em_volta)
	return r


func _montar_pedaco(kp: Vector2i) -> void:
	if _pedacos.has(kp) and is_instance_valid(_pedacos[kp]):
		var velho: Node = _pedacos[kp]
		velho.get_parent().remove_child(velho)  # sai já da árvore: o novo fica com o mesmo nome
		velho.queue_free()
	_pedacos.erase(kp)
	var malha := MalhaTerreno.pedaco(terreno, kp, _area, _passo)
	if malha == null:
		return
	var mi := MeshInstance3D.new()
	mi.name = "TP_%d_%d" % [kp.x, kp.y]
	mi.mesh = malha
	mi.material_override = material
	_no.add_child(mi)
	_pedacos[kp] = mi


func _montar_agua() -> void:
	var velha := _no.get_node_or_null("Agua")
	if velha:
		velha.free()
	var malha := MalhaTerreno.agua(terreno)
	if malha == null:
		return
	var mi := MeshInstance3D.new()
	mi.name = "Agua"
	mi.mesh = malha
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.16, 0.30, 0.34, 0.78)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.08
	m.metallic = 0.25
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	_no.add_child(mi)


## Material único do terreno (todas as malhas): cores das camadas nos uniforms; mudar a cor não refaz malha.
static func _material(t: Terreno) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://mundo/terreno/terreno.gdshader")
	var ruido := NoiseTexture2D.new()
	ruido.width = 256
	ruido.height = 256
	ruido.seamless = true
	ruido.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.02
	ruido.noise = fn
	m.set_shader_parameter("ruido", ruido)
	_cores(m, t)
	return m


static func _cores(m: ShaderMaterial, t: Terreno) -> void:
	var c1 := PackedVector3Array()
	var c2 := PackedVector3Array()
	var n := mini(t.camadas.size(), Terreno.MAX_CAMADAS)
	for k in Terreno.MAX_CAMADAS:
		var par: Array = MalhaTerreno.cores_da_camada(t.camadas[k]) if k < n else [Color.WHITE, Color.WHITE]
		var a: Color = (par[0] as Color).srgb_to_linear()  # o shader recebe cor linear (como o ALBEDO)
		var b: Color = (par[1] as Color).srgb_to_linear()
		c1.append(Vector3(a.r, a.g, a.b))
		c2.append(Vector3(b.r, b.g, b.b))
	m.set_shader_parameter("n_camadas", n)
	m.set_shader_parameter("cores", c1)
	m.set_shader_parameter("cores2", c2)


# ------------------------------------------------------------------ fundações (casa acima do chão)
func montar_fundacoes(dados: Dictionary, pular := {}) -> void:
	for id in _fundacoes.keys():
		tirar_fundacao(id)
	if typeof(dados.get("terreno")) != TYPE_DICTIONARY:
		return
	var casas: Array = []
	for c in dados.get("construcoes", []):
		if not pular.has(String(c.get("id", ""))):
			casas.append(c)
	# As malhas (só contas no terreno e na casa) saem uma por núcleo; pôr na cena fica aqui.
	var t: Terreno = terreno if terreno else Terreno.de(dados)
	var malhas: Array = []
	malhas.resize(casas.size())
	var tarefa := WorkerThreadPool.add_group_task(func(i: int) -> void:
		malhas[i] = Fundacao.arrays(casas[i], t), casas.size(), -1, true, "fundações")
	WorkerThreadPool.wait_for_group_task_completion(tarefa)
	for i in casas.size():
		_por_fundacao(String(casas[i].get("id", "")), Fundacao.de_arrays(malhas[i]))


## Saia de pedra embaixo da casa, onde o chão desce (só com terreno na receita).
func montar_fundacao(dados: Dictionary, c: Dictionary) -> void:
	var id := String(c.get("id", ""))
	tirar_fundacao(id)
	if typeof(dados.get("terreno")) != TYPE_DICTIONARY:
		return
	_por_fundacao(id, Fundacao.malha(c, terreno if terreno else Terreno.de(dados)))


func _por_fundacao(id: String, malha: ArrayMesh) -> void:
	if malha == null:
		return
	if _mat_fundacao == null:
		_mat_fundacao = Fundacao.material()
	var mi := MeshInstance3D.new()
	mi.name = "Fundacao_" + id
	mi.mesh = malha
	mi.material_override = _mats.get("fundacao", _mat_fundacao)
	if lotes:
		lotes.registrar_solta("fundacao:" + id, mi)
		mi.free()
		_fundacoes[id] = true
		return
	_raiz.add_child(mi)
	_fundacoes[id] = mi


## A casa tem fundação montada (para os testes).
func tem_fundacao(id: String) -> bool:
	return _fundacoes.has(id)


func tirar_fundacao(id: String) -> void:
	if lotes:
		lotes.tirar("fundacao:" + id)
	if _fundacoes.has(id):
		var no: Variant = _fundacoes[id]
		if no is Node and is_instance_valid(no):
			no.get_parent().remove_child(no)
			no.queue_free()
		_fundacoes.erase(id)


## Depois de mexer no chão: refaz a fundação das casas perto dos blocos tocados.
func _fundacoes_perto(dados: Dictionary, lote: Dictionary) -> void:
	var lado_bloco := terreno.lado * Terreno.BLOCO
	var areas: Array = []
	var tudo := false
	for o in lote.get("ops", []):
		var cam: Array = o.get("alvo", o.get("lista", []))
		if cam.is_empty():
			if String(o.get("op", "")) == "muda" and o.get("para", {}).has("terreno"):
				tudo = true
			continue
		if String(cam[0]) != "terreno":
			continue
		if cam.size() < 2:
			tudo = true
			continue
		if String(cam[1]) != "blocos":
			continue
		var k: Variant = Terreno.chave_do_id(_id_do_bloco(o, cam))
		if k == null:
			tudo = true
			continue
		var kk: Vector2i = k
		areas.append(Rect2(Vector2(kk) * lado_bloco, Vector2(lado_bloco, lado_bloco)).grow(terreno.lado))
	if areas.is_empty() and not tudo:
		return
	var escondidas := Grupos.escondidas(dados)
	for c in dados.get("construcoes", []):
		if escondidas.has(String(c.get("id", ""))):
			continue
		var cx := Construcoes.caixa(c, 0.5)
		if tudo or areas.any(func(r): return r.intersects(cx)):
			montar_fundacao(dados, c)
