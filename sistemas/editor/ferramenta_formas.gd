class_name FerramentaFormas
extends FerramentaBase
## Modo Formas (espaço Modelar, Etapa 8B): cria primitivas no chão, escolhe formas e peças e mexe nelas
## com o gizmo (G mover, R girar, F escalar). Tab entra e sai das peças da forma escolhida.
## A forma inteira se mexe ao vivo (não reassa); a peça arrastada aparece em linhas e a forma só é
## refeita quando o mouse solta (assar custa). Pede tudo ao EdicaoFormas (núcleo).

const COR_FORMA := Color(1.0, 0.78, 0.25, 0.95)
const COR_PECA := Color(0.5, 0.85, 1.0, 0.95)
const COR_SUBTRAIR := Color(1.0, 0.35, 0.3, 0.8)
const COR_MOUSE := Color(1.0, 1.0, 1.0, 0.5)
const PASSO_CHAO := 0.25  ## encaixe do ponto de criar (Alt: livre)
## Tamanho de partida de cada tipo (o resto é o padrão de Formas.PADRAO).
const ALTURA_DO_TIPO := {"caixa": 1.0, "cilindro": 1.0, "cone": 1.0, "prisma": 1.0, "esfera": 1.0}

signal escolha_mudou

var forma_id := ""  ## forma escolhida
var pecas_sel: Array = []  ## peças escolhidas (da lista de fora da forma)
var editando_pecas := false  ## Tab: clique escolhe peça dentro da forma
var tipo_novo := ""  ## "" = escolher; senão, o clique cria esta primitiva
var op_nova := "somar"
var gizmo: Gizmo3D

var _mouse_forma := ""
var _mouse_peca := ""
var _arrasto := {}  ## resultado do gizmo enquanto arrasta
var _antes: Dictionary = {}  ## cópia do que se arrasta (forma ou peça), para aplicar o arrasto
var _arrastos := 0


func modos() -> Array:
	return ["formas"]


func dica() -> String:
	if tipo_novo != "":
		return "Clique: cria %s · Alt: sem encaixe · Esc: para" % tipo_novo
	if editando_pecas:
		return "Clique: peça · Shift soma · G/R/F: mover, girar, escalar · Tab: forma inteira · Delete apaga"
	return "Clique: forma · Tab: peças · G/R/F: mover, girar, escalar · Ctrl+D duplica · Delete apaga"


func cancelar() -> void:
	if not _arrasto.is_empty():
		_arrasto = {}
		gizmo.soltar()


func _ready() -> void:
	super._ready()
	gizmo = Gizmo3D.new()
	gizmo.name = "Gizmo"
	add_child(gizmo)


# ------------------------------------------------------------------ pedidos (painel e teclas)
func escolher_tipo(tipo: String) -> void:
	tipo_novo = tipo
	_refazer_previa()


func escolher_forma(id: String) -> void:
	forma_id = id
	pecas_sel = []
	if id == "":
		editando_pecas = false
	escolha_mudou.emit()
	_refazer_previa()


func escolher_pecas(ids: Array, somar := false) -> void:
	if somar:
		for i in ids:
			if i in pecas_sel:
				pecas_sel.erase(i)
			else:
				pecas_sel.append(i)
	else:
		pecas_sel = ids.duplicate()
	if not pecas_sel.is_empty():
		editando_pecas = true
	escolha_mudou.emit()
	_refazer_previa()


func trocar_edicao() -> void:
	if forma_id == "":
		return
	editando_pecas = not editando_pecas
	if not editando_pecas:
		pecas_sel = []
	escolha_mudou.emit()
	_refazer_previa()


func forma() -> Dictionary:
	return EdicaoFormas.forma(editor.dados, forma_id) if forma_id != "" else {}


## A peça escolhida (a primeira) ou {}.
func peca() -> Dictionary:
	var f := forma()
	if f.is_empty() or pecas_sel.is_empty():
		return {}
	var c := Formas.achar(f.get("pecas", []), String(pecas_sel[0]))
	if c.is_empty():
		return {}
	var p = Receita.resolver(editor.dados, Formas.caminho(forma_id, c))
	return p if typeof(p) == TYPE_DICTIONARY else {}


