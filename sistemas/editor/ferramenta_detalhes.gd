class_name FerramentaDetalhes
extends FerramentaBase
## Modo Detalhes (espaço Modelar, Etapa 8B B7/B8): decals em paredes, telhados, chão e formas.
## Clique cola a imagem escolhida onde o mouse acerta (pelo triângulo de verdade, RaioSuperficie); Ctrl+clique
## tira os decals ali; [ e ] mudam o tamanho. Na forma, o decal fica preso a ela; na parede, some com o
## andar cortado. Contas e receita: Decals (núcleo). Aqui só o mouse e a prévia.

signal detalhes_mudaram

var imagem := "rachadura"
var tamanho := 1.0  ## m
var giro := 0.0  ## graus
var giro_aleatorio := true
var cor := ""  ## "" = sem tinta (branco)

var _alvo := {}
var _rng := RandomNumberGenerator.new()


func modos() -> Array:
	return ["detalhes"]


func dica() -> String:
	return "Clique para colar · Ctrl+clique tira · [ e ] tamanho"


func escolher_imagem(id: String) -> void:
	imagem = id
	detalhes_mudaram.emit()


## O que o raio (mundo) acerta: {ponto, normal, forma?, camada?}.
func acertar(o: Vector3, d: Vector3) -> Dictionary:
	if editor.construtor == null:
		return {}
	return RaioSuperficie.acertar(editor.construtor, editor.dados, o, d)


func alvo_em(tela: Vector2) -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return {}
	return acertar(cam.project_ray_origin(tela), cam.project_ray_normal(tela))


## Cola um decal no acerto a (de alvo_em/acertar). Devolve o id ("" se nada).
func colar(a: Dictionary) -> String:
	if a.is_empty():
		return ""
	var g := _rng.randf_range(0.0, 360.0) if giro_aleatorio else giro
	var opc := {"imagem": imagem, "pos": a.ponto, "normal": a.normal, "giro": snappedf(g, 1.0), "cor": cor}
	if not is_equal_approx(tamanho, Decals.TAMANHO_PADRAO):
		opc["tamanho"] = tamanho
	if a.has("forma"):
		opc["preso_a"] = a.forma
	if a.has("camada"):
		opc["camada"] = a.camada
	var r := Decals.criar(editor.dados, opc)
	if not editor.aplicar(r):
		return ""
	detalhes_mudaram.emit()
	return String(r.novos[0])


## Tira os decals perto do acerto (até meio tamanho do pincel).
func tirar(a: Dictionary) -> int:
	if a.is_empty():
		return 0
	var ids := Decals.perto(editor.dados, a.ponto, maxf(0.2, tamanho * 0.5))
	if ids.is_empty():
		return 0
	editor.aplicar(Decals.apagar(editor.dados, ids))
	detalhes_mudaram.emit()
	return ids.size()


# ------------------------------------------------------------------ entrada
func _unhandled_input(e: InputEvent) -> void:
	if not ativa() or editor.historico == null:
		return
	if e is InputEventMouseMotion:
		mouse_tela = e.position
		_alvo = alvo_em(mouse_tela)
		_refazer_previa()
	elif e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		mouse_tela = b.position
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				_alvo = alvo_em(mouse_tela)
				get_viewport().gui_release_focus()
				if b.ctrl_pressed:
					tirar(_alvo)
				else:
					colar(_alvo)
			get_viewport().set_input_as_handled()
		elif _clique_direito(b):
			editor.cancelar.emit()
		_refazer_previa()
	elif e is InputEventKey and e.pressed and not (e.ctrl_pressed or e.meta_pressed):
		match e.physical_keycode:
			KEY_BRACKETLEFT:
				tamanho = maxf(0.1, snappedf(tamanho / 1.25, 0.05))
			KEY_BRACKETRIGHT:
				tamanho = minf(10.0, snappedf(tamanho * 1.25, 0.05))
			_:
				return
		_refazer_previa()
		detalhes_mudaram.emit()
		get_viewport().set_input_as_handled()


func _refazer_previa() -> void:
	if not _comecar_previa():
		return
	_previa.transform = Transform3D.IDENTITY
	if not _alvo.is_empty():
		var apaga := Input.is_key_pressed(KEY_CTRL)
		var cor_l: Color = CORES.apagar if apaga else CORES.angulo
		var x: Variant = Decals.xf({"pos": [_alvo.ponto.x, _alvo.ponto.y, _alvo.ponto.z],
			"normal": [_alvo.normal.x, _alvo.normal.y, _alvo.normal.z], "giro": giro, "tamanho": tamanho}, {})
		var xf: Transform3D = x
		var P := [Vector3(-0.5, -0.5, 0), Vector3(0.5, -0.5, 0), Vector3(0.5, 0.5, 0), Vector3(-0.5, 0.5, 0)]
		for i in 4:
			_tem_linha = true
			_linhas.surface_set_color(cor_l)
			_linhas.surface_add_vertex(xf * (P[i] as Vector3))
			_linhas.surface_set_color(cor_l)
			_linhas.surface_add_vertex(xf * (P[(i + 1) % 4] as Vector3))
		medida = "%s · %s m" % [imagem, _num(tamanho)]
	_fechar_previa()
