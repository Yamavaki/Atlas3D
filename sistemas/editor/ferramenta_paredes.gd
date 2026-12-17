class_name FerramentaParedes
extends Node3D
## Ferramenta de paredes: transforma mouse e teclado em pedidos para EdicaoParedes.
## Entrada: cliques e teclas. Saída: lotes aplicados pelo EditorCena + prévia na tela.
## Não tem regra de parede: só escolhe o ponto (Encaixe), pede a edição e desenha a prévia.
##
##   Parede (P): clique, clique, clique... cada clique fecha uma parede. Clicar num canto que já existe
##               termina a linha. Esc ou clique direito (sem arrastar) também.
##   Sala (R):   aperte num canto e solte no canto oposto.
##   Mover (V):  arraste um canto; clique numa parede para escolhê-la (o painel muda a espessura).
##               Delete apaga a parede escolhida ou a que está debaixo do mouse.
##   Apagar (X): clique na parede.
##   Shift: ângulo de 15 em 15°.   Alt: sem encaixe.

signal mudou_estado  ## modo, dica ou medida mudaram (o painel se atualiza)

const MODOS := ["parede", "sala", "mover", "apagar"]
const CORES := {
	"no": Color(0.35, 1.0, 0.45), "trecho": Color(1.0, 0.85, 0.25), "grade": Color(1, 1, 1),
	"angulo": Color(0.45, 0.8, 1.0), "livre": Color(0.7, 0.7, 0.7), "apagar": Color(1.0, 0.3, 0.25),
}

@export var editor: EditorCena
@export var camera: CameraMesa

var modo := "parede"
var espessura_m := 0.2
var na_grade := true
var subdiv := 1  ## 1 = casa inteira, 2 = meia casa, 4 = quarto de casa
var material_a := "parede"
var material_b := "parede"
var medida := ""  ## texto da medida atual (comprimento ou tamanho da sala)
var selecionado := ""  ## parede escolhida no modo Mover (o painel muda a espessura dela)

var _inicio: Variant = null  ## onde a parede (ou a sala) começou
var _cursor := {}  ## resultado do Encaixe no mouse
var _sob := {}  ## nó ou parede debaixo do mouse (mover / apagar)
var _arrasto := ""  ## id do nó sendo arrastado
var _arrasto_de := Vector2.ZERO
var _arrasto_vivo := Vector2.ZERO
var _direito_em := Vector2.ZERO
var _mouse := Vector2.ZERO

var _previa: Node3D
var _linhas: ImmediateMesh
var _rotulo: Label3D


func _ready() -> void:
	_previa = Node3D.new()
	_previa.name = "Previa"
	add_child(_previa)
	_linhas = ImmediateMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _linhas
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.no_depth_test = true
	m.render_priority = 10
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m
	_previa.add_child(mi)
	_rotulo = Label3D.new()
	_rotulo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_rotulo.no_depth_test = true
	_rotulo.fixed_size = true
	_rotulo.pixel_size = 0.0012
	_rotulo.font_size = 28
	_rotulo.outline_size = 10
	_rotulo.render_priority = 11
	_rotulo.outline_render_priority = 10
	_previa.add_child(_rotulo)
	if editor:
		editor.mudou.connect(_refazer_previa)


func trocar_modo(novo: String) -> void:
	if novo in MODOS and novo != modo:
		modo = novo
		cancelar()


func cancelar() -> void:
	_inicio = null
	selecionado = ""
	_soltar_arrasto(false)
	_refazer_previa()


func dica() -> String:
	match modo:
		"parede":
			return "Clique para começar a parede" if _inicio == null else "Clique no fim da parede (Esc termina)"
		"sala":
			return "Aperte num canto e solte no canto oposto"
		"mover":
			if selecionado != "":
				return "Parede escolhida: mude a espessura no painel, Delete apaga, Esc solta"
			return "Arraste um canto ou clique numa parede para escolher"
		"apagar":
			return "Clique na parede para apagar"
	return ""


