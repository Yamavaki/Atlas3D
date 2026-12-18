class_name CameraMesa
extends Node3D
## Câmera da mesa: gira em volta de um alvo, com inclinação limitada, zoom e arrasto.
## Entrada: mouse, teclado e gestos. Saída: posição da Camera3D filha.
## O nó fica no alvo (no chão); a câmera orbita em volta dele.
## Mestre (e o construtor) tem zoom e inclinação livres para ver o mapa de longe ou bem de perto; o
## jogador fica nos limites de jogador (mais perto do token, menos coisa na tela).

@export var mestre := true
@export var inclinacao_min := 35.0  ## jogador
@export var inclinacao_max := 70.0
@export var distancia_min := 4.0
@export var distancia_max := 30.0
@export var inclinacao_min_mestre := 15.0
@export var inclinacao_max_mestre := 89.0
@export var distancia_min_mestre := 1.5
@export var distancia_max_mestre := 320.0
@export var sensibilidade := 0.25
@export var velocidade_teclado := 8.0
@export var suavidade := 12.0

var giro := 45.0
var inclinacao := 55.0
var distancia := 16.0
var camera: Camera3D

var _alvo := Vector3.ZERO
var _giro_v := 45.0
var _incl_v := 55.0
var _dist_v := 16.0


func _ready() -> void:
	_alvo = global_position
	camera = Camera3D.new()
	camera.fov = 40.0
	camera.near = 0.1
	camera.far = 200.0
	camera.cull_mask = 0xFFFFF & ~OlhoVisao.CAMADA_PROF  # o quadro que mede a distância do olho é só das câmeras dele
	add_child(camera)
	camera.make_current()
	_giro_v = giro
	_incl_v = inclinacao
	_dist_v = distancia
	_atualizar(1.0)


## Sobe ou desce o alvo (o andar que se vê), sem mexer no resto.
func mudar_altura(y: float) -> void:
	_alvo.y = y


func centralizar(ponto: Vector3) -> void:
	_alvo = ponto
	global_position = ponto


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		if e.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			giro -= e.relative.x * sensibilidade
			inclinacao = clampf(inclinacao + e.relative.y * sensibilidade, incl_min(), incl_max())
		elif e.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			_arrastar(e.relative)
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			distancia = maxf(dist_min(), distancia * 0.88)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distancia = minf(dist_max(), distancia * 1.14)
	elif e is InputEventMagnifyGesture:
		distancia = clampf(distancia / e.factor, dist_min(), dist_max())
	elif e is InputEventPanGesture:
		_arrastar(e.delta * 8.0)


func dist_min() -> float:
	return distancia_min_mestre if mestre else distancia_min


func dist_max() -> float:
	return distancia_max_mestre if mestre else distancia_max


func incl_min() -> float:
	return inclinacao_min_mestre if mestre else inclinacao_min


func incl_max() -> float:
	return inclinacao_max_mestre if mestre else inclinacao_max


func _arrastar(rel: Vector2) -> void:
	var base := Basis(Vector3.UP, deg_to_rad(giro))
	_alvo += base * Vector3(-rel.x, 0.0, -rel.y) * distancia * 0.0015


func _process(delta: float) -> void:
	var mov := Vector3.ZERO
	var atalho := Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META)
	if atalho:
		_atualizar(1.0 - exp(-suavidade * delta))
		return  # Ctrl+S, Ctrl+Z...: não move a câmera
	if Input.is_physical_key_pressed(KEY_W): mov.z -= 1.0
	if Input.is_physical_key_pressed(KEY_S): mov.z += 1.0
	if Input.is_physical_key_pressed(KEY_A): mov.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D): mov.x += 1.0
	if mov != Vector3.ZERO:
		_alvo += Basis(Vector3.UP, deg_to_rad(giro)) * mov.normalized() * velocidade_teclado * delta * (distancia / 16.0)
	if Input.is_physical_key_pressed(KEY_Q): giro += 90.0 * delta
	if Input.is_physical_key_pressed(KEY_E): giro -= 90.0 * delta
	_atualizar(1.0 - exp(-suavidade * delta))


func _atualizar(t: float) -> void:
	_giro_v = lerpf(_giro_v, giro, t)
	_incl_v = lerpf(_incl_v, inclinacao, t)
	_dist_v = lerpf(_dist_v, distancia, t)
	global_position = global_position.lerp(_alvo, t)
	var b := Basis(Vector3.UP, deg_to_rad(_giro_v)) * Basis(Vector3.RIGHT, deg_to_rad(-_incl_v))
	camera.position = b * Vector3(0.0, 0.0, _dist_v)
	var frente := global_position - camera.global_position
	camera.look_at(global_position, Vector3.UP if absf(frente.normalized().y) < 0.999 else Vector3.FORWARD)
	# de longe o mapa inteiro cabe; de perto o "near" curto não corta o token
	camera.far = maxf(200.0, _dist_v * 3.0)
	camera.near = clampf(_dist_v * 0.01, 0.05, 0.5)
