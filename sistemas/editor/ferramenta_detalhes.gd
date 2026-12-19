class_name FerramentaDetalhes
extends FerramentaBase
## Modo Detalhes (espaço Modelar, Etapa 8B B7/B8): decals em paredes, telhados, chão e formas.
## Decal solto: clique cola a imagem escolhida onde o mouse acerta (pelo triângulo de verdade, RaioSuperficie);
## Ctrl+clique tira; [ e ] mudam o tamanho. Na forma, o decal fica preso a ela; na parede, some com o
## andar cortado. Pincel (B8): arrastar espalha muitos decals na superfície debaixo do círculo (cada ponto
## acha a parede ou o telhado de verdade); Ctrl apaga. Contas e receita: Decals e Detalhes (núcleo).

signal detalhes_mudaram

var imagem := "rachadura"
var tamanho := 1.0  ## m
var giro := 0.0  ## graus
var giro_aleatorio := true
var cor := ""  ## "" = sem tinta (branco)
## Pincel de detalhes (B8)
var pincel := false
var imagens_pincel: Array = ["musgo", "sujeira"]
var raio_pincel := 1.0  ## m
var densidade := 4.0  ## por m²
var tamanho_min := 0.3
var tamanho_max := 0.8
const MAX_PONTOS := 160  ## por toque

var _alvo := {}
var _rng := RandomNumberGenerator.new()
var _arrastando := false
var _apagando := false
var _ultimo := Vector3.INF
var _tracos := 0


func modos() -> Array:
	return ["detalhes"]


func dica() -> String:
	if pincel:
		return "Arraste para espalhar detalhes · Ctrl: apaga · [ e ] tamanho do pincel"
	return "Clique para colar · Ctrl+clique tira · [ e ] tamanho"


func escolher_imagem(id: String) -> void:
	if pincel:  # no pincel, a imagem entra ou sai da mistura
		if id in imagens_pincel:
			if imagens_pincel.size() > 1:
				imagens_pincel.erase(id)
		else:
			imagens_pincel.append(id)
	else:
		imagem = id
	detalhes_mudaram.emit()


# ------------------------------------------------------------------ pincel (B8)
## Pontos da superfície debaixo do círculo do pincel (centrado no acerto a, no plano da normal dele): um raio
## curto por ponto acha a parede, o telhado ou a forma de verdade (quina e beirada ficam de fora).
func pontos_do_pincel(a: Dictionary) -> Array:
	var n: Vector3 = a.normal
	var c: Vector3 = a.ponto
	var u := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := n.cross(u)
	var quantos := mini(MAX_PONTOS, maxi(1, roundi(PI * raio_pincel * raio_pincel * densidade * 2.0)))
	var malhas := RaioSuperficie.malhas_perto(editor.construtor, c, raio_pincel + 0.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_tracos, snappedf(c.x, 0.01), snappedf(c.y, 0.01), snappedf(c.z, 0.01)])
	var saida: Array = []
	for i in quantos:
		var off := Vector2.from_angle(rng.randf() * TAU) * raio_pincel * sqrt(rng.randf())
		var q := c + u * off.x + v * off.y
		var h := RaioSuperficie.acertar(editor.construtor, editor.dados, q + n * 0.5, -n, true, 1.0, malhas)
		if h.is_empty() or (h.normal as Vector3).dot(n) < 0.3:
			continue
		var p := {"pos": h.ponto, "normal": h.normal}
		if h.has("camada"):
			p["camada"] = h.camada
		saida.append(p)
	return saida


## Um toque do pincel no acerto a. apagar: tira em vez de pôr.
func tocar(a: Dictionary, apagar := false) -> bool:
	if a.is_empty():
		return false
	_ultimo = a.ponto
	var r := {}
	if apagar:
		r = Detalhes.apagar(editor.dados, a.ponto, raio_pincel)
	else:
		var dist := 1.0 / sqrt(maxf(0.1, densidade))
		r = Detalhes.pincel(editor.dados, pontos_do_pincel(a), {"imagens": imagens_pincel, "distancia": dist,
			"tamanho_min": tamanho_min, "tamanho_max": tamanho_max, "semente": _tracos})
	if r.get("ops", []).is_empty():
		return false
	r["junta"] = Historico.ACUMULA + "detalhes%d" % _tracos
	var ok := editor.aplicar(r)
	detalhes_mudaram.emit()
	return ok


func comecar_traco(a: Dictionary, apagar := false) -> void:
	_tracos += 1
	_arrastando = true
	_apagando = apagar
	tocar(a, apagar)


func fim_traco() -> void:
	_arrastando = false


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
		if pincel and _arrastando and not _alvo.is_empty() and (_alvo.ponto as Vector3).distance_to(_ultimo) >= raio_pincel * 0.4:
			tocar(_alvo, _apagando)
		_refazer_previa()
	elif e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		mouse_tela = b.position
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				_alvo = alvo_em(mouse_tela)
				get_viewport().gui_release_focus()
				if pincel:
					comecar_traco(_alvo, b.ctrl_pressed)
				elif b.ctrl_pressed:
					tirar(_alvo)
				else:
					colar(_alvo)
			elif pincel:
				fim_traco()
			get_viewport().set_input_as_handled()
		elif _clique_direito(b):
			editor.cancelar.emit()
		_refazer_previa()
	elif e is InputEventKey and e.pressed and not (e.ctrl_pressed or e.meta_pressed):
		match e.physical_keycode:
			KEY_BRACKETLEFT:
				if pincel:
					raio_pincel = maxf(0.2, snappedf(raio_pincel / 1.25, 0.05))
				else:
					tamanho = maxf(0.1, snappedf(tamanho / 1.25, 0.05))
			KEY_BRACKETRIGHT:
				if pincel:
					raio_pincel = minf(8.0, snappedf(raio_pincel * 1.25, 0.05))
				else:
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
			"normal": [_alvo.normal.x, _alvo.normal.y, _alvo.normal.z], "giro": giro,
			"tamanho": raio_pincel * 2.0 if pincel else tamanho}, {})
		var xf: Transform3D = x
		var P: Array = []
		var lados := 32 if pincel else 4
		for i in lados:
			var a := TAU * (i + 0.5) / lados
			P.append(Vector3(cos(a), sin(a), 0) * (0.5 if pincel else 0.7071))
		for i in lados:
			_tem_linha = true
			_linhas.surface_set_color(cor_l)
			_linhas.surface_add_vertex(xf * (P[i] as Vector3))
			_linhas.surface_set_color(cor_l)
			_linhas.surface_add_vertex(xf * (P[(i + 1) % lados] as Vector3))
		medida = ("pincel %s m · %s por m²" % [_num(raio_pincel), _num(densidade)]) if pincel else ("%s · %s m" % [imagem, _num(tamanho)])
	_fechar_previa()
