class_name FerramentaEspalhar
extends FerramentaBase
## Espaço Decorar, modo Espalhar: pincel de grama, flores, pedras e arbustos. Arrastar espalha até a
## densidade pedida (passar de novo não amontoa); Ctrl (ou a borracha do painel) tira. [ e ] mudam o
## tamanho. Cada pincelada é um passo do Desfazer.
## Contas: Espalhar (núcleo). Aqui só o mouse, o círculo do pincel e o que evitar (casas, água).

const INTERVALO_MS := 70
const FOLGA_CASA := 0.2  ## m

var assets: Array = []  ## [{id, peso}] do pincel (o painel escolhe)
var raio := 3.0
var densidade := 1.5  ## por m²
var distancia := 0.35  ## m entre dois itens
var escala_min := 0.8
var escala_max := 1.2
var giro := true
var fora_de_casa := true  ## não põe dentro de casas (pisos)
var fora_da_agua := true
var borracha := false  ## sem Ctrl: tira em vez de pôr
var so_escolhidos := false  ## a borracha tira só os assets do pincel

var _mouse := Vector2.INF
var _arrastando := false
var _apagando := false
var _ultimo_toque := Vector2.INF
var _ultimo_ms := 0
var _tracos := 0
var _t: Terreno


func modos() -> Array:
	return ["espalhar"]


func dica() -> String:
	if assets.is_empty() and not borracha:
		return "Escolha os assets do pincel no painel · Ctrl+arrastar apaga"
	return "Arraste para espalhar · Ctrl: apaga · [ e ] tamanho do pincel"


func cancelar() -> void:
	_arrastando = false


func _ready() -> void:
	super._ready()
	if editor:
		editor.mudou.connect(func(): _t = null)


func terreno() -> Terreno:
	if _t == null:
		_t = Terreno.de(editor.dados)
	return _t


# ------------------------------------------------------------------ pedidos (painel e testes)
## Põe o asset no pincel (peso 1) ou tira, se já estava.
func alternar_asset(id: String) -> void:
	for i in assets.size():
		if String(assets[i].id) == id:
			assets.remove_at(i)
			editor.ferramenta_mudou.emit()
			return
	assets.append({"id": id, "peso": 1.0})
	editor.ferramenta_mudou.emit()


func mudar_peso(id: String, peso: float) -> void:
	for a in assets:
		if String(a.id) == id:
			a.peso = maxf(0.0, peso)


func opcoes() -> Dictionary:
	return {"assets": assets, "densidade": densidade, "distancia": distancia, "escala_min": escala_min,
		"escala_max": maxf(escala_min, escala_max), "giro": giro, "semente": _tracos}


## Um toque do pincel em p (mundo). apagar: tira em vez de pôr.
func tocar(p: Vector2, apagar := false) -> bool:
	var r := {}
	if apagar:
		r = Espalhar.apagar(editor.dados, p, raio, assets.map(func(a): return String(a.id)) if so_escolhidos else [])
	else:
		r = Espalhar.pincel(editor.dados, p, raio, opcoes(), _evitar.bind(_casas_perto(p) if fora_de_casa else null, terreno() if fora_da_agua else null))
	if r.get("ops", []).is_empty():
		return false
	r["junta"] = Historico.ACUMULA + "espalhar%d" % _tracos
	return editor.aplicar(r)


func _casas_perto(p: Vector2) -> RaioCasas:
	return editor.raio_casas().so_em(Rect2(p - Vector2(raio, raio), Vector2(raio, raio) * 2.0).grow(1.0))


func comecar_traco(p: Vector2, apagar := false) -> void:
	_tracos += 1
	_arrastando = true
	_apagando = apagar
	_ultimo_toque = p
	_ultimo_ms = Time.get_ticks_msec()
	tocar(p, apagar)


func fim_traco() -> void:
	_arrastando = false


## Lugar ruim para pôr planta: dentro de casa (pegada) ou na água (null = pode).
static func _evitar(p: Vector2, casas: RaioCasas, t: Terreno) -> bool:
	if casas != null:
		for d in [Vector2.ZERO, Vector2(FOLGA_CASA, 0), Vector2(-FOLGA_CASA, 0), Vector2(0, FOLGA_CASA), Vector2(0, -FOLGA_CASA)]:
			if casas.dentro(p + d) != "":
				return true  # com folga: nem rente à parede (nem na espessura dela)
	return t != null and t.agua_em(p) > 0.05


# ------------------------------------------------------------------ entrada
func _unhandled_input(e: InputEvent) -> void:
	if not ativa() or editor.historico == null:
		return
	if e is InputEventMouseMotion:
		mouse_tela = e.position
		_mouse = _no_chao(mouse_tela)
		if _arrastando and _mouse != Vector2.INF and _mouse.distance_to(_ultimo_toque) >= raio * 0.4:
			_ultimo_toque = _mouse
			_ultimo_ms = Time.get_ticks_msec()
			tocar(_mouse, _apagando)
		_refazer_previa()
	elif e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		mouse_tela = b.position
		_mouse = _no_chao(mouse_tela)
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed and _mouse != Vector2.INF:
				get_viewport().gui_release_focus()
				comecar_traco(_mouse, borracha or b.ctrl_pressed)
			elif not b.pressed:
				fim_traco()
			get_viewport().set_input_as_handled()
		elif _clique_direito(b):
			editor.cancelar.emit()
		_refazer_previa()
	elif e is InputEventKey and e.pressed and not (e.ctrl_pressed or e.meta_pressed):
		match e.physical_keycode:
			KEY_BRACKETLEFT:
				raio = maxf(0.5, snappedf(raio / 1.25, 0.1))
			KEY_BRACKETRIGHT:
				raio = minf(30.0, snappedf(raio * 1.25, 0.1))
			_:
				return
		_refazer_previa()
		editor.ferramenta_mudou.emit()
		get_viewport().set_input_as_handled()
	elif e is InputEventKey and (e as InputEventKey).keycode == KEY_CTRL:
		_refazer_previa()  # o círculo muda de cor (borracha)


func _process(_d: float) -> void:
	# pincel parado com o botão apertado: continua enchendo até a densidade
	if _arrastando and ativa() and _mouse != Vector2.INF and not _apagando:
		if Time.get_ticks_msec() - _ultimo_ms >= INTERVALO_MS * 3:
			_ultimo_ms = Time.get_ticks_msec()
			tocar(_mouse, false)


func _no_chao(tela: Vector2) -> Vector2:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return Vector2.INF
	var hit = terreno().raio(cam.project_ray_origin(tela), cam.project_ray_normal(tela))
	if hit == null:
		hit = RaioTela.no_plano(cam, tela, 0.0)
	return Vector2.INF if hit == null else Vector2(hit.x, hit.z)


func _refazer_previa() -> void:
	if not _comecar_previa():
		return
	_previa.transform = Transform3D.IDENTITY
	if _mouse != Vector2.INF:
		var apaga := borracha or Input.is_key_pressed(KEY_CTRL)
		var cor := CORES.apagar if apaga else CORES.angulo
		_circulo_no_chao(terreno(), _mouse, raio, cor)
		medida = "pincel %s m · %s por m²" % [_num(raio), _num(densidade)]
	_fechar_previa()
