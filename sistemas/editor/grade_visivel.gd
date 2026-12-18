class_name GradeVisivel
extends MeshInstance3D
## Desenha a grade do jogo no chão (um quadrado só, com as linhas feitas no shader: leve em mapa grande).
## Entrada: o lado da casa e a origem (da receita, pelo editor) e a câmera (a grade a acompanha).
## Saída: só o desenho. Tecla G mostra ou esconde. No vão da escada (furo no piso do andar) não há grade:
## dali se vê e se clica a escada embaixo (pedido do Gustavo).

@export var editor: EditorCena
@export var camera: CameraMesa
@export var cor := Color(1, 1, 1, 0.28)
@export var altura := 0.015  ## um pouco acima do piso, abaixo de tudo o mais

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, blend_mix, shadows_disabled;

uniform float lado = 1.5;
uniform vec2 origem = vec2(0.0);
uniform vec4 cor : source_color = vec4(1.0, 1.0, 1.0, 0.3);
uniform vec2 centro = vec2(0.0);
uniform float raio = 60.0;
uniform int n_tri = 0;
uniform vec2 tri[144];  // furos do piso (vão de escada) em triângulos, no mundo
uniform sampler2D profundidade : hint_depth_texture, filter_nearest;

varying vec3 mundo;

void vertex() {
	mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 q = (mundo.xz - origem) / lado;
	vec2 l = abs(fract(q - 0.5) - 0.5) / max(fwidth(q), vec2(1e-5));
	float linha = 1.0 - clamp(min(l.x, l.y), 0.0, 1.0);
	float some = 1.0 - smoothstep(raio * 0.55, raio, distance(mundo.xz, centro));
	vec2 p = mundo.xz;
	for (int i = 0; i < n_tri; i++) {
		vec2 a = tri[i * 3];
		vec2 b = tri[i * 3 + 1];
		vec2 c = tri[i * 3 + 2];
		float d1 = (p.x - b.x) * (a.y - b.y) - (a.x - b.x) * (p.y - b.y);
		float d2 = (p.x - c.x) * (b.y - c.y) - (b.x - c.x) * (p.y - c.y);
		float d3 = (p.x - a.x) * (c.y - a.y) - (c.x - a.x) * (p.y - a.y);
		bool neg = d1 < 0.0 || d2 < 0.0 || d3 < 0.0;
		bool pos = d1 > 0.0 || d2 > 0.0 || d3 > 0.0;
		if (!(neg && pos)) {
			some = 0.0;
		}
	}
	// só onde o que se vê está na altura do plano (piso do andar): sem boiar sobre vale nem riscar parede
	// (o teste de profundidade é este; no terreno quem desenha a grade é o shader do próprio terreno)
	float d = texture(profundidade, SCREEN_UV).x;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, d) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, d);
#endif
	vec4 w = INV_VIEW_MATRIX * INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float chao_y = w.y / w.w;
	if (abs(chao_y - mundo.y) > 0.12 || d >= 0.99999 && CURRENT_RENDERER == RENDERER_COMPATIBILITY) {
		some = 0.0;  // o que se vê ali não é o chão deste plano (vale, parede, céu)
	}
	ALBEDO = cor.rgb;
	ALPHA = cor.a * linha * some;
}
"""

const MAX_TRI := 48

var _mat: ShaderMaterial
var _plano: PlaneMesh
var _furos_de := NAN  ## altura cujos furos estão no shader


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
		editor.mudou.connect(func(): _furos_de = NAN)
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
	if editor and editor.historico and not is_equal_approx(piso, _furos_de):
		_furos_de = piso
		_mat.set_shader_parameter("tri", [])
		var t := triangulos_dos_furos(editor.bloqueios(), piso)
		_mat.set_shader_parameter("n_tri", floori(t.size() / 3.0))
		if not t.is_empty():
			_mat.set_shader_parameter("tri", t)
	_mat.set_shader_parameter("centro", Vector2(alvo.x, alvo.z))
	_mat.set_shader_parameter("raio", raio)
	_grade_no_terreno(Vector2(alvo.x, alvo.z), raio)


## O terreno desenha a grade nele mesmo (segue o relevo), quando o andar ativo é o térreo (ou sem casa).
func _grade_no_terreno(centro: Vector2, raio: float) -> void:
	if editor == null or editor.construtor == null:
		return
	var m := editor.construtor.material_terreno()
	if m == null:
		return
	var g := editor.grade
	var no_chao: bool = editor.andar.size() < 4 or EdicaoAndares.numero(editor.dados, editor.andar)[0] <= 1
	m.set_shader_parameter("grade_ligada", 1.0 if visible and no_chao and not editor.vendo_telhado else 0.0)
	m.set_shader_parameter("grade_lado", g.lado_m)
	m.set_shader_parameter("grade_origem", g.origem)
	m.set_shader_parameter("grade_cor", cor)
	m.set_shader_parameter("grade_centro", centro)
	m.set_shader_parameter("grade_raio", raio)


## Os furos do piso do andar na altura "piso" (vãos de escada e cômodos sem piso), em triângulos (3 pontas cada, no mundo),
## no máximo MAX_TRI.
static func triangulos_dos_furos(bl: Bloqueios, piso: float) -> PackedVector2Array:
	var saida := PackedVector2Array()
	var vistos := {}
	var lista: Array = bl.vazios_em(piso).duplicate()  # vão de mezanino: sem piso, sem grade
	for pz in bl.pisos_em(piso):
		lista.append_array(pz.furos)
	for F: PackedVector2Array in lista:
		if F.size() < 3:
			continue
		var chave := "%.2f,%.2f,%d" % [F[0].x, F[0].y, F.size()]
		if vistos.has(chave):
			continue
		vistos[chave] = true
		var idx := Geometry2D.triangulate_polygon(F)
		for k in idx:
			if saida.size() >= MAX_TRI * 3:
				return saida
			saida.append(F[k])
	return saida


func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k and k.pressed and not k.echo and not k.ctrl_pressed and k.physical_keycode == KEY_G:
		visible = not visible
		get_viewport().set_input_as_handled()
