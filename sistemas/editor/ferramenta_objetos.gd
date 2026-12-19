class_name FerramentaObjetos
extends FerramentaBase
## Espaço Decorar, modo Objetos (F4): colocar, escolher e mexer nos objetos (móveis, barris, pedras).
## As contas são do EdicaoObjetos e do Catalogo (núcleo); aqui só se lê o mouse, mostra o fantasma e a
## seleção e pede ao editor. Cada ação é um passo do Desfazer.
##
##   Com um asset escolhido no navegador: o fantasma segue o mouse (na grade); clique coloca e continua
##   colocando; [ ] gira 15° (Shift 90°); Alt+roda muda o tamanho; Esc para de colocar.
##   Sem asset: clique escolhe o objeto (Shift soma); arrastar move (Alt: livre; Ctrl: meia casa);
##   [ ] gira; Alt+roda escala; Ctrl+D duplica; Delete apaga; Esc solta.
##   Em cima de mesa, balcão ou caixote o objeto pousa no topo.

signal selecao_mudou
signal asset_mudou

const COR_SELECAO := Color(1.0, 0.78, 0.25, 0.95)
const COR_MOUSE := Color(1.0, 1.0, 1.0, 0.55)
const COR_FANTASMA := Color(0.45, 1.0, 0.55, 0.9)
const GIRO := 15.0
const PASSO_ESCALA := 1.1

var selecao: Array = []  ## ids dos objetos escolhidos
var asset_escolhido := ""  ## "" = escolher/editar; senão, colocando este asset
## Como os próximos objetos saem (o painel mexe): giro (graus), escala (número), cores ({parte: "#hex"}).
var novo := {"giro": 0.0, "escala": 1.0, "cores": {}}

var _fantasma: Node3D
var _fantasma_ok := false
var _fantasma_pos := Vector3.ZERO
var _mouse_em := ""  ## objeto debaixo do mouse
var _apertou_em := Vector3.INF  ## onde o botão desceu em cima da seleção (mundo)
var _arrastando := false
var _de_onde := {}  ## id -> Vector3 (lugar antes de arrastar)
var _arrasto := Vector3.ZERO
var _raios: Array = []  ## [{id, inv: Transform3D, caixa: AABB}] para achar objeto pelo mouse
var _raios_versao := -1
var _versao := 0
var cantos_curvos := false  ## peças modulares novas fazem curva em vez de canto
var _pintando := 0  ## > 0: arrastando um modular (cada casa nova ganha peça; tudo um passo do Desfazer)
var _pinceladas := 0


func modos() -> Array:
	return ["objetos"]


func dica() -> String:
	if _modular_escolhido():
		return "Clique ou arraste pelas casas: %s (pontas, cantos e cruzamentos saem sozinhos) · Esc: parar" % Catalogo.padrao().de(asset_escolhido).nome
	if asset_escolhido != "":
		return "Clique coloca %s · [ ] gira (Shift 90°) · Alt+roda: tamanho · Alt: sem grade · Esc: parar" % Catalogo.padrao().de(asset_escolhido).nome
	if selecao.is_empty():
		return "Escolha um objeto no navegador para colocar · Clique num objeto para editar (Shift soma)"
	return "Arraste para mover (Alt: livre, Ctrl: meia casa) · [ ] gira · Alt+roda escala · Ctrl+D duplica · Delete apaga"


func cancelar() -> void:
	_arrastando = false
	_apertou_em = Vector3.INF
	_arrasto = Vector3.ZERO
	_de_onde.clear()


func _ready() -> void:
	super._ready()
	if editor:
		editor.mudou.connect(func(): _versao += 1)


# ------------------------------------------------------------------ pedidos (painel e testes)
## Começa a colocar o asset ("" para de colocar).
func escolher_asset(id: String) -> void:
	asset_escolhido = id
	if id != "":
		selecao = []
		selecao_mudou.emit()
		novo["cores"] = {}
	_montar_fantasma()
	asset_mudou.emit()
	_refazer_previa()


