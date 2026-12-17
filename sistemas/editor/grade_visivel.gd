class_name GradeVisivel
extends MeshInstance3D
## Desenha a grade do jogo no chão (um quadrado só, com as linhas feitas no shader: leve em mapa grande).
## Entrada: o lado da casa e a origem (da receita, pelo editor) e a câmera (a grade a acompanha).
## Saída: só o desenho. Tecla G mostra ou esconde.

@export var editor: EditorCena
@export var camera: CameraMesa
@export var cor := Color(1, 1, 1, 0.28)
@export var altura := 0.015  ## um pouco acima do piso, abaixo de tudo o mais

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

uniform float lado = 1.5;
uniform vec2 origem = vec2(0.0);
uniform vec4 cor : source_color = vec4(1.0, 1.0, 1.0, 0.3);
uniform vec2 centro = vec2(0.0);
uniform float raio = 60.0;

varying vec3 mundo;

void vertex() {
	mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 q = (mundo.xz - origem) / lado;
	vec2 l = abs(fract(q - 0.5) - 0.5) / max(fwidth(q), vec2(1e-5));
	float linha = 1.0 - clamp(min(l.x, l.y), 0.0, 1.0);
	float some = 1.0 - smoothstep(raio * 0.55, raio, distance(mundo.xz, centro));
	ALBEDO = cor.rgb;
	ALPHA = cor.a * linha * some;
}
"""

var _mat: ShaderMaterial
var _plano: PlaneMesh


func _ready() -> void:
	_plano = PlaneMesh.new()
	mesh = _plano
	var sh := Shader.new()
	sh.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.render_priority = 1
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if editor:
		editor.mudou.connect(_atualizar_grade)
	_atualizar_grade()


func _atualizar_grade() -> void:
	if editor == null or editor.historico == null:
		return
	var g := editor.grade
	_mat.set_shader_parameter("lado", g.lado_m)
	_mat.set_shader_parameter("origem", g.origem)
	_mat.set_shader_parameter("cor", cor)


func _process(_d: float) -> void:
	if camera == null:
		return
	var raio := snappedf(clampf(camera.distancia * 3.0, 30.0, 400.0), 10.0)
	if not is_equal_approx(_plano.size.x, raio * 2.0):
		_plano.size = Vector2.ONE * raio * 2.0
	var alvo := camera.global_position
	var piso := editor.altura_ativa() if editor else 0.0  # a grade fica no piso do andar ativo
	global_position = Vector3(alvo.x, piso + altura, alvo.z)
	_mat.set_shader_parameter("centro", Vector2(alvo.x, alvo.z))
	_mat.set_shader_parameter("raio", raio)


func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k and k.pressed and not k.echo and not k.ctrl_pressed and k.physical_keycode == KEY_G:
		visible = not visible
		get_viewport().set_input_as_handled()