## Cria a primitiva no ponto (mundo): forma nova, ou peça nova da forma em edição.
func criar_em(p: Vector3, tipo := "") -> String:
	var t := tipo if tipo != "" else tipo_novo
	if t == "":
		return ""
	var h := float(ALTURA_DO_TIPO.get(t, 1.0))
	if editando_pecas and not forma().is_empty():
		var local := Formas.xf_da_forma(forma()).affine_inverse() * p
		var opc := {"pos": EdicaoFormas._vec(local + Vector3(0, h * 0.5, 0))}
		if op_nova != "somar":
			opc["op"] = op_nova
		var r := EdicaoFormas.por_peca(editor.dados, forma_id, t, opc)
		if editor.aplicar(r):
			escolher_pecas(r.novos)
			return String(r.novos[0])
		return ""
	var r2 := EdicaoFormas.criar(editor.dados, t, p, {"peca": {"pos": [0, h * 0.5, 0]}, "nome": t.capitalize()})
	if editor.aplicar(r2):
		escolher_forma(String(r2.novos[0]))
		return String(r2.novos[0])
	return ""


func apagar() -> void:
	if forma_id == "":
		return
	if editando_pecas and not pecas_sel.is_empty():
		var r := EdicaoFormas.apagar_pecas(editor.dados, forma_id, pecas_sel)
		if editor.aplicar(r):
			pecas_sel = []
			if forma().is_empty():
				escolher_forma("")
	else:
		if editor.aplicar(Grupos.apagar(editor.dados, [forma_id])):
			escolher_forma("")
	escolha_mudou.emit()


func duplicar() -> void:
	if forma_id == "":
		return
	if editando_pecas and not pecas_sel.is_empty():
		var r := EdicaoFormas.duplicar_pecas(editor.dados, forma_id, pecas_sel, Vector3(0.5, 0, 0.5))
		if editor.aplicar(r):
			escolher_pecas(r.novos)
	else:
		var r2 := Grupos.duplicar(editor.dados, [forma_id], Vector3(1, 0, 1))
		if editor.aplicar(r2):
			escolher_forma(String(r2.novos[0]))


func agrupar() -> void:
	if editando_pecas and pecas_sel.size() >= 2:
		var r := EdicaoFormas.agrupar(editor.dados, forma_id, pecas_sel)
		if editor.aplicar(r):
			escolher_pecas(r.novos)


## Muda campos da peça escolhida (painel).
func mudar_peca(campos: Dictionary, junta := "") -> void:
	if forma_id != "" and not pecas_sel.is_empty():
		editor.aplicar(EdicaoFormas.mudar_peca(editor.dados, forma_id, String(pecas_sel[0]), campos, junta))


func mudar_forma(campos: Dictionary, junta := "") -> void:
	if forma_id != "":
		editor.aplicar(EdicaoFormas.mudar_forma(editor.dados, forma_id, campos, junta))


## Guarda a forma escolhida como asset do mestre (catálogo); {id, tris, avisos} ou {erro}.
func salvar_como_asset(categoria := "diversos") -> Dictionary:
	var f := forma()
	if f.is_empty():
		return {"erro": "Escolha uma forma"}
	var mi := editor.construtor.formas_m.no(forma_id)
	var m: ArrayMesh = mi.mesh as ArrayMesh if mi else null
	return SalvarForma.salvar(f, m, editor.construtor.materiais_mapa(), {"categoria": categoria})