func escolher(ids: Array, somar := false) -> void:
	var nova: Array = selecao.duplicate() if somar else []
	for id in ids:
		if somar and id in nova:
			nova.erase(id)
		elif not id in nova:
			nova.append(id)
	selecao = EdicaoObjetos.existentes(editor.dados, nova)
	selecao_mudou.emit()
	_refazer_previa()


## Coloca o asset escolhido em p (mundo). Devolve o id novo ("" se não deu). Modular (balcão, cerca): na
## casa da grade, esticado para ela, sem giro (o jeito sai dos vizinhos); casa já ocupada pelo mesmo não repete.
func colocar_em(p: Vector3, junta := "") -> String:
	if asset_escolhido == "":
		return ""
	var opc := novo
	var e := Catalogo.padrao().de(asset_escolhido)
	if not Modulares.de(e).is_empty():
		var k := Modulares.escala(e, editor.grade)
		opc = {"giro": 0.0, "escala": Vector3(k, 1.0, k), "cores": novo.cores, "curvo": cantos_curvos}
		if _modular_em(p) != "":
			return ""
	var r := EdicaoObjetos.colocar(editor.dados, asset_escolhido, p, opc)
	if junta != "":
		r["junta"] = junta
	if not editor.aplicar(r):
		return ""
	return String(r.novos[0])


## O objeto do mesmo modular escolhido na casa de p (mesma altura), ou "".
func _modular_em(p: Vector3) -> String:
	var casa := editor.grade.casa_de(Vector2(p.x, p.z))
	for o in editor.dados.get("objetos", []):
		var q: Array = o.get("pos", [0, 0, 0])
		if Catalogo.asset_de(o) == asset_escolhido and absf(float(q[1]) - p.y) < 0.05 and editor.grade.casa_de(Vector2(float(q[0]), float(q[2]))) == casa:
			return String(o.id)
	return ""


func _modular_escolhido() -> bool:
	return asset_escolhido != "" and not Modulares.de(Catalogo.padrao().de(asset_escolhido)).is_empty()


func girar(graus: float) -> void:
	if asset_escolhido != "":
		novo["giro"] = fposmod(float(novo.giro) + graus, 360.0)
		_atualizar_fantasma()
		asset_mudou.emit()
	elif not selecao.is_empty():
		editor.aplicar(EdicaoObjetos.girar(editor.dados, selecao, graus, "girar_obj"))


func escalar(fator: float) -> void:
	if asset_escolhido != "":
		novo["escala"] = clampf(float(novo.escala) * fator, EdicaoObjetos.ESCALA_MIN, EdicaoObjetos.ESCALA_MAX)
		_atualizar_fantasma()
		asset_mudou.emit()
	elif not selecao.is_empty():
		editor.aplicar(EdicaoObjetos.escalar(editor.dados, selecao, fator, "escalar_obj"))


func por_giro(graus: float) -> void:
	if asset_escolhido != "":
		novo["giro"] = graus
		_atualizar_fantasma()
	elif not selecao.is_empty():
		editor.aplicar(EdicaoObjetos.por_giro(editor.dados, selecao, graus, "giro_obj"))


func por_escala(e: float) -> void:
	if asset_escolhido != "":
		novo["escala"] = e
		_atualizar_fantasma()
	elif not selecao.is_empty():
		editor.aplicar(EdicaoObjetos.por_escala(editor.dados, selecao, e, "escala_obj"))


## Cor da parte (cor "" = a do modelo) na seleção, ou nos próximos objetos se está colocando.
func colorir(parte: int, cor: String) -> void:
	if asset_escolhido != "":
		var c: Dictionary = novo.cores
		if cor == "":
			c.erase(str(parte))
		else:
			c[str(parte)] = cor
		_atualizar_fantasma()
		asset_mudou.emit()
	elif not selecao.is_empty():
		editor.aplicar(EdicaoObjetos.colorir(editor.dados, selecao, parte, cor, "cor_obj_%d" % parte))