# ------------------------------------------------------------------ entrada
func _unhandled_input(e: InputEvent) -> void:
	if editor == null or editor.historico == null:
		return
	if e is InputEventMouseMotion:
		_mouse = e.position
		_ao_mover()
	elif e is InputEventMouseButton:
		_mouse = e.position
		if e.pressed:
			get_viewport().gui_release_focus()  # clicou no mapa: o teclado volta para as ferramentas
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_ao_apertar()
			else:
				_ao_soltar()
			get_viewport().set_input_as_handled()
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			if e.pressed:
				_direito_em = e.position
			elif e.position.distance_to(_direito_em) < 6.0:
				cancelar()
	elif e is InputEventKey and e.pressed and not e.echo and not (e.ctrl_pressed or e.meta_pressed):
		var usou := true
		match e.physical_keycode:
			KEY_P: trocar_modo("parede")
			KEY_R: trocar_modo("sala")
			KEY_V: trocar_modo("mover")
			KEY_X: trocar_modo("apagar")
			KEY_ESCAPE: cancelar()
			KEY_DELETE, KEY_BACKSPACE: _apagar_sob_mouse()
			_: usou = false
		if usou:
			mudou_estado.emit()
			get_viewport().set_input_as_handled()
		if e.physical_keycode in [KEY_SHIFT, KEY_ALT]:
			_ao_mover()


func _ao_mover() -> void:
	var p = _ponto_local(_mouse)
	if p == null:
		return
	var A := _andar()
	var raio := _raio()
	_sob = {}
	match modo:
		"parede":
			_cursor = _encaixar(p, _inicio)
		"sala":
			_cursor = _encaixar(p, null)
		"mover":
			if _arrasto != "":
				_cursor = _encaixar(p, null, _arrasto)
				_mover_ao_vivo(_cursor.p)
			else:
				_cursor = {}
				_sob = EdicaoParedes.no_perto(A, p, raio)
				if _sob.is_empty():
					var t := EdicaoParedes.trecho_perto(A, p, raio)
					if not t.is_empty():
						_sob = {"trecho": t.id}
		"apagar":
			_cursor = {}
			var t := EdicaoParedes.trecho_perto(A, p, raio)
			if not t.is_empty():
				_sob = {"trecho": t.id}
	_refazer_previa()


func _ao_apertar() -> void:
	match modo:
		"parede":
			if _cursor.is_empty():
				return
			var p: Vector2 = _cursor.p
			if _inicio == null:
				_inicio = p
			else:
				var fecha: bool = _cursor.tipo == "no"
				var r := EdicaoParedes.desenhar(editor.dados, editor.andar, _inicio, p, _opcoes())
				editor.aplicar(r)
				if fecha:
					_inicio = null
				else:
					_inicio = p
		"sala":
			if not _cursor.is_empty():
				_inicio = _cursor.p
		"mover":
			if _sob.has("p") and _sob.has("id"):
				_arrasto = _sob.id
				_arrasto_de = _sob.p
				_arrasto_vivo = _sob.p
			else:
				selecionado = String(_sob.get("trecho", ""))
		"apagar":
			_apagar_sob_mouse()
	_ao_mover()
	mudou_estado.emit()


func _ao_soltar() -> void:
	match modo:
		"sala":
			if _inicio != null and not _cursor.is_empty():
				editor.aplicar(EdicaoParedes.sala(editor.dados, editor.andar, _inicio, _cursor.p, _opcoes()))
			_inicio = null
		"mover":
			_soltar_arrasto(true)
	_ao_mover()
	mudou_estado.emit()


func _apagar_sob_mouse() -> void:
	var alvo := String(_sob.get("trecho", ""))
	if alvo == "" and modo == "mover":
		alvo = selecionado
	if alvo != "":
		editor.aplicar(EdicaoParedes.apagar(editor.dados, editor.andar, alvo))
		_sob = {}
		if alvo == selecionado:
			selecionado = ""


## Espessura da parede escolhida, ou -1 se nenhuma.
func espessura_selecionada() -> float:
	for t in _andar().get("trechos", []):
		if String(t.id) == selecionado:
			return float(t.get("espessura_m", EdicaoParedes.PADRAO.espessura_m))
	return -1.0


