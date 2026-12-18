class_name MouseSimulado
extends RefCounted
## Simula mouse e teclado numa cena 3D (para testar ferramentas sem pessoa).
## Os pontos são dados no mundo (metros) e viram posição na tela pela câmera atual.
## O mouse atravessa a interface (barras e painéis em volta do mapa): os testes são das ferramentas, e a
## câmera de cada teste não sabe onde os painéis ficam.

var vp: Viewport


func _init(viewport: Viewport) -> void:
	vp = viewport


func tela(mundo: Vector3) -> Vector2:
	return vp.get_camera_3d().unproject_position(mundo)


func mover(mundo: Vector3, teclas := {}) -> void:
	var e := InputEventMouseMotion.new()
	e.position = tela(mundo)
	e.global_position = e.position
	_mods(e, teclas)
	_mandar(e)


func botao(mundo: Vector3, apertado: bool, qual := MOUSE_BUTTON_LEFT, teclas := {}) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = qual
	e.pressed = apertado
	e.position = tela(mundo)
	e.global_position = e.position
	_mods(e, teclas)
	_mandar(e)


func _mandar(e: InputEvent) -> void:
	var escondidas: Array = []
	for c in vp.find_children("*", "PainelEditor", true, false):
		if (c as CanvasLayer).visible:
			(c as CanvasLayer).visible = false
			escondidas.append(c)
	vp.push_input(e, true)
	for c in escondidas:
		(c as CanvasLayer).visible = true


## Vai até o ponto e clica.
func clicar(mundo: Vector3) -> void:
	mover(mundo)
	botao(mundo, true)
	botao(mundo, false)


## Aperta em a, arrasta até b e solta.
func arrastar(a: Vector3, b: Vector3) -> void:
	mover(a)
	botao(a, true)
	mover(a.lerp(b, 0.5))
	mover(b)
	botao(b, false)


func tecla(codigo: Key, ctrl := false, shift := false) -> void:
	for apertada in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = codigo
		e.keycode = codigo
		e.pressed = apertada
		e.ctrl_pressed = ctrl
		e.shift_pressed = shift
		vp.push_input(e, true)


func _mods(e: InputEventWithModifiers, teclas: Dictionary) -> void:
	e.shift_pressed = teclas.get("shift", false)
	e.alt_pressed = teclas.get("alt", false)