## Cantos curvos: nos escolhidos (se há) e nos próximos a colocar.
func curvar(curvo: bool) -> void:
	cantos_curvos = curvo
	if not selecao.is_empty():
		editor.aplicar(EdicaoObjetos.curvar(editor.dados, selecao, curvo))


func mudar_hitbox(campos: Dictionary) -> void:
	if not selecao.is_empty():
		editor.aplicar(EdicaoObjetos.mudar_hitbox(editor.dados, selecao, campos))


func duplicar() -> void:
	if selecao.is_empty():
		return
	var lado := editor.grade.lado_m
	var r := EdicaoObjetos.duplicar(editor.dados, selecao, Vector3(lado, 0.0, lado))
	if editor.aplicar(r):
		escolher(r.get("novos", []))


func apagar() -> void:
	if selecao.is_empty():
		return
	if editor.aplicar(EdicaoObjetos.apagar(editor.dados, selecao)):
		escolher([])


## Os objetos escolhidos (dicionários da receita).
func objetos_escolhidos() -> Array:
	var saida: Array = []
	for id in selecao:
		var o = Receita.resolver(editor.dados, ["objetos", String(id)])
		if typeof(o) == TYPE_DICTIONARY:
			saida.append(o)
	return saida


# ------------------------------------------------------------------ onde está o mouse
## O objeto debaixo do mouse (o mais perto da câmera), ou "".
func objeto_em(tela: Vector2) -> String:
	var r := _raio_objetos(tela)
	return String(r.get("id", ""))


## {id, t, ponto, topo} do objeto que o raio acerta primeiro; {} se nenhum.
func _raio_objetos(tela: Vector2, ignorar := {}) -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	if cam == null or editor.construtor == null:
		return {}
	_rever_raios()
	var o := cam.project_ray_origin(tela)
	var d := cam.project_ray_normal(tela)
	var melhor := {}
	var t_min := INF
	for r in _raios:
		if ignorar.has(r.id):
			continue
		var inv: Transform3D = r.inv
		var ol := inv * o
		var dl := (inv.basis * d)
		var hit = (r.caixa as AABB).intersects_ray(ol, dl)
		if hit == null:
			continue
		var pm: Vector3 = (inv.affine_inverse() * (hit as Vector3))
		var t := pm.distance_to(o)
		if t < t_min:
			t_min = t
			var topo := absf((hit as Vector3).y - (r.caixa as AABB).end.y) < 0.02
			melhor = {"id": r.id, "t": t, "ponto": pm, "topo": topo}
	return melhor


func _rever_raios() -> void:
	if _raios_versao == _versao:
		return
	_raios_versao = _versao
	_raios.clear()
	var escondidas := Grupos.escondidas(editor.dados)
	var baixo := bool(editor.construtor.ajustes().get("modelo_baixo", false))
	for o in editor.dados.get("objetos", []):
		var id := String(o.get("id", ""))
		if escondidas.has(id):
			continue
		var mod := BibliotecaAssets.modelo(Catalogo.asset_de(o), baixo)
		if mod.is_empty():
			continue
		var no := Node3D.new()
		ConstrutorMapa.aplicar_lugar(no, o)
		_raios.append({"id": id, "inv": no.transform.affine_inverse(), "caixa": mod.caixa})
		no.free()


## Ponto do chão debaixo do mouse (terreno, piso de casa à vista ou plano 0); INF se nada.
func ponto_chao(tela: Vector2, ignorar := {}) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam == null or editor.construtor == null:
		return Vector3.INF
	var o := cam.project_ray_origin(tela)
	var d := cam.project_ray_normal(tela)
	if d.y > -1e-4:
		return Vector3.INF
	var bl := editor.bloqueios()
	var melhor := Vector3.INF
	var t_min := INF
	if bl.terreno != null:
		var hit = bl.terreno.raio(o, d)
		if hit != null:
			melhor = hit
			t_min = (hit as Vector3).distance_to(o)
	for c: Dictionary in editor.raio_casas().cruzadas(o, d):
		var topo: float = editor.construtor.andar_de_cima_visivel(String(c.get("id", "")))
		for A in c.get("andares", []):
			var y := Construcoes.cota_mundo(c, A)
			if not is_nan(topo) and y > topo + 0.01:
				continue
			var t := (y - o.y) / d.y
			if t <= 0.0 or t >= t_min:
				continue
			var q := o + d * t
			if bl.tem_piso(Vector2(q.x, q.z), y):
				t_min = t
				melhor = q
	if bl.terreno == null and melhor == Vector3.INF:
		var t0 := -o.y / d.y
		if t0 > 0.0:
			melhor = o + d * t0
	# em cima de mesa, balcão, caixote: pousa no topo
	var obj := _raio_objetos(tela, ignorar)
	if not obj.is_empty() and obj.topo and float(obj.t) < t_min:
		melhor = obj.ponto
	return melhor