## Muda a espessura: da parede escolhida (vira um passo do histórico) e das próximas.
func mudar_espessura(x: float) -> void:
	espessura_m = x
	if selecionado != "" and espessura_selecionada() >= 0.0 and not is_equal_approx(espessura_selecionada(), x):
		var r := EdicaoParedes.mudar_trecho(editor.dados, editor.andar, selecionado, {"espessura_m": snappedf(x, 0.001)})
		r["junta"] = "espessura:" + selecionado
		editor.aplicar(r)


# ------------------------------------------------------------------ arrastar canto
## Durante o arrasto o nó anda direto na receita (sem histórico) só para ver; ao soltar ele volta
## e a mudança entra como um passo só, pelo EdicaoParedes (que também acerta os cômodos).
func _mover_ao_vivo(p: Vector2) -> void:
	if _arrasto == "" or p.distance_to(_arrasto_vivo) < 1e-4:
		return
	_por_no(_arrasto, p)
	_arrasto_vivo = p


func _soltar_arrasto(aplicar: bool) -> void:
	if _arrasto == "":
		return
	var id := _arrasto
	var fim := _arrasto_vivo
	_arrasto = ""
	_por_no(id, _arrasto_de)
	if aplicar and fim.distance_to(_arrasto_de) > 1e-4:
		editor.aplicar(EdicaoParedes.mover_no(editor.dados, editor.andar, id, fim))


func _por_no(id: String, p: Vector2) -> void:
	var op := Operacoes.muda(editor.dados, editor.andar + ["nos", id], {"p": [p.x, p.y]})
	if not op.is_empty() and Operacoes.aplicar(editor.dados, op, 1):
		editor.construtor.atualizar({"ops": [op]})


# ------------------------------------------------------------------ pontos
func _opcoes() -> Dictionary:
	return {"espessura_m": espessura_m, "material_a": material_a, "material_b": material_b}


func _andar() -> Dictionary:
	if editor.andar.is_empty():
		return {}
	var a = Receita.resolver(editor.dados, editor.andar)
	if typeof(a) == TYPE_DICTIONARY:
		return a
	return {}


func _construcao() -> Dictionary:
	if editor.andar.size() < 2:
		return {}
	var c = Receita.resolver(editor.dados, editor.andar.slice(0, 2))
	if typeof(c) == TYPE_DICTIONARY:
		return c
	return {}


## Do espaço da construção para o mundo (a construção pode estar deslocada e girada).
func _xf() -> Transform3D:
	var c := _construcao()
	var pos: Array = c.get("pos", [0, 0, 0])
	var cota := float(_andar().get("cota_m", 0.0))
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(c.get("giro", 0)))), Vector3(float(pos[0]), float(pos[1]), float(pos[2]))) * Transform3D(Basis(), Vector3(0, cota, 0))


func _ponto_local(tela: Vector2) -> Variant:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return null
	var xf := _xf()
	var o := cam.project_ray_origin(tela)
	var d := cam.project_ray_normal(tela)
	var y := xf.origin.y
	if absf(d.y) < 1e-6:
		return null
	var t := (y - o.y) / d.y
	if t < 0.0:
		return null
	var l := xf.affine_inverse() * (o + d * t)
	return Vector2(l.x, l.z)


func _raio() -> float:
	return clampf((camera.distancia if camera else 16.0) * 0.025, 0.15, 1.2)


func _encaixar(p: Vector2, de: Variant, ignorar := "") -> Dictionary:
	var g := editor.grade
	var c := _construcao()
	if not c.is_empty():
		var pos: Array = c.get("pos", [0, 0, 0])
		g.origem -= Vector2(float(pos[0]), float(pos[2]))  # grade do mundo vista da construção
	return Encaixe.calcular(p, _andar(), g, {
		"raio": _raio(),
		"na_grade": na_grade and not Input.is_key_pressed(KEY_ALT),
		"subdiv": subdiv,
		"de": de,
		"angulo": Input.is_key_pressed(KEY_SHIFT),
		"ignorar_no": ignorar,
	})


