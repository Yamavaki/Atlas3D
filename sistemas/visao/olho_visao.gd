class_name OlhoVisao
extends Node3D
## Visão 3D de um token pela placa de vídeo: a cena é desenhada do olho dele para os 6 lados (um cubo,
## como a sombra de uma luz pontual) e cada pixel guarda a distância até a primeira coisa que o olho
## enxerga. A névoa (nevoa_tela.gdshader) compara a distância de cada ponto da tela com a guardada:
## se nada está na frente, o token vê. Assim parede de fora, telhado, andar de cima e de baixo, morro,
## tudo conta sem regra por andar. Só refaz quando o olho muda (OlhoVisao.olhar).
## Camadas de desenho (layers): o mundo fica na 1; tokens e prévias na CAMADA_TOKENS (não tapam a visão);
## o quadro da névoa na CAMADA_TELA (só a câmera do jogo); o quadro que mede a distância na CAMADA_PROF
## (só as câmeras do olho).

const CAMADA_TOKENS := 1 << 10
const CAMADA_TELA := 1 << 11
const CAMADA_PROF := 1 << 12
const VISTO_PELO_OLHO := 1 | CAMADA_PROF  ## o que as câmeras do olho desenham
const PERTO := 0.1
const BASE := 0.4  ## a distância vai guardada como BASE + (1 - BASE) × fração do alcance (ver SHADER_PROF)

## frente (para onde a câmera olha) e cima de cada lado do cubo: +X, -X, +Y, -Y, +Z, -Z
const LADOS := [
	[Vector3.RIGHT, Vector3.UP], [Vector3.LEFT, Vector3.UP],
	[Vector3.UP, Vector3.BACK], [Vector3.DOWN, Vector3.FORWARD],
	[Vector3.BACK, Vector3.UP], [Vector3.FORWARD, Vector3.UP],
]

const SHADER_PROF := """
shader_type spatial;
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D profundidade : hint_depth_texture, filter_nearest;
uniform float longe = 50.0;
void vertex() {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	POSITION = vec4(VERTEX.xy, 0.0, 1.0);
#else
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
#endif
}
void fragment() {
	float d = texture(profundidade, SCREEN_UV).x;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, d) * 2.0 - 1.0;
	bool vazio = d >= 0.99999;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, d);
	bool vazio = d <= 0.00001;
#endif
	vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float dist = vazio ? 1.0 : clamp(length(v.xyz / v.w) / longe, 0.0, 1.0);
	// valores baixos saem tortos na saída de cor (curva perto do preto): guarda entre BASE e 1
	ALBEDO = vec3(0.4 + 0.6 * dist);
}
"""

var resolucao := 256
var alcance := 24.0
var olho := Vector3.INF
var _vps: Array[SubViewport] = []
var _cams: Array[Camera3D] = []
var _quadro: MeshInstance3D
var _mat_prof: ShaderMaterial


func _ready() -> void:
	var env := Environment.new()
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.WHITE
	for i in 6:
		var vp := SubViewport.new()
		vp.name = "Lado%d" % i
		vp.size = Vector2i(resolucao, resolucao)
		vp.use_hdr_2d = true  # distância em ponto flutuante (sem perder precisão em 8 bits)
		vp.debug_draw = Viewport.DEBUG_DRAW_UNSHADED  # só a profundidade importa: sem luz nem sombra
		vp.positional_shadow_atlas_size = 0
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(vp)
		var cam := Camera3D.new()
		cam.fov = 90.0
		cam.keep_aspect = Camera3D.KEEP_HEIGHT
		cam.near = PERTO
		cam.far = alcance
		cam.cull_mask = VISTO_PELO_OLHO
		cam.environment = env
		vp.add_child(cam)
		_vps.append(vp)
		_cams.append(cam)
	_quadro = MeshInstance3D.new()
	_quadro.name = "QuadroDistancia"
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	q.flip_faces = true
	_quadro.mesh = q
	_quadro.extra_cull_margin = 16384.0
	_quadro.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quadro.layers = CAMADA_PROF
	_mat_prof = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER_PROF
	_mat_prof.shader = sh
	_quadro.material_override = _mat_prof
	add_child(_quadro)


## Põe o olho em "p" (mundo) e pede um desenho novo dos 6 lados (no próximo quadro). Só a distância até
## "alcance_m" conta.
func olhar(p: Vector3, alcance_m: float) -> void:
	olho = p
	alcance = alcance_m
	_mat_prof.set_shader_parameter("longe", alcance)
	for i in 6:
		var cam := _cams[i]
		cam.far = alcance
		var frente: Vector3 = LADOS[i][0]
		var cima: Vector3 = LADOS[i][1]
		cam.global_transform = Transform3D(Basis.looking_at(frente, cima), p)
		if _vps[i].size.x != resolucao:
			_vps[i].size = Vector2i(resolucao, resolucao)
		_vps[i].render_target_update_mode = SubViewport.UPDATE_ONCE


