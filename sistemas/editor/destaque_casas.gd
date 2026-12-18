class_name DestaqueCasas
extends MeshInstance3D
## Contorno das casas no editor: a casa ativa em âmbar e a casa debaixo do mouse em branco (com o nome),
## para ver qual é qual antes de clicar ou desenhar. Desenha os cômodos do andar mais perto da altura ativa.
## Entrada: o editor. Saída: só o desenho (nada muda na receita).

const COR_ATIVA := Color(1.0, 0.72, 0.2, 0.9)
const COR_MOUSE := Color(1, 1, 1, 0.55)
const ACIMA := 0.04  ## m acima do piso (não brigar com a grade)

var editor: EditorCena
var linhas := 0  ## quantas linhas estão desenhadas (para os testes)

var _linhas: ImmediateMesh
var _nome: Label3D


func _ready() -> void:
	_linhas = ImmediateMesh.new()
	mesh = _linhas
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.render_priority = 3
	material_override = m
	_nome = Label3D.new()
	_nome.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_nome.no_depth_test = true
	_nome.fixed_size = true
	_nome.pixel_size = 0.0012
	_nome.font_size = 26
	_nome.outline_size = 8
	_nome.render_priority = 4
	_nome.visible = false
	add_child(_nome)
	if editor:
		editor.mudou.connect(refazer)
		editor.andar_mudou.connect(refazer)
		editor.modo_mudou.connect(func(_m): refazer())
		editor.casa_do_mouse_mudou.connect(refazer)
	refazer()


func refazer() -> void:
	if _linhas == null:
		return
	_linhas.clear_surfaces()
	linhas = 0
	_nome.visible = false
	if editor == null or editor.historico == null or editor.modo == "jogar":
		return
	var ativa := String(editor.andar[1]) if editor.andar.size() >= 2 else ""
	var mouse := editor.casa_do_mouse()
	_linhas.surface_begin(Mesh.PRIMITIVE_LINES)
	if ativa != "":
		_casa(ativa, COR_ATIVA)
	if mouse != "" and mouse != ativa:
		var meio: Variant = _casa(mouse, COR_MOUSE)
		if meio != null:
			_nome.text = _nome_de(mouse)
			_nome.position = meio
			_nome.visible = true
	if linhas == 0:
		_linhas.surface_add_vertex(Vector3.ZERO)
		_linhas.surface_add_vertex(Vector3.ZERO)
	_linhas.surface_end()


## Desenha a casa id; devolve o meio dela (mundo, para o nome) ou null.
func _casa(id: String, cor: Color) -> Variant:
	var c = Receita.resolver(editor.dados, ["construcoes", id])
	if typeof(c) != TYPE_DICTIONARY or c.get("andares", []).is_empty():
		return null
	# o andar com cômodos mais perto da altura ativa (andar vazio novo: mostra o de baixo)
	var h := editor.altura_ativa()
	var melhor: Dictionary = {}
	var dmin := INF
	for a in c.get("andares", []):
		if a.get("trechos", []).is_empty():
			continue
		var d := absf(Construcoes.cota_mundo(c, a) - h)
		if d < dmin - 1e-4:
			dmin = d
			melhor = a
	if melhor.is_empty():
		return null
	var y := Construcoes.cota_mundo(c, melhor) + ACIMA
	var xf := Construcoes.xf(c)
	var soma := Vector2.ZERO
	var n := 0
	for q in Planta.do_andar(melhor).comodos:
		var P: PackedVector2Array = q.contorno
		for i in P.size():
			var a2: Vector2 = xf * P[i]
			var b2: Vector2 = xf * P[(i + 1) % P.size()]
			_linhas.surface_set_color(cor)
			_linhas.surface_add_vertex(Vector3(a2.x, y, a2.y))
			_linhas.surface_set_color(cor)
			_linhas.surface_add_vertex(Vector3(b2.x, y, b2.y))
			linhas += 1
			soma += a2
			n += 1
	if n == 0:
		return null
	var m := soma / n
	return Vector3(m.x, y + 1.0, m.y)


func _nome_de(id: String) -> String:
	var c = Receita.resolver(editor.dados, ["construcoes", id])
	return String(c.get("nome", "")) if typeof(c) == TYPE_DICTIONARY else ""
