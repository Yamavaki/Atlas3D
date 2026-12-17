class_name Tocha
extends OmniLight3D
## Luz de tocha que cintila. Entrada: energia_base, variacao, velocidade. Saída: light_energy variando.

@export var energia_base := 2.0
@export var variacao := 0.3
@export var velocidade := 5.0
## true = a luz desta tocha é pintada pela CamadaVisao (nível baixo); a luz real fica apagada, a chama continua.
var pintada := false

var _ruido := FastNoiseLite.new()
var _t := 0.0


func _ready() -> void:
	_ruido.seed = randi()
	_ruido.frequency = 1.0
	omni_attenuation = 1.2
	light_energy = energia_base
	# chama visível (barata, sem textura)
	var chama := MeshInstance3D.new()
	var esf := SphereMesh.new()
	esf.radius = 0.07
	esf.height = 0.16
	esf.radial_segments = 8
	esf.rings = 4
	chama.mesh = esf
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = light_color.lightened(0.3)
	chama.material_override = m
	chama.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(chama)


func _process(delta: float) -> void:
	_t += delta * velocidade
	if pintada:
		light_energy = 0.0
		return
	light_energy = energia_base * (1.0 + _ruido.get_noise_1d(_t) * variacao)
