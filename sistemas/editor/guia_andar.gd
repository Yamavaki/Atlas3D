class_name GuiaAndar
extends MeshInstance3D
## Linhas-guia do andar de baixo, desenhadas no piso do andar ativo: ajudam a pôr as paredes de cima
## em cima das de baixo (ou em balanço, de propósito). Só aparece no modo de construção.
## Entrada: o editor (receita e andar ativo). Saída: só o desenho.

@export var editor: EditorCena
@export var cor := Color(0.55, 0.85, 1.0, 0.45)

var linhas := 0  ## quantas linhas estão desenhadas (para os testes)

var _linhas: ImmediateMesh


func _ready() -> void:
	_linhas = ImmediateMesh.new()
	mesh = _linhas
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.render_priority = 2
	material_override = m
	if editor:
		editor.mudou.connect(refazer)
		editor.andar_mudou.connect(refazer)
		editor.modo_mudou.connect(func(_m): refazer())
	refazer()


func refazer() -> void:
	_linhas.clear_surfaces()
	linhas = 0
	if editor == null or editor.historico == null or editor.andar.size() < 4 or editor.modo == "jogar":
		return
	var baixo := EdicaoAndares.de_baixo(editor.dados, editor.andar)
	if baixo.is_empty():
		return
	var c = Receita.resolver(editor.dados, editor.andar.slice(0, 2))
	var pos: Array = c.get("pos", [0, 0, 0])
	transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(c.get("giro", 0)))), Vector3(float(pos[0]), editor.altura_ativa() + 0.025, float(pos[2])))
	var pilares: Array = baixo.get("pilares", [])
	baixo = Planta.expandir(baixo, 12, 0.5)  # parede curva em pedacinhos: o risco acompanha a curva
	var nos := Planta.pontos(baixo)
	_linhas.surface_begin(Mesh.PRIMITIVE_LINES)
	for t in baixo.get("trechos", []):
		if not (nos.has(String(t.de)) and nos.has(String(t.para))):
			continue
		var a: Vector2 = nos[String(t.de)]
		var b: Vector2 = nos[String(t.para)]
		var v := (b - a).normalized()
		var n := Vector2(-v.y, v.x) * float(t.get("espessura_m", 0.2)) * 0.5
		for lado in [n, -n]:
			_linha(a + lado, b + lado)
	for pil in pilares:
		var P := EdicaoAndares.contorno_pilar(pil)
		for i in P.size():
			_linha(P[i], P[(i + 1) % P.size()])
	if linhas == 0:
		_linha(Vector2.ZERO, Vector2.ZERO)
	_linhas.surface_end()


func _linha(a: Vector2, b: Vector2) -> void:
	linhas += 1
	_linhas.surface_set_color(cor)
	_linhas.surface_add_vertex(Vector3(a.x, 0, a.y))
	_linhas.surface_set_color(cor)
	_linhas.surface_add_vertex(Vector3(b.x, 0, b.y))
