class_name FerramentaCaverna
extends FerramentaBase
## Espaço Construir, modo Caverna. Ações (o painel escolhe):
## - salao: arrastar um pincel redondo abre um salão (Ctrl: tira); o contorno sai do traço, torto;
## - tunel: cliques marcam a linha do túnel, Enter ou duplo clique fecham (Esc desiste);
## - chao: pincel no chão da caverna (subir; Ctrl desce; Shift alisa);
## - teto: clique num salão põe a altura do teto do painel;
## - boca: clique perto da parede de rocha abre a entrada (vão).
## Contas: EdicaoCavernas e Relevo (núcleo). Aqui só mouse, prévia e o que o painel escolheu.

const ACOES := ["salao", "tunel", "chao", "teto", "boca"]

var acao := "salao"
var raio := 4.0  ## m: pincel do salão e do chão
var largura := 2.6  ## m: túnel
var irregular := EdicaoCavernas.IRREGULAR
var forca := 0.25  ## m por toque no chão
var teto_m := EdicaoCavernas.TETO
var boca_m := 2.0

var _mouse := Vector2.INF
var _traco: Array = []  ## pontos do traço do salão (mundo)
var _tunel: Array = []  ## pontos do túnel (mundo)
var _arrastando := false
var _tirando := false
var _passadas := 0
var _t: Terreno


func modos() -> Array:
	return ["caverna"]


func dica() -> String:
	match acao:
		"salao":
			return "Arraste para abrir um salão · Ctrl: tira · [ ] tamanho"
		"tunel":
			return "Clique os pontos do túnel · Enter ou duplo clique termina · Esc desiste"
		"chao":
			return "Arraste no chão da caverna: sobe · Ctrl desce · Shift alisa · [ ] tamanho"
		"teto":
			return "Clique num salão para pôr a altura do teto do painel"
		"boca":
			return "Clique perto da parede de rocha para abrir a entrada"
	return ""


func cancelar() -> void:
	_arrastando = false
	_traco.clear()
	_tunel.clear()
	_refazer_previa()


func _ready() -> void:
	super._ready()
	if editor:
		editor.mudou.connect(func(): _t = null)


func terreno() -> Terreno:
	if _t == null:
		_t = Terreno.de(editor.dados)
	return _t


func escolher(a: String) -> void:
	if a in ACOES and a != acao:
		cancelar()
		acao = a
		editor.ferramenta_mudou.emit()


# ------------------------------------------------------------------ pedidos (painel e testes)
## O andar da caverna em p (mundo), ou [] se não há caverna ali.
func andar_em(p: Vector2) -> Array:
	var P := PackedVector2Array()
	for i in 8:
		P.append(p + Vector2.from_angle(TAU * i / 8.0) * 0.3)
	return EdicaoCavernas.andar_tocado(editor.dados, P, 0.0)


## Salão pelo traço (mundo). tirar: corta das cavernas tocadas.
func salao(traco: Array, tirar := false) -> bool:
	_passadas += 1
	var P := EdicaoCavernas.contorno(traco, raio, irregular, _passadas)
	return editor.aplicar(EdicaoCavernas.salao(editor.dados, [], P, "tirar" if tirar else "somar"))


func tunel(pontos: Array) -> bool:
	if pontos.size() < 2:
		return false
	_passadas += 1
	var P := EdicaoCavernas.contorno(pontos, largura * 0.5, irregular * 0.6, _passadas)
	return editor.aplicar(EdicaoCavernas.salao(editor.dados, [], P))


func chao(p: Vector2, tipo: String, junta: String) -> bool:
	var cam := andar_em(p)
	if cam.is_empty():
		return false
	var f := forca if tipo in ["subir", "descer"] else 0.5
	return editor.aplicar(EdicaoCavernas.chao(editor.dados, cam, tipo, p, raio, f, 0.0, junta))


func teto(p: Vector2) -> bool:
	var cam := andar_em(p)
	return not cam.is_empty() and editor.aplicar(EdicaoCavernas.teto(editor.dados, cam, p, teto_m))


func boca(p: Vector2) -> bool:
	var cam := andar_em(p)
	if cam.is_empty():  # clique de fora, rente à parede
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			cam = andar_em(p + d * 1.0)
			if not cam.is_empty():
				break
	return not cam.is_empty() and editor.aplicar(EdicaoCavernas.boca(editor.dados, cam, p, boca_m))