## Encaixe do ponto na grade conforme o tamanho do objeto: pegada de n casas fica alinhada com a grade.
## jeito: "casa" (padrão), "meia" (Ctrl) ou "livre" (Alt).
func encaixar(p: Vector3, asset: String, escala: float, giro: float, jeito := "casa") -> Vector3:
	if jeito == "livre":
		return p
	var g := editor.grade
	var lado := g.lado_m if jeito == "casa" else g.lado_m * 0.5
	var tam := Catalogo.tamanho(Catalogo.padrao().de(asset), {"escala": escala})
	var deitado := int(roundf(fposmod(giro, 180.0) / 90.0)) % 2 == 1
	var tx := tam.z if deitado else tam.x
	var tz := tam.x if deitado else tam.z
	var q := Vector2(p.x, p.z) - g.origem
	var nx := maxi(1, roundi(tx / lado))
	var nz := maxi(1, roundi(tz / lado))
	var x := (floorf(q.x / lado) + 0.5) * lado if nx % 2 == 1 else roundf(q.x / lado) * lado
	var z := (floorf(q.y / lado) + 0.5) * lado if nz % 2 == 1 else roundf(q.y / lado) * lado
	return Vector3(x + g.origem.x, p.y, z + g.origem.y)


func _jeito_encaixe() -> String:
	if Input.is_key_pressed(KEY_ALT):
		return "livre"
	if Input.is_key_pressed(KEY_CTRL):
		return "meia"
	return "casa"


# ------------------------------------------------------------------ mouse e teclas
func _unhandled_input(e: InputEvent) -> void:
	if not ativa() or editor.historico == null:
		return
	if e is InputEventMouseMotion:
		mouse_tela = e.position
		_ao_mover_mouse()
	elif e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		mouse_tela = b.position
		if b.alt_pressed and b.pressed and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			escalar(PASSO_ESCALA if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / PASSO_ESCALA)
			get_viewport().set_input_as_handled()
			return
		if b.button_index != MOUSE_BUTTON_LEFT:
			_clique_direito(b)
			return
		get_viewport().set_input_as_handled()
		if b.pressed:
			get_viewport().gui_release_focus()
			_apertar(b.shift_pressed)
		else:
			_soltar()
	elif e is InputEventKey and e.pressed and not e.echo:
		var k := e as InputEventKey
		var feito := true
		if k.ctrl_pressed or k.meta_pressed:
			if k.physical_keycode == KEY_D:
				duplicar()
			else:
				feito = false
		else:
			match k.physical_keycode:
				KEY_DELETE, KEY_BACKSPACE:
					apagar()
				KEY_BRACKETLEFT:
					girar(-(90.0 if k.shift_pressed else GIRO))
				KEY_BRACKETRIGHT:
					girar(90.0 if k.shift_pressed else GIRO)
				KEY_ESCAPE:
					if asset_escolhido != "":
						escolher_asset("")
					elif not selecao.is_empty():
						escolher([])
					else:
						feito = false
				_:
					feito = false
		if feito:
			get_viewport().set_input_as_handled()