## Passa as texturas e as matrizes (mundo -> tela de cada lado) para o material da névoa.
func ligar_no(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("olho", olho)
	mat.set_shader_parameter("alcance3d", alcance)
	mat.set_shader_parameter("res_olho", float(resolucao))
	for i in 6:
		mat.set_shader_parameter("lado%d" % i, _vps[i].get_texture())
		mat.set_shader_parameter("vp%d" % i, matriz(i))


## Do mundo para o recorte (clip) da câmera do lado i.
func matriz(i: int) -> Projection:
	var cam := _cams[i]
	return cam.get_camera_projection() * Projection(cam.global_transform.affine_inverse())


## Lado do cubo que olha na direção d (o eixo maior manda), na ordem de LADOS.
static func lado_de(d: Vector3) -> int:
	var a := d.abs()
	if a.x >= a.y and a.x >= a.z:
		return 0 if d.x > 0.0 else 1
	if a.y >= a.z:
		return 2 if d.y > 0.0 else 3
	return 4 if d.z > 0.0 else 5


## Pontos (mundo) que o olho enxergou no último desenho: lê os 6 lados da placa (chamar um quadro depois do
## olhar) e, a cada "passo" pixels, põe o ponto a que a distância guardada chega naquela direção. Só a
## primeira coisa vista em cada direção entra (o que está atrás não). O céu (nada até o alcance) fica de fora.
func pontos_vistos(amostras := 64) -> PackedVector3Array:
	var saida := PackedVector3Array()
	for i in 6:
		saida.append_array(pontos_do_lado(i, amostras))
	return saida


## O mesmo de pontos_vistos, só de um lado do cubo (para espalhar a leitura por vários quadros).
func pontos_do_lado(i: int, amostras := 64) -> PackedVector3Array:
	var saida := PackedVector3Array()
	var img := _vps[i].get_texture().get_image()
	if img == null or img.is_empty():
		return saida
	# só n × n pontos interessam: diminui na placa de pixels antes de converter e ler (nativo, rápido)
	var n := mini(amostras, img.get_width())
	img.resize(n, n, Image.INTERPOLATE_NEAREST)
	img.convert(Image.FORMAT_RF)
	var dados := img.get_data().to_float32_array()
	var dirs := _direcoes(i, n)
	for k in dados.size():
		var g := dados[k]
		if g >= 0.999 or g < BASE - 0.01:
			continue  # céu (nada até o alcance) ou imagem vazia (sem placa de vídeo)
		var dist := (g - BASE) / (1.0 - BASE) * alcance
		var d := dirs[k]
		saida.append(olho + d * dist)
		if dist > 1.0:
			saida.append(olho + d * (dist - 0.4))  # um pouco antes: superfície vista de raspão não fica com furos
	return saida


var _dirs_cache := {}  ## "lado/n" -> direções (uma por pixel, já normalizadas)


func _direcoes(i: int, n: int) -> PackedVector3Array:
	var chave := "%d/%d" % [i, n]
	if _dirs_cache.has(chave):
		return _dirs_cache[chave]
	var base: Basis = Basis.looking_at(LADOS[i][0], LADOS[i][1])
	var dirs := PackedVector3Array()
	dirs.resize(n * n)
	for a in n:
		var v := (a + 0.5) / n
		for b in n:
			var u := (b + 0.5) / n
			dirs[a * n + b] = (base * Vector3(u * 2.0 - 1.0, 1.0 - v * 2.0, -1.0)).normalized()
	_dirs_cache[chave] = dirs
	return dirs


## Distância (m) guardada no lado i na direção d (lê a imagem da placa: só para testes e medidas).
func distancia_na_direcao(d: Vector3) -> float:
	var i := lado_de(d)
	var c := matriz(i) * Vector4(olho.x + d.x, olho.y + d.y, olho.z + d.z, 1.0)
	var uv := Vector2(c.x / c.w * 0.5 + 0.5, 0.5 - c.y / c.w * 0.5)
	var img := _vps[i].get_texture().get_image()
	var px := Vector2i(clampi(int(uv.x * img.get_width()), 0, img.get_width() - 1), clampi(int(uv.y * img.get_height()), 0, img.get_height() - 1))
	return (img.get_pixel(px.x, px.y).r - BASE) / (1.0 - BASE) * alcance