# ------------------------------------------------------------------ escolher pelo mouse
## {forma, peca, t} do que o raio acerta primeiro (peça só da forma em edição); {} se nada.
func alvo_em(tela: Vector2) -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return {}
	var o := cam.project_ray_origin(tela)
	var d := cam.project_ray_normal(tela)
	var escondidas := Grupos.escondidas(editor.dados)
	var melhor := {}
	var t_min := INF
	for f in editor.dados.get("formas", []):
		var fid := String(f.get("id", ""))
		if escondidas.has(fid):
			continue
		var inv := Formas.xf_da_forma(f).affine_inverse()
		var ol := inv * o
		var dl := inv.basis * d
		var dentro := editando_pecas and fid == forma_id
		var lista: Array = Formas.visiveis(f.get("pecas", [])) if dentro else [{"tipo": "grupo", "pecas": f.get("pecas", [])}]
		for p in lista:
			var cx := Formas.caixa_da_peca(p) if dentro else Formas.caixa(f.get("pecas", []))
			var hit = cx.intersects_ray(ol, dl)
			if hit == null:
				continue
			var t := (Formas.xf_da_forma(f) * (hit as Vector3)).distance_to(o)
			# peça de subtrair só se nada de somar está na frente
			if dentro and Formas.op(p) != "somar":
				t += 0.001
			if t < t_min:
				t_min = t
				melhor = {"forma": fid, "peca": String(p.get("id", "")) if dentro else "", "t": t,
					"ponto": o + d * t}
	return melhor


## Ponto do chão (terreno ou plano 0) ou topo de forma debaixo do mouse; INF se nada.
func ponto_chao(tela: Vector2) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return Vector3.INF
	var o := cam.project_ray_origin(tela)
	var d := cam.project_ray_normal(tela)
	var melhor := Vector3.INF
	var bl := editor.bloqueios()
	if bl.terreno != null:
		var hit = bl.terreno.raio(o, d)
		if hit != null:
			melhor = hit
	if melhor == Vector3.INF and d.y < -1e-4:
		melhor = o + d * (-o.y / d.y)
	var a := alvo_em(tela)
	if not a.is_empty() and (melhor == Vector3.INF or float(a.t) < melhor.distance_to(o)):
		melhor = a.ponto
	return melhor


func _encaixar(p: Vector3, livre: bool) -> Vector3:
	if livre:
		return p
	return Vector3(snappedf(p.x, PASSO_CHAO), p.y, snappedf(p.z, PASSO_CHAO))


# ------------------------------------------------------------------ gizmo
## Onde o gizmo fica: a peça escolhida (no mundo) ou a forma; null se nada escolhido.
func xf_alvo() -> Variant:
	var f := forma()
	if f.is_empty():
		return null
	var xf := Formas.xf_da_forma(f)
	if editando_pecas:
		var p := peca()
		if p.is_empty():
			return null
		return xf * _xf_na_forma(f, String(p.id))
	return xf


## Transformação da peça no espaço da forma (somando a dos grupos de fora dela).
func _xf_na_forma(f: Dictionary, pid: String) -> Transform3D:
	var c := Formas.achar(f.get("pecas", []), pid)
	var xf := Transform3D.IDENTITY
	for i in c.size():
		var p = Receita.resolver(editor.dados, Formas.caminho(String(f.id), c.slice(0, i + 1)))
		xf = xf * Formas.xf_da_peca(p)
	return xf


func modo_gizmo(m: String) -> void:
	gizmo.modo = m
	_refazer_previa()


func _comecar_arrasto(eixo: String, tela: Vector2) -> void:
	var cam := get_viewport().get_camera_3d()
	gizmo.comecar(eixo, tela, cam)
	_antes = {"forma": forma().duplicate(true), "peca": peca().duplicate(true)}
	_arrasto = {}
	_arrastos += 1


func _mover_arrasto(tela: Vector2, livre: bool) -> void:
	_arrasto = gizmo.arrasto(tela, get_viewport().get_camera_3d(), livre)
	if not editando_pecas:
		_aplicar_arrasto(Historico.ACUMULA + "forma%d" % _arrastos)  # forma: ao vivo, não reassa
	_refazer_previa()


func _soltar_arrasto() -> void:
	if editando_pecas and not _arrasto.is_empty():
		_aplicar_arrasto("")
	_arrasto = {}
	gizmo.soltar()
	_refazer_previa()


