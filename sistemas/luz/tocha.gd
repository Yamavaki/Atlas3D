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
	layers = OlhoVisao.CAMADA_LUZES  # só a câmera do jogo acende (as do olho só medem distância)
	light_energy = energia_base
	# chama visível (barata, sem textura)
	var chama := MeshInstance3D.new()
	chama.mesh = _malha_chama()
	chama.material_override = _material_chama(light_color.lightened(0.3))
	chama.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(chama)


func _process(delta: float) -> void:
	_t += delta * velocidade
	if pintada:
		light_energy = 0.0
		return
	light_energy = energia_base * (1.0 + _ruido.get_noise_1d(_t) * variacao)


# ------------------------------------------------------------------ chama (malha e material divididos)
# Todas as tochas usam a mesma esfera e um material por cor: assim as chamas viram um desenho só por região
# (LotesInstancias), em vez de um por tocha.
static var _esfera: SphereMesh
static var _mats_chama := {}


static func _malha_chama() -> SphereMesh:
	if _esfera == null:
		_esfera = SphereMesh.new()
		_esfera.radius = 0.07
		_esfera.height = 0.16
		_esfera.radial_segments = 8
		_esfera.rings = 4
	return _esfera


static func _material_chama(cor: Color) -> StandardMaterial3D:
	var k := cor.to_html()
	if not _mats_chama.has(k):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = cor
		_mats_chama[k] = m
	return _mats_chama[k]
