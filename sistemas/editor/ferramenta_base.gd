class_name FerramentaBase
extends Node3D
## O que toda ferramenta do modo de construção tem: ponto do mouse no chão do andar, raio de pegar,
## prévia em linhas e rótulo. Cada ferramenta só age nos seus modos (EditorCena.modo).
## Entrada: mouse e o editor. Saída: prévia na tela; os pedidos vão para o EditorCena.

const CORES := {
	"no": Color(0.35, 1.0, 0.45), "trecho": Color(1.0, 0.85, 0.25), "grade": Color(1, 1, 1),
	"angulo": Color(0.45, 0.8, 1.0), "livre": Color(0.7, 0.7, 0.7), "apagar": Color(1.0, 0.3, 0.25),
	"ok": Color(0.35, 1.0, 0.45), "nao": Color(1.0, 0.3, 0.25),
}

@export var editor: EditorCena
@export var camera: CameraMesa

var medida := ""  ## texto da medida atual, para o painel

var _previa: Node3D
var _linhas: ImmediateMesh
var _rotulo: Label3D
var mouse_tela := Vector2.ZERO  ## última posição do mouse na tela
var _direito_em := Vector2.ZERO
var _tem_linha := false


## Os modos desta ferramenta (ver EditorCena.MODOS).
func modos() -> Array:
	return []


func ativa() -> bool:
	return editor != null and editor.modo in modos()


func dica() -> String:
	return ""


func cancelar() -> void:
	pass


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
		editor.ferramentas.append(self)
		editor.mudou.connect(_refazer_previa)
		editor.modo_mudou.connect(_ao_trocar_modo)
		editor.cancelar.connect(_ao_cancelar)


func _ao_trocar_modo(_m: String) -> void:
	cancelar()
	_refazer_previa()


func _ao_cancelar() -> void:
	if ativa():
		cancelar()
		_refazer_previa()


## Espera a conta que esta ferramenta tenha noutro núcleo (antes de o editor trocar dados que ela lê).
func esperar_contas() -> void:
	pass


## Cada ferramenta desenha a sua prévia aqui, entre _comecar_previa e _fechar_previa.
func _refazer_previa() -> void:
	pass


func _comecar_previa() -> bool:
	if _linhas == null or editor == null or editor.historico == null:
		return false
	_previa.transform = _xf()
	_linhas.clear_surfaces()
	_rotulo.visible = false
	medida = ""
	_tem_linha = false
	if not ativa():
		return false
	_linhas.surface_begin(Mesh.PRIMITIVE_LINES)
	return true


func _fechar_previa() -> void:
	if not _tem_linha:
		_linha(Vector2.ZERO, Vector2.ZERO, Color(0, 0, 0, 0))  # superfície não pode ficar vazia
	_linhas.surface_end()
	editor.ferramenta_mudou.emit()


# ------------------------------------------------------------------ pontos
func _andar() -> Dictionary:
	if editor == null or editor.andar.is_empty():
		return {}
	var a = Receita.resolver(editor.dados, editor.andar)
	if typeof(a) == TYPE_DICTIONARY:
		return a
	return {}


func _construcao() -> Dictionary:
	if editor == null or editor.andar.size() < 2:
		return {}
	var c = Receita.resolver(editor.dados, editor.andar.slice(0, 2))
	if typeof(c) == TYPE_DICTIONARY:
		return c
	return {}


## Do espaço da construção para o mundo (a construção pode estar deslocada e girada).
func _xf() -> Transform3D:
	var c := _construcao()
	var cota := float(_andar().get("cota_m", 0.0))
	return Construcoes.xf3d(c) * Transform3D(Basis(), Vector3(0, cota, 0))


## Ponto do chão do andar debaixo do mouse, no espaço da construção (ou null).
func _ponto_local(tela: Vector2) -> Variant:
	return RaioTela.no_plano_2d(get_viewport().get_camera_3d(), tela, 0.0, _xf())


## O mesmo ponto no mundo (plano X-Z), para a grade do jogo e os tokens.
func _ponto_mundo(tela: Vector2) -> Variant:
	var p = _ponto_local(tela)
	if p == null:
		return null
	var w := _xf() * Vector3(p.x, 0, p.y)
	return Vector2(w.x, w.z)


## Ponto do mundo (plano X-Z) no espaço da construção, para desenhar na prévia.
func _local_de_mundo(w: Vector2) -> Vector2:
	var l := _xf().affine_inverse() * Vector3(w.x, _xf().origin.y, w.y)
	return Vector2(l.x, l.z)


## Clique direito sem arrastar = cancelar (devolve true se foi isso).
func _clique_direito(e: InputEventMouseButton) -> bool:
	if e.button_index != MOUSE_BUTTON_RIGHT:
		return false
	if e.pressed:
		_direito_em = e.position
	elif e.position.distance_to(_direito_em) < 6.0:
		editor.cancelar.emit()
		editor.ferramenta_mudou.emit()
	return true


func _raio() -> float:
	return clampf((camera.distancia if camera else 16.0) * 0.025, 0.15, 1.2)