## A transformação nova do que se arrasta (no espaço de quem a contém) a partir do resultado do gizmo.
func _novo_xf(velho: Transform3D, pai: Transform3D) -> Transform3D:
	var mundo := pai * velho
	if _arrasto.has("delta"):
		mundo.origin += _arrasto.delta
	elif _arrasto.has("angulo"):
		var r := Basis(_arrasto.eixo as Vector3, deg_to_rad(float(_arrasto.angulo)))
		mundo.basis = r * mundo.basis
	elif _arrasto.has("fator"):
		mundo.basis = mundo.basis.scaled_local(_arrasto.fator as Vector3)
	return pai.affine_inverse() * mundo


func _aplicar_arrasto(junta: String) -> void:
	var f: Dictionary = _antes.get("forma", {})
	if f.is_empty() or _arrasto.is_empty():
		return
	if editando_pecas:
		var p: Dictionary = _antes.get("peca", {})
		if p.is_empty():
			return
		var pai := Formas.xf_da_forma(f) * _xf_na_forma(f, String(p.id)) * Formas.xf_da_peca(p).affine_inverse()
		var novo := _novo_xf(Formas.xf_da_peca(p), pai)
		mudar_peca(_campos_xf(novo), junta)
	else:
		var novo2 := _novo_xf(Formas.xf_da_forma(f), Transform3D.IDENTITY)
		mudar_forma(_campos_xf(novo2), junta)


## pos, giro (graus) e escala da transformação (null tira o campo padrão).
static func _campos_xf(xf: Transform3D) -> Dictionary:
	var esc := xf.basis.get_scale()
	var giro := xf.basis.orthonormalized().get_euler() * (180.0 / PI)
	return {"pos": EdicaoFormas._vec(xf.origin),
		"giro": se(not giro.is_zero_approx(), EdicaoFormas._vec(giro)),
		"escala": se(not esc.is_equal_approx(Vector3.ONE), EdicaoFormas._vec(esc))}


## v se c, senão null (campo que volta ao padrão sai da receita).
static func se(c: bool, v: Variant) -> Variant:
	if c:
		return v
	return null


# ------------------------------------------------------------------ entrada
func _unhandled_input(e: InputEvent) -> void:
	if not ativa() or editor.historico == null:
		return
	var cam := get_viewport().get_camera_3d()
	if e is InputEventMouseMotion:
		mouse_tela = (e as InputEventMouseMotion).position
		if gizmo.eixo_ativo != "":
			_mover_arrasto(mouse_tela, (e as InputEventMouseMotion).shift_pressed)
			return
		var a := alvo_em(mouse_tela)
		_mouse_forma = String(a.get("forma", ""))
		_mouse_peca = String(a.get("peca", ""))
		gizmo.eixo_mouse = gizmo.eixo_em(mouse_tela, cam) if gizmo.visible else ""
		_refazer_previa()
	elif e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		mouse_tela = b.position
		if b.button_index != MOUSE_BUTTON_LEFT:
			_clique_direito(b)
			return
		get_viewport().set_input_as_handled()
		if not b.pressed:
			if gizmo.eixo_ativo != "":
				_soltar_arrasto()
			return
		get_viewport().gui_release_focus()
		var eixo := gizmo.eixo_em(b.position, cam) if gizmo.visible else ""
		if eixo != "" and tipo_novo == "":
			_comecar_arrasto(eixo, b.position)
			return
		if tipo_novo != "":
			var p := ponto_chao(b.position)
			if p != Vector3.INF:
				criar_em(_encaixar(p, b.alt_pressed))
			return
		var a := alvo_em(b.position)
		if a.is_empty():
			if editando_pecas:
				escolher_pecas([])
			else:
				escolher_forma("")
		elif editando_pecas and String(a.forma) == forma_id:
			escolher_pecas([a.peca], b.shift_pressed)
		else:
			editando_pecas = false
			escolher_forma(String(a.forma))
	elif e is InputEventKey and e.pressed and not e.echo:
		var k := e as InputEventKey
		var feito := true
		if k.ctrl_pressed or k.meta_pressed:
			match k.physical_keycode:
				KEY_D:
					duplicar()
				KEY_G:
					agrupar()
				_:
					feito = false
		else:
			match k.physical_keycode:
				KEY_DELETE, KEY_BACKSPACE:
					apagar()
				KEY_TAB:
					trocar_edicao()
				KEY_G:
					modo_gizmo("mover")
				KEY_R:
					modo_gizmo("girar")
				KEY_F:
					modo_gizmo("escalar")
				KEY_H:
					if editando_pecas and not peca().is_empty():
						mudar_peca({"oculto": se(not peca().get("oculto", false), true)})
				KEY_ESCAPE:
					if tipo_novo != "":
						escolher_tipo("")
					elif editando_pecas:
						trocar_edicao()
					elif forma_id != "":
						escolher_forma("")
					else:
						feito = false
				_:
					feito = false
		if feito:
			get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ prévia
