class_name TokenEmPe
extends Node3D
## Personagem 2.5D: imagem em pé que gira só no eixo vertical, sobre uma base redonda.
## Entrada: imagem (PNG com transparência), altura_m, raio_base_m. Saída: nós visuais.
## A posição do nó é o ponto do chão onde o token está.

@export var imagem: Texture2D
@export var altura_m := 1.8
@export var raio_base_m := 0.6
@export var cor_base := Color(0.12, 0.11, 0.1)
@export var cor_peao := Color(0.75, 0.62, 0.38)  ## token sem imagem vira um peão desta cor
@export var fantasma := false  ## cópia transparente (prévia de onde o token vai parar): sem sombra
const ALFA_FANTASMA := 0.45

var figura: Sprite3D


func _ready() -> void:
	_montar()
	# token não tapa a visão de outro (nem a dele mesmo): fica fora das câmeras do olho (OlhoVisao)
	for f in find_children("*", "VisualInstance3D", true, false):
		(f as VisualInstance3D).layers = OlhoVisao.CAMADA_TOKENS


func _montar() -> void:
	var base := MeshInstance3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = raio_base_m
	cil.bottom_radius = raio_base_m * 1.05
	cil.height = 0.05
	cil.radial_segments = 24
	cil.rings = 1
	base.mesh = cil
	var mb := StandardMaterial3D.new()
	mb.albedo_color = cor_base
	mb.roughness = 0.6
	_transparente(mb)
	base.material_override = mb
	base.position.y = 0.025
	if fantasma:
		base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(base)

	if imagem == null:
		_peao()
		return
	figura = Sprite3D.new()
	figura.texture = imagem
	figura.pixel_size = altura_m / float(imagem.get_height())
	figura.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	figura.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	figura.shaded = true
	figura.double_sided = true
	figura.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	figura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if fantasma else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if fantasma:
		figura.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		figura.modulate.a = ALFA_FANTASMA
	figura.position.y = 0.05 + altura_m * 0.5
	add_child(figura)


## Sem imagem: um peão simples, para o token aparecer no editor e nos testes.
func _peao() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Peao"
	var cap := CapsuleMesh.new()
	cap.radius = raio_base_m * 0.45
	cap.height = maxf(altura_m * 0.75, cap.radius * 2.0)
	cap.radial_segments = 12
	cap.rings = 4
	mi.mesh = cap
	var m := StandardMaterial3D.new()
	m.albedo_color = cor_peao
	m.roughness = 0.7
	_transparente(m)
	mi.material_override = m
	mi.position.y = 0.05 + cap.height * 0.5
	if fantasma:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _transparente(m: StandardMaterial3D) -> void:
	if not fantasma:
		return
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color.a = ALFA_FANTASMA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