func _ao_mover_mouse() -> void:
	if asset_escolhido != "":
		var p := ponto_chao(mouse_tela)
		_fantasma_ok = p != Vector3.INF
		if _fantasma_ok:
			_fantasma_pos = encaixar(p, asset_escolhido, float(novo.escala), float(novo.giro), "casa" if _modular_escolhido() else _jeito_encaixe())
			if _pintando > 0:
				colocar_em(_fantasma_pos, Historico.ACUMULA + "modular%d" % _pinceladas)
		_atualizar_fantasma()
		return
	if _apertou_em != Vector3.INF:
		var p := ponto_chao(mouse_tela, _ignorar_selecao())
		if p == Vector3.INF:
			return
		var d := p - _apertou_em
		if not _arrastando and Vector2(d.x, d.z).length() > editor.grade.lado_m * 0.3:
			_arrastando = true
		if _arrastando:
			_arrastar_para(p)
		return
	var antes := _mouse_em
	_mouse_em = objeto_em(mouse_tela)
	if _mouse_em != antes:
		_refazer_previa()


func _ignorar_selecao() -> Dictionary:
	var ign := {}
	for id in selecao:
		ign[String(id)] = true
	return ign


func _apertar(somar: bool) -> void:
	if asset_escolhido != "":
		if _fantasma_ok and _modular_escolhido():
			_pinceladas += 1
			_pintando = 1
			colocar_em(_fantasma_pos, Historico.ACUMULA + "modular%d" % _pinceladas)
		elif _fantasma_ok:
			colocar_em(_fantasma_pos)
		return
	var alvo := objeto_em(mouse_tela)
	if somar:
		if alvo != "":
			escolher([alvo], true)
		return
	if alvo == "":
		escolher([])
		return
	if not alvo in selecao:
		escolher([alvo])
	_apertou_em = ponto_chao(mouse_tela, _ignorar_selecao())
	_de_onde.clear()
	for o in objetos_escolhidos():
		_de_onde[String(o.id)] = ConstrutorMapa._vec3(o.get("pos"))


## Durante o arrasto, os nós andam direto (sem refazer o mapa); a receita muda ao soltar (um passo).
func _arrastar_para(p: Vector3) -> void:
	if selecao.is_empty() or not _de_onde.has(String(selecao[0])):
		return
	var o0: Dictionary = objetos_escolhidos()[0]
	var base: Vector3 = _de_onde[String(o0.id)]
	var alvo := base + (p - _apertou_em)
	alvo = encaixar(Vector3(alvo.x, p.y, alvo.z), Catalogo.asset_de(o0), Catalogo.escala_de(o0).x, float(o0.get("giro", 0.0)), _jeito_encaixe())
	_arrasto = Vector3(alvo.x - base.x, p.y - base.y, alvo.z - base.z)
	for id in _de_onde:
		var no := editor.construtor.objeto_no(String(id))
		if no:
			no.position = (_de_onde[id] as Vector3) + _arrasto
			editor.construtor.folhas_lote.sujar(String(id))
	medida = "%s m" % _num(Vector2(_arrasto.x, _arrasto.z).length())
	_refazer_previa()


func _soltar() -> void:
	_pintando = 0
	if _arrastando and not _arrasto.is_zero_approx():
		var lugares := {}
		for id in _de_onde:
			lugares[id] = (_de_onde[id] as Vector3) + _arrasto
		editor.aplicar(EdicaoObjetos.por_em(editor.dados, lugares))
	cancelar()
	_refazer_previa()


# ------------------------------------------------------------------ fantasma (o que vai ser colocado)
func _montar_fantasma() -> void:
	_sem_fantasma()
	if asset_escolhido == "" or editor == null or editor.construtor == null:
		return
	var mod := BibliotecaAssets.modelo(asset_escolhido, false)
	if mod.is_empty():
		return
	_fantasma = Node3D.new()
	_fantasma.name = "Fantasma"
	for p in mod.pecas:
		var mi := MeshInstance3D.new()
		mi.mesh = p.malha
		mi.transform = p.xf
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = OlhoVisao.CAMADA_OBJETOS
		_fantasma.add_child(mi)
	add_child(_fantasma)
	_fantasma.visible = false
	_atualizar_fantasma()


