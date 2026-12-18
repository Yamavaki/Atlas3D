class_name SombrasTochas
extends Node
## Quais tochas fazem sombra: só as mais perto da câmera, no máximo "maximo", e a até alcance_m dela.
## Por quê: no Compatibility do Godot, cada tocha com sombra precisa de uma vaga no atlas de sombras. Se a
## primeira tocha que ilumina uma malha fica sem vaga, o Godot pula a pintura normal da malha (só o sol é
## somado por cima do fundo): casas inteiras ficavam da cor do céu. Acontecia com a sombra apagada pela
## distância (distance_fade_shadow): a tocha continua "com sombra" mas sem vaga. Aqui a sombra é desligada
## de verdade fora do alcance (que fica abaixo do distance_fade_shadow) e o atlas tem vaga para todas.
## Entrada: as tochas, o máximo, o alcance e a câmera do viewport. Saída: shadow_enabled de cada tocha.

const INTERVALO := 0.15  ## s entre revisões (e sempre que a câmera anda mais que MEXEU_M)
const MEXEU_M := 1.0

var tochas: Array = []  ## Tocha (OmniLight3D)
var maximo := 0  ## tochas com sombra ao mesmo tempo (0 = nenhuma)
var alcance_m := 25.0  ## sombra só até essa distância da câmera
var com_sombra: Array = []  ## as que estão com sombra agora (testes)

var _espera := 0.0
var _ultima := Vector3.INF


## Prepara o atlas de sombras do viewport para "vagas" sombras em cada quadrante (as 4 iguais: o Godot
## escolhe o quadrante pelo tamanho na tela e qualquer um tem que caber todas).
static func preparar_atlas(vp: Viewport, tamanho: int, vagas: int) -> void:
	vp.positional_shadow_atlas_size = tamanho
	var sub := Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1
	for par in [[1, Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1], [4, Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4],
			[16, Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16], [64, Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_64]]:
		sub = par[1]
		if int(par[0]) >= vagas:
			break
	for q in 4:
		vp.set_positional_shadow_atlas_quadrant_subdiv(q, sub)


## Revê já (depois de montar o mapa ou trocar o nível).
func rever() -> void:
	_ultima = Vector3.INF
	_espera = 0.0


func _process(delta: float) -> void:
	_espera -= delta
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	var p := cam.global_position
	if _espera > 0.0 and p.distance_to(_ultima) < MEXEU_M:
		return
	_espera = INTERVALO
	_ultima = p
	aplicar(p)


## Liga a sombra nas "maximo" tochas mais perto de p (dentro do alcance) e desliga nas outras.
func aplicar(p: Vector3) -> void:
	var perto: Array = []
	for t in tochas:
		if not is_instance_valid(t):
			continue
		var n3 := t as Node3D
		var d := (n3.global_position if n3.is_inside_tree() else n3.position).distance_to(p)
		if d <= alcance_m:
			perto.append([d, t])
	perto.sort_custom(func(a, b): return a[0] < b[0])
	var ligar := {}
	com_sombra.clear()
	for i in mini(maximo, perto.size()):
		ligar[perto[i][1]] = true
		com_sombra.append(perto[i][1])
	for t in tochas:
		if is_instance_valid(t):
			var sim := ligar.has(t)
			if (t as OmniLight3D).shadow_enabled != sim:
				(t as OmniLight3D).shadow_enabled = sim
