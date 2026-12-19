class_name FerramentaMateriais
extends FerramentaBase
## Espaço Decorar, modo Materiais: o balde de tinta das estruturas. Clique num lado de parede, no piso de
## um cômodo ou numa água de telhado põe o material escolhido; arrastar pinta o que passar (um passo só
## no Desfazer); Shift troca na casa inteira tudo o que usa o mesmo material; Alt+clique pega o material
## (conta-gotas). O painel (SecaoMateriais) edita o material escolhido: textura, tamanho, giro, cor...
## Contas: AlvoMaterial (o que o mouse acerta) e EdicaoMateriais (as mudanças). Aqui só mouse e destaque.

signal material_mudou

const COR_ALVO := Color(1.0, 0.85, 0.3, 0.95)
const COR_PEGAR := Color(0.45, 0.85, 1.0, 0.95)

var material_escolhido := "parede"
var _alvo := {}
var _pintando := false
var alvo_escolhido := {}  ## a última peça clicada ou pega (Alt): o painel oferece separar o material dela
var _passada := 0  ## cada pincelada (apertar, arrastar, soltar) vira um passo só do Desfazer
var _fundo: ImmediateMesh  ## a superfície debaixo do mouse, pintada de leve por cima


func modos() -> Array:
	return ["materiais"]


func dica() -> String:
	var onde := ""
	if not _alvo.is_empty():
		onde = "%s (%s) · " % [_nome_tipo(String(_alvo.tipo)), _alvo.material]
	return "%sClique pinta com %s · Arrastar: várias · Shift: a casa toda · Alt+clique: pega o material" % [onde, material_escolhido]


func cancelar() -> void:
	_pintando = false


func _ready() -> void:
	super._ready()
	_fundo = ImmediateMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _fundo
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.render_priority = 9
	mi.material_override = m
	_previa.add_child(mi)


static func _nome_tipo(t: String) -> String:
	return {"parede": "Parede", "piso": "Piso", "telhado": "Telhado"}.get(t, t)


# ------------------------------------------------------------------ pedidos (painel e testes)
func escolher_material(nome: String) -> void:
	if nome == material_escolhido:
		return
	material_escolhido = nome
	material_mudou.emit()
	editor.ferramenta_mudou.emit()


## O que está debaixo do ponto da tela (AlvoMaterial), com os cortes que a tela mostra.
func alvo_em(tela: Vector2) -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	if cam == null or editor == null or editor.historico == null:
		return {}
	var cortes: Dictionary = editor.construtor.cortes if editor.construtor else {}
	return AlvoMaterial.achar(editor.dados, cam.project_ray_origin(tela), cam.project_ray_normal(tela), cortes)


## Separa a última peça clicada (ou a casa dela) num material próprio, que vira o escolhido.
func separar(toda_casa := false) -> bool:
	var r := EdicaoMateriais.separar(editor.dados, alvo_escolhido, toda_casa)
	if not editor.aplicar(r):
		return false
	alvo_escolhido = alvo_escolhido.duplicate()
	alvo_escolhido.material = String(r.material)
	escolher_material(String(r.material))
	return true


## Pinta o alvo com o material escolhido. Devolve true se mudou algo.
func pintar(alvo: Dictionary, toda_casa := false) -> bool:
	if alvo.is_empty():
		return false
	alvo_escolhido = alvo.duplicate()
	alvo_escolhido.material = material_escolhido
	return editor.aplicar(EdicaoMateriais.pintar(editor.dados, alvo, material_escolhido, toda_casa, "pintar:%d" % _passada))


## Conta-gotas: o material do alvo vira o escolhido.
func pegar(alvo: Dictionary) -> void:
	if not alvo.is_empty() and String(alvo.material) != "":
		alvo_escolhido = alvo
		escolher_material(String(alvo.material))


# ------------------------------------------------------------------ mouse
func _unhandled_input(e: InputEvent) -> void:
	if not ativa() or editor.historico == null:
		return
	if e is InputEventMouseMotion:
		mouse_tela = e.position
		_ao_mover()
	elif e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		mouse_tela = b.position
		if b.button_index != MOUSE_BUTTON_LEFT:
			_clique_direito(b)
			return
		get_viewport().set_input_as_handled()
		if not b.pressed:
			_pintando = false
			return
		get_viewport().gui_release_focus()
		_alvo = alvo_em(mouse_tela)
		if b.alt_pressed:
			pegar(_alvo)
		else:
			_passada += 1
			_pintando = not b.shift_pressed
			pintar(_alvo, b.shift_pressed)
		_refazer_previa()


func _ao_mover() -> void:
	var novo := alvo_em(mouse_tela)
	var mudou := _chave(novo) != _chave(_alvo)
	_alvo = novo
	if _pintando and mudou:
		pintar(_alvo)
	if mudou:
		_refazer_previa()


static func _chave(a: Dictionary) -> String:
	if a.is_empty():
		return ""
	var P: PackedVector3Array = a.contorno
	return "%s|%s|%s|%s|%s" % [a.tipo, a.get("caminho", a.get("andar")), a.get("chave", ""), a.material, P[0] if P.size() > 0 else Vector3.ZERO]


# ------------------------------------------------------------------ destaque
func _refazer_previa() -> void:
	if not _comecar_previa():
		return
	_previa.transform = Transform3D.IDENTITY  # o contorno do AlvoMaterial já vem no mundo
	_fundo.clear_surfaces()
	if not _alvo.is_empty():
		var P: PackedVector3Array = _alvo.contorno
		var cor := COR_PEGAR if Input.is_key_pressed(KEY_ALT) else COR_ALVO
		for i in P.size():
			_seg(P[i], P[(i + 1) % P.size()], cor)
		_preencher(P, Color(cor, 0.22))
		_rotulo.visible = true
		_rotulo.position = _alvo.ponto + Vector3(0, 0.35, 0)
		_rotulo.text = String(_alvo.material)
	_fechar_previa()


func _seg(a: Vector3, b: Vector3, cor: Color) -> void:
	_tem_linha = true
	_linhas.surface_set_color(cor)
	_linhas.surface_add_vertex(a)
	_linhas.surface_set_color(cor)
	_linhas.surface_add_vertex(b)


## Pinta o polígono plano P (mundo) de leve: projeta no plano em que ele mais aparece e triangula.
func _preencher(P: PackedVector3Array, cor: Color) -> void:
	if P.size() < 3:
		return
	var n := Vector3.ZERO  # normal de Newell
	for i in P.size():
		var a := P[i]
		var b := P[(i + 1) % P.size()]
		n += Vector3((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y))
	var eixo := n.abs().max_axis_index()
	var Q := PackedVector2Array()
	for p in P:
		Q.append(Vector2(p.z, p.y) if eixo == 0 else (Vector2(p.x, p.z) if eixo == 1 else Vector2(p.x, p.y)))
	var tri := Geometry2D.triangulate_polygon(Q)
	if tri.is_empty():
		return
	var desvio := n.normalized() * 0.015  # um tico para o lado da câmera (sem brigar com a superfície)
	var cam := get_viewport().get_camera_3d()
	if cam and desvio.dot(cam.global_position - P[0]) < 0.0:
		desvio = -desvio
	_fundo.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in tri:
		_fundo.surface_set_color(cor)
		_fundo.surface_add_vertex(P[i] + desvio)
	_fundo.surface_end()