func _sem_fantasma() -> void:
	if is_instance_valid(_fantasma):
		_fantasma.queue_free()
	_fantasma = null


func _atualizar_fantasma() -> void:
	if not is_instance_valid(_fantasma):
		_refazer_previa()
		return
	var o := {"asset": asset_escolhido, "pos": [_fantasma_pos.x, _fantasma_pos.y, _fantasma_pos.z],
		"giro": novo.giro, "escala": novo.escala}
	ConstrutorMapa.aplicar_lugar(_fantasma, o)
	_fantasma.visible = _fantasma_ok and ativa()
	# cores das partes direto no material (o fantasma não está em lote)
	var cores: Dictionary = novo.cores
	for mi in _fantasma.get_children():
		var m := (mi as MeshInstance3D).mesh
		for s in m.get_surface_count():
			var cor = cores.get(str(mini(s, Catalogo.MAX_PARTES - 1)))
			var v := Color.from_string(String(cor), Color.WHITE) if cor != null else Color(0, 0, 0, 0)
			(mi as MeshInstance3D).set_surface_override_material(s, _material_fantasma(m.surface_get_material(s), v))
	_refazer_previa()


var _mats_fantasma := {}


func _material_fantasma(base: Material, cor: Color) -> Material:
	var chave := "%d|%s" % [base.get_instance_id() if base else 0, cor.to_html()]
	if not _mats_fantasma.has(chave):
		var m := base.duplicate() as ShaderMaterial if base is ShaderMaterial else null
		if m == null:
			return base
		m.set_shader_parameter("cor_unica", cor)
		_mats_fantasma[chave] = m
	return _mats_fantasma[chave]


# ------------------------------------------------------------------ prévia (no mundo)
func _refazer_previa() -> void:
	if not _comecar_previa():
		if is_instance_valid(_fantasma):
			_fantasma.visible = false
		return
	_previa.transform = Transform3D.IDENTITY
	if asset_escolhido != "" and _fantasma_ok:
		var mod := BibliotecaAssets.modelo(asset_escolhido, false)
		if not mod.is_empty():
			_caixa_3d(_fantasma.transform, mod.caixa, COR_FANTASMA)
	for o in objetos_escolhidos():
		_caixa_obj(o, COR_SELECAO)
	if _mouse_em != "" and not _mouse_em in selecao and asset_escolhido == "":
		var om = Receita.resolver(editor.dados, ["objetos", _mouse_em])
		if typeof(om) == TYPE_DICTIONARY:
			_caixa_obj(om, COR_MOUSE)
	if selecao.size() == 1:
		var o: Dictionary = objetos_escolhidos()[0]
		var p := ConstrutorMapa._vec3(o.get("pos")) + _arrasto
		_rotular(Vector2(p.x, p.z), Catalogo.padrao().de(Catalogo.asset_de(o)).nome, p.y + Catalogo.tamanho(Catalogo.padrao().de(Catalogo.asset_de(o)), o).y + 0.2)
	_fechar_previa()


func _caixa_obj(o: Dictionary, cor: Color) -> void:
	var mod := BibliotecaAssets.modelo(Catalogo.asset_de(o), false)
	if mod.is_empty():
		return
	var no := Node3D.new()
	ConstrutorMapa.aplicar_lugar(no, o)
	var xf := no.transform
	no.free()
	if String(o.get("id", "")) in _de_onde:
		xf.origin += _arrasto
	_caixa_3d(xf, mod.caixa, cor)


## As 12 arestas da caixa (no espaço do objeto) levadas ao mundo.
func _caixa_3d(xf: Transform3D, c: AABB, cor: Color) -> void:
	var p: Array = []
	for i in 8:
		p.append(xf * c.get_endpoint(i))
	for par in [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]:
		var a: Vector3 = p[par[0]]
		var b: Vector3 = p[par[1]]
		_linha_y(Vector2(a.x, a.z), Vector2(b.x, b.z), a.y - 0.05, b.y - 0.05, cor)
