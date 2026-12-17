class_name MaterialMesa
extends RefCounted
## Materiais de parede, piso e escada da Mesa 3D (ShaderMaterial com material_mesa.gdshader).
## Entrada: textura de cor, tinta, metros por repetição e normal (opcional). Saída: o material.
## O mesmo shader faz o recorte do foco (o que está na frente do token some em volta dele).

const SHADER := preload("res://sistemas/mapa/material_mesa.gdshader")


## por_uv = true: a textura segue a UV da malha (em metros) em vez da projeção do mundo (telhados).
static func novo(cor: Texture2D, tinta: Color, metros_por_repeticao: float, normal: Texture2D = null, aspereza := 0.9, por_uv := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("por_uv", por_uv)
	m.set_shader_parameter("tinta", tinta)
	if cor:
		m.set_shader_parameter("textura_cor", cor)
	m.set_shader_parameter("escala", Vector3.ONE / maxf(metros_por_repeticao, 0.01))
	m.set_shader_parameter("aspereza", aspereza)
	if normal:
		m.set_shader_parameter("textura_normal", normal)
		m.set_shader_parameter("com_normal", true)
	return m


## Liga o recorte em volta de "ponto" (mundo), ou desliga (ligado = false).
static func focar(m: Material, ponto: Vector3, ligado: bool) -> void:
	var sm := m as ShaderMaterial
	if sm and sm.shader == SHADER:
		sm.set_shader_parameter("foco", Vector4(ponto.x, ponto.y, ponto.z, 1.0 if ligado else 0.0))