## Grade do mundo vista do espaço da construção (a construção pode estar deslocada).
func _grade_local() -> Grade:
	var g := editor.grade
	var c := _construcao()
	if not c.is_empty():
		var pos: Array = c.get("pos", [0, 0, 0])
		g.origem -= Vector2(float(pos[0]), float(pos[2]))
	return g


# ------------------------------------------------------------------ desenho da prévia
func _linha(a: Vector2, b: Vector2, cor: Color) -> void:
	_tem_linha = true
	_linhas.surface_set_color(cor)
	_linhas.surface_add_vertex(Vector3(a.x, 0.03, a.y))
	_linhas.surface_set_color(cor)
	_linhas.surface_add_vertex(Vector3(b.x, 0.03, b.y))


## Linha numa altura do mundo (y_mundo em m: telhado, degrau de escada), pontas no espaço da construção.
func _linha_y(a: Vector2, b: Vector2, ya_mundo: float, yb_mundo: float, cor: Color) -> void:
	var y0 := _previa.transform.origin.y
	_tem_linha = true
	_linhas.surface_set_color(cor)
	_linhas.surface_add_vertex(Vector3(a.x, ya_mundo - y0 + 0.05, a.y))
	_linhas.surface_set_color(cor)
	_linhas.surface_add_vertex(Vector3(b.x, yb_mundo - y0 + 0.05, b.y))


func _contorno(P: PackedVector2Array, cor: Color) -> void:
	for i in P.size():
		_linha(P[i], P[(i + 1) % P.size()], cor)


## Círculo do pincel seguindo o relevo (prévia com transform identidade: mundo).
func _circulo_no_chao(t: Terreno, c: Vector2, r: float, cor: Color) -> void:
	var n := clampi(int(r * 6.0), 16, 64)
	var antes := c + Vector2(r, 0)
	for i in range(1, n + 1):
		var q := c + Vector2.from_angle(TAU * i / n) * r
		_linha_y(antes, q, t.altura_em(antes), t.altura_em(q), cor)
		antes = q


func _circulo(c: Vector2, r: float, cor: Color) -> void:
	var n := 16
	for i in n:
		_linha(c + Vector2.from_angle(TAU * i / n) * r, c + Vector2.from_angle(TAU * (i + 1) / n) * r, cor)


func _rotular(p: Vector2, texto: String, y_mundo := NAN) -> void:
	_rotulo.visible = true
	_rotulo.text = texto
	var y := 0.4 if is_nan(y_mundo) else y_mundo - _previa.transform.origin.y + 0.4
	_rotulo.position = Vector3(p.x, y, p.y)


static func _num(x: float) -> String:
	var s := "%.2f" % x
	s = s.rstrip("0").rstrip(".")
	return s.replace(".", ",")


## Contorno de uma parede do andar (espaço da construção).
func _marcar_trecho(A: Dictionary, id: String, cor: Color) -> void:
	var nos := Planta.pontos(A)
	for t in A.get("trechos", []):
		if String(t.id) == id and nos.has(String(t.de)) and nos.has(String(t.para)):
			var p0: Vector2 = nos[String(t.de)]
			var p1: Vector2 = nos[String(t.para)]
			_marcar_arco(p0, p1, float(t.get("curva_m", 0.0)), float(t.get("espessura_m", 0.2)) * 0.5, cor)


## Contorno de uma parede de a até b (reta ou curva, flecha f) com meia espessura h.
func _marcar_arco(a: Vector2, b: Vector2, f: float, h: float, cor: Color) -> void:
	var P := Arco.pontos(a, b, f, 8)
	var fora := PackedVector2Array()
	var dentro := PackedVector2Array()
	for i in P.size():
		var tg := Arco.tangente(a, b, f, float(i) / maxf(P.size() - 1, 1))
		var n := Vector2(-tg.y, tg.x) * h
		fora.append(P[i] + n)
		dentro.append(P[i] - n)
	dentro.reverse()
	_contorno(fora + dentro, cor)


## Contorno de uma abertura de largura "larg" com centro a "d" m do começo da parede.
func _marcar_abertura(A: Dictionary, id_trecho: String, d: float, larg: float, cor: Color) -> void:
	var nos := Planta.pontos(A)
	for t in A.get("trechos", []):
		if String(t.id) == id_trecho and nos.has(String(t.de)) and nos.has(String(t.para)):
			var p0: Vector2 = nos[String(t.de)]
			var p1: Vector2 = nos[String(t.para)]
			var f := float(t.get("curva_m", 0.0))
			var c := Arco.ponto_na_distancia(p0, p1, f, d)
			var L := Arco.comprimento(p0, p1, f)
			var u := Arco.tangente(p0, p1, f, 0.0 if L < 1e-6 else d / L)
			var n := Vector2(-u.y, u.x) * (float(t.get("espessura_m", 0.2)) * 0.5 + 0.06)
			var m := u * larg * 0.5
			_contorno(PackedVector2Array([c - m + n, c + m + n, c + m - n, c - m - n]), cor)
			_linha(c + n, c - n, cor)


func _largura_da(A: Dictionary, id: String) -> float:
	for ab in A.get("aberturas", []):
		if String(ab.get("id", "")) == id:
			return float(ab.get("largura_m", 1.0))
	return 1.0
