class_name GradeVisivel
extends MeshInstance3D
## Grade do jogo na tela. Três jeitos (EditorCena.grade_guia):
## - "chao": desenhada no próprio chão (terreno, pisos, degraus, telhados andáveis), seguindo relevo e
##   andares, sem malha extra (o shader de cada material desenha: grade.gdshaderinc). Vão de escada e
##   cômodo sem piso ficam sem grade sozinhos (não há chão ali).
## - "mouse": um plano guia na altura do chão debaixo do mouse (sobe e desce com o relevo e os andares).
##   Sem terreno no mapa, fora das casas não há chão desenhado: aí vale um plano no piso do andar ativo.
## - "fixa": um plano guia numa altura fixa do mundo (EditorCena.grade_altura, 0 = nível do mar do mapa).
## O plano guia é um quadrado só, com as linhas no shader, e some atrás do que estiver na frente dele.
## Entrada: editor (lado, origem, jeito, altura) e câmera. Saída: só o desenho. Tecla G mostra ou esconde.

@export var editor: EditorCena
@export var camera: CameraMesa
@export var cor := Color(1, 1, 1, 0.28)
@export var altura := 0.015  ## o plano fica um pouco acima da altura pedida

const JEITOS := ["chao", "mouse", "fixa"]

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, blend_mix, shadows_disabled;

uniform float lado = 1.5;
uniform vec2 origem = vec2(0.0);
uniform vec4 cor : source_color = vec4(1.0, 1.0, 1.0, 0.3);
uniform vec2 centro = vec2(0.0);
uniform float raio = 60.0;
uniform sampler2D profundidade : hint_depth_texture, filter_nearest;

varying vec3 mundo;

void vertex() {
	mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// distância da câmera até o que está desenhado neste pixel
float distancia_da_cena(vec2 uv, mat4 inv_proj) {
	float d = texture(profundidade, uv).x;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv, d) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, d);
#endif
	vec4 v = inv_proj * vec4(ndc, 1.0);
	return length(v.xyz / v.w);
}

void fragment() {
	vec2 q = (mundo.xz - origem) / lado;
	vec2 l = abs(fract(q - 0.5) - 0.5) / max(fwidth(q), vec2(1e-5));
	float linha = 1.0 - clamp(min(l.x, l.y), 0.0, 1.0);
	float some = 1.0 - smoothstep(raio * 0.55, raio, distance(mundo.xz, centro));
	some *= 1.0 - smoothstep(0.12, 0.3, max(fwidth(q).x, fwidth(q).y));  // longe demais: some (sem chiado)
	// atrás de algo (morro, parede, piso acima do plano): não aparece
	if (distancia_da_cena(SCREEN_UV, INV_PROJECTION_MATRIX) < length(VERTEX) - 0.05) {
		some = 0.0;
	}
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


func _process(_d: float) -> void:
	if camera == null or editor == null or editor.historico == null:
		return
	var raio := snappedf(clampf(camera.distancia * 3.0, 30.0, 400.0), 10.0)
	var alvo := camera.global_position
	var centro := Vector2(alvo.x, alvo.z)
	var jeito := editor.grade_guia
	var g := editor.grade
	# no chão: os materiais desenham; o plano guia some
	var no_chao := visible and jeito == "chao"
	for m in (editor.construtor.materiais_do_chao() if editor.construtor else []):
		m.set_shader_parameter("grade_ligada", 1.0 if no_chao else 0.0)
		if no_chao:
			m.set_shader_parameter("grade_lado", g.lado_m)
			m.set_shader_parameter("grade_origem", g.origem)
			m.set_shader_parameter("grade_cor", cor)
			m.set_shader_parameter("grade_centro", centro)
			m.set_shader_parameter("grade_raio", raio)
	var y := editor.grade_altura
	if jeito == "chao":
		# sem terreno não há malha de chão fora das casas: o plano fica no piso do andar ativo
		if editor.construtor and editor.construtor.material_terreno() != null:
			mesh = null
			return
		y = editor.altura_ativa()
	elif jeito == "mouse":
		y = altura_sob_mouse(get_viewport().get_mouse_position(), y)
	mesh = _plano
	if not is_equal_approx(_plano.size.x, raio * 2.0):
		_plano.size = Vector2.ONE * raio * 2.0
	global_position = Vector3(alvo.x, y + altura, alvo.z)
	_mat.set_shader_parameter("lado", g.lado_m)
	_mat.set_shader_parameter("origem", g.origem)
	_mat.set_shader_parameter("cor", cor)
	_mat.set_shader_parameter("centro", centro)
	_mat.set_shader_parameter("raio", raio)


## Altura do primeiro chão (terreno ou piso de andar que aparece) que o raio do mouse acerta; sem nada,
## "padrao". Com o mouse em cima do painel, fica a última.
var _ultima := 0.0
func altura_sob_mouse(tela: Vector2, padrao: float) -> float:
	if get_viewport().gui_get_hovered_control() != null:
		return _ultima
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return padrao
	var o := cam.project_ray_origin(tela)
	var d := cam.project_ray_normal(tela)
	var melhor := INF
	var y := padrao
	var bl := editor.bloqueios()
	var t := editor.construtor.terreno() if editor.construtor else null
	if t and typeof(editor.dados.get("terreno")) == TYPE_DICTIONARY:
		var hit = t.raio(o, d)
		if hit != null:
			melhor = o.distance_to(hit)
			y = (hit as Vector3).y
	for cota in bl.niveis():
		if float(cota) > editor.altura_ativa() + 0.01:
			continue  # andar de cima cortado: não aparece
		var p = RaioTela.no_plano(cam, tela, float(cota))
		if p == null:
			continue
		var dist := o.distance_to(p)
		if dist < melhor and bl.tem_piso(Vector2(p.x, p.z), float(cota)):
			melhor = dist
			y = float(cota)
	_ultima = y
	return y


func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k and k.pressed and not k.echo and not k.ctrl_pressed and k.physical_keycode == KEY_G:
		visible = not visible
		get_viewport().set_input_as_handled()
