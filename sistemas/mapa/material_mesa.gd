class_name MaterialMesa
extends RefCounted
## Materiais de parede, piso e escada da Mesa 3D (ShaderMaterial com material_mesa.gdshader).
## Entrada: textura de cor, tinta, metros por repetição e normal (opcional). Saída: o material.
## O mesmo shader faz o recorte das paredes (RecorteParedes: a parede da frente vira um toco).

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


## Textura dos cortes das paredes (RecorteParedes): por índice de parede, a altura do corte no mundo.
static func cortes(m: Material, textura: Texture2D) -> void:
	var sm := m as ShaderMaterial
	if sm and sm.shader == SHADER:
		sm.set_shader_parameter("cortes", textura)
		sm.set_shader_parameter("com_cortes", textura != null)