func _refazer_previa() -> void:
	if not _comecar_previa():
		if gizmo:
			gizmo.mostrar(Transform3D.IDENTITY, null, false)
		return
	_previa.transform = Transform3D.IDENTITY
	if forma_id != "" and forma().is_empty():
		forma_id = ""
		pecas_sel = []
	var f := forma()
	if _mouse_forma != "" and _mouse_forma != forma_id and tipo_novo == "":
		var fm := EdicaoFormas.forma(editor.dados, _mouse_forma)
		if not fm.is_empty():
			_caixa3(Formas.xf_da_forma(fm), Formas.caixa(fm.get("pecas", [])), COR_MOUSE)
	if not f.is_empty():
		var xf := Formas.xf_da_forma(f)
		if not editando_pecas:
			_caixa3(xf, Formas.caixa(f.get("pecas", [])), COR_FORMA)
		else:
			for p in f.get("pecas", []):
				var sel := String(p.get("id", "")) in pecas_sel
				var cor := COR_SUBTRAIR if Formas.op(p) != "somar" else (COR_PECA if sel else COR_MOUSE)
				if sel or Formas.op(p) != "somar" or String(p.get("id", "")) == _mouse_peca:
					var cx := Formas.caixa_da_peca(p)
					if sel and not _arrasto.is_empty() and String(p.id) == String(_antes.get("peca", {}).get("id", "")):
						# a peça arrastada: caixa dela na posição nova (a forma só reassa ao soltar)
						var pai := xf * _xf_na_forma(f, String(p.id)) * Formas.xf_da_peca(p).affine_inverse()
						var novo := _novo_xf(Formas.xf_da_peca(p), pai)
						var local := Formas._caixa_local_peca(p)
						_caixa3(pai * novo, local, COR_PECA)
						continue
					_caixa3(xf, cx, cor)
		var alvo_xf = xf_alvo()
		if alvo_xf != null and tipo_novo == "":
			gizmo.mostrar(alvo_xf as Transform3D, get_viewport().get_camera_3d())
		else:
			gizmo.mostrar(Transform3D.IDENTITY, null, false)
		_rotular(Vector2(xf.origin.x, xf.origin.z), String(f.get("nome", "Forma")), xf.origin.y + Formas.caixa(f.get("pecas", [])).end.y + 0.3)
	else:
		gizmo.mostrar(Transform3D.IDENTITY, null, false)
	if tipo_novo != "":
		var p := ponto_chao(mouse_tela)
		if p != Vector3.INF:
			p = _encaixar(p, Input.is_key_pressed(KEY_ALT))
			var h := float(ALTURA_DO_TIPO.get(tipo_novo, 1.0))
			_caixa3(Transform3D(Basis.IDENTITY, p), AABB(Vector3(-0.5, 0, -0.5), Vector3(1, h, 1)), Color(0.45, 1.0, 0.55, 0.9))
	_fechar_previa()


## As 12 arestas da caixa (no espaço de xf), no mundo.
func _caixa3(xf: Transform3D, c: AABB, cor: Color) -> void:
	if c.size == Vector3.ZERO:
		return
	var p: Array = []
	for i in 8:
		p.append(xf * c.get_endpoint(i))
	_tem_linha = true
	for par in [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]:
		_linhas.surface_set_color(cor)
		_linhas.surface_add_vertex(p[par[0]])
		_linhas.surface_set_color(cor)
		_linhas.surface_add_vertex(p[par[1]])
