class_name TokenEmPe
extends Node3D
## Personagem 2.5D: imagem em pé que gira só no eixo vertical, sobre uma base redonda.
## Entrada: imagem (PNG com transparência), altura_m, raio_base_m. Saída: nós visuais.
## A posição do nó é o ponto do chão onde o token está.

@export var imagem: Texture2D
@export var altura_m := 1.8
@export var raio_base_m := 0.6
@export var cor_base := Color(0.12, 0.11, 0.1)

var figura: Sprite3D


func _ready() -> void:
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
	base.material_override = mb
	base.position.y = 0.025
	add_child(base)

	if imagem == null:
		return
	figura = Sprite3D.new()
	figura.texture = imagem
	figura.pixel_size = altura_m / float(imagem.get_height())
	figura.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	figura.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	figura.shaded = true
	figura.double_sided = true
	figura.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	figura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	figura.position.y = 0.05 + altura_m * 0.5
	add_child(figura)