# ------------------------------------------------------------------ prévia
func _refazer_previa() -> void:
	if _linhas == null or editor == null or editor.historico == null:
		return
	_previa.transform = _xf()
	_linhas.clear_surfaces()
	_rotulo.visible = false
	medida = ""
	var lado := editor.grade.lado_m
	var h := espessura_m * 0.5
	var tem := false
	_linhas.surface_begin(Mesh.PRIMITIVE_LINES)
	if not _cursor.is_empty():
		var c: Vector2 = _cursor.p
		_circulo(c, 0.12, CORES.get(_cursor.tipo, Color.WHITE))
		tem = true
		if _inicio != null and modo == "parede":
			var a: Vector2 = _inicio
			var v := c - a
			if v.length() > 1e-3:
				var n := Vector2(-v.y, v.x).normalized() * h
				_contorno(PackedVector2Array([a + n, c + n, c - n, a - n]), Color(1, 1, 1, 0.9))
				_linha(a, c, Color(1, 1, 1, 0.35))
				medida = "%s m  ·  %s casas" % [_num(v.length()), _num(v.length() / lado)]
				_rotular((a + c) * 0.5, medida)
		elif _inicio != null and modo == "sala":
			var a: Vector2 = _inicio
			_contorno(PackedVector2Array([a, Vector2(c.x, a.y), c, Vector2(a.x, c.y)]), Color(1, 1, 1, 0.9))
			var w := absf(c.x - a.x)
			var z := absf(c.y - a.y)
			medida = "%s × %s m  ·  %s × %s casas" % [_num(w), _num(z), _num(w / lado), _num(z / lado)]
			_rotular((a + c) * 0.5, medida)
	var marcar: Array = []
	if _sob.has("trecho"):
		marcar.append([_sob.trecho, CORES.apagar if modo == "apagar" else CORES.trecho])
	if selecionado != "":
		marcar.append([selecionado, CORES.angulo])
	for par in marcar:
		var A := _andar()
		var nos := Planta.pontos(A)
		for t in A.get("trechos", []):
			if String(t.id) == par[0]:
				var p0: Vector2 = nos[String(t.de)]
				var p1: Vector2 = nos[String(t.para)]
				var v := (p1 - p0).normalized()
				var n := Vector2(-v.y, v.x) * float(t.get("espessura_m", 0.2)) * 0.5
				var cor: Color = par[1]
				_contorno(PackedVector2Array([p0 + n, p1 + n, p1 - n, p0 - n]), cor)
				tem = true
	if _sob.has("p"):
		_circulo(_sob.p, 0.2, CORES.no)
		tem = true
	if not tem:
		_linha(Vector2.ZERO, Vector2.ZERO, Color(0, 0, 0, 0))  # superfície não pode ficar vazia
	_linhas.surface_end()
	mudou_estado.emit()


func _linha(a: Vector2, b: Vector2, cor: Color) -> void:
	_linhas.surface_set_color(cor)
	_linhas.surface_add_vertex(Vector3(a.x, 0.03, a.y))
	_linhas.surface_set_color(cor)
	_linhas.surface_add_vertex(Vector3(b.x, 0.03, b.y))


func _contorno(P: PackedVector2Array, cor: Color) -> void:
	for i in P.size():
		_linha(P[i], P[(i + 1) % P.size()], cor)


func _circulo(c: Vector2, r: float, cor: Color) -> void:
	var n := 16
	for i in n:
		_linha(c + Vector2.from_angle(TAU * i / n) * r, c + Vector2.from_angle(TAU * (i + 1) / n) * r, cor)


func _rotular(p: Vector2, texto: String) -> void:
	_rotulo.visible = true
	_rotulo.text = texto
	_rotulo.position = Vector3(p.x, 0.4, p.y)


static func _num(x: float) -> String:
	var s := "%.2f" % x
	s = s.rstrip("0").rstrip(".")
	return s.replace(".", ",")