# ------------------------------------------------------------------ entrada
func _unhandled_input(e: InputEvent) -> void:
	if not ativa() or editor.historico == null:
		return
	if e is InputEventMouseMotion:
		mouse_tela = e.position
		_mouse = _no_chao(mouse_tela)
		if _arrastando and _mouse != Vector2.INF:
			if acao == "salao" and (_traco.is_empty() or _mouse.distance_to(_traco[-1]) > 0.5):
				_traco.append(_mouse)
			elif acao == "chao" and (_traco.is_empty() or _mouse.distance_to(_traco[-1]) >= raio * 0.35):
				_traco.append(_mouse)
				chao(_mouse, _tipo_chao(), "caverna_chao%d" % _passadas)
		_refazer_previa()
	elif e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		mouse_tela = b.position
		_mouse = _no_chao(mouse_tela)
		if b.button_index == MOUSE_BUTTON_LEFT:
			get_viewport().set_input_as_handled()
			if b.pressed and _mouse != Vector2.INF:
				get_viewport().gui_release_focus()
				_apertar(b)
			elif not b.pressed:
				_soltar()
		elif _clique_direito(b):
			if acao == "tunel" and _tunel.size() >= 2:
				tunel(_tunel)
				_tunel.clear()
			else:
				editor.cancelar.emit()
		_refazer_previa()
	elif e is InputEventKey and e.pressed and not (e.ctrl_pressed or e.meta_pressed):
		match e.physical_keycode:
			KEY_BRACKETLEFT:
				raio = maxf(0.5, snappedf(raio / 1.25, 0.1))
			KEY_BRACKETRIGHT:
				raio = minf(30.0, snappedf(raio * 1.25, 0.1))
			KEY_ENTER, KEY_KP_ENTER:
				if acao == "tunel" and _tunel.size() >= 2:
					tunel(_tunel)
					_tunel.clear()
			_:
				return
		_refazer_previa()
		editor.ferramenta_mudou.emit()
		get_viewport().set_input_as_handled()


func _apertar(b: InputEventMouseButton) -> void:
	match acao:
		"salao":
			_arrastando = true
			_tirando = b.ctrl_pressed
			_traco = [_mouse]
		"chao":
			_arrastando = true
			_passadas += 1
			_traco = [_mouse]
			chao(_mouse, _tipo_chao(), "caverna_chao%d" % _passadas)
		"tunel":
			if b.double_click and _tunel.size() >= 2:
				tunel(_tunel)
				_tunel.clear()
			elif _tunel.is_empty() or _mouse.distance_to(_tunel[-1]) > 0.3:
				_tunel.append(_mouse)
		"teto":
			teto(_mouse)
		"boca":
			boca(_mouse)


func _soltar() -> void:
	if acao == "salao" and _arrastando and not _traco.is_empty():
		salao(_traco, _tirando)
	_arrastando = false
	_traco.clear()


func _tipo_chao() -> String:
	if Input.is_key_pressed(KEY_SHIFT):
		return "alisar"
	return "descer" if Input.is_key_pressed(KEY_CTRL) else "subir"


func _no_chao(tela: Vector2) -> Vector2:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return Vector2.INF
	var hit = terreno().raio(cam.project_ray_origin(tela), cam.project_ray_normal(tela)) if not terreno().vazio() else null
	if hit == null:
		hit = RaioTela.no_plano(cam, tela, 0.0)
	return Vector2.INF if hit == null else Vector2(hit.x, hit.z)


func _refazer_previa() -> void:
	if not _comecar_previa():
		return
	_previa.transform = Transform3D.IDENTITY
	var cor: Color = CORES.apagar if (_tirando or Input.is_key_pressed(KEY_CTRL)) else CORES.angulo
	match acao:
		"salao":
			if _arrastando and _traco.size() >= 1:
				_contorno(EdicaoCavernas.contorno(_traco, raio, 0.0), cor)
			elif _mouse != Vector2.INF:
				_circulo_no_chao(terreno(), _mouse, raio, cor)
			medida = "salão: raio %s m" % _num(raio)
		"chao":
			if _mouse != Vector2.INF:
				_circulo_no_chao(terreno(), _mouse, raio, cor)
			medida = "pincel %s m" % _num(raio)
		"tunel":
			var pts := _tunel.duplicate()
			if _mouse != Vector2.INF:
				pts.append(_mouse)
			for i in pts.size() - 1:
				_linha(pts[i], pts[i + 1], CORES.angulo)
			if pts.size() >= 2:
				_contorno(EdicaoCavernas.contorno(pts, largura * 0.5, 0.0), CORES.angulo)
			medida = "túnel: %s m de largura" % _num(largura)
		_:
			if _mouse != Vector2.INF:
				_circulo_no_chao(terreno(), _mouse, 0.4, CORES.angulo)
			medida = ""
	_fechar_previa()
