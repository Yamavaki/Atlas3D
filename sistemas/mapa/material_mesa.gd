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


## true se o material é da mesa (este shader): só esses vão para os lotes (LotesDesenho).
static func e_da_mesa(m: Material) -> bool:
	var sm := m as ShaderMaterial
	return sm != null and sm.shader == SHADER


## Textura das camadas dos lotes (LotesDesenho): por número de camada (UV2.y), 1 aparece, 0 cortada.
static func camadas(m: Material, textura: Texture2D) -> void:
	if e_da_mesa(m):
		(m as ShaderMaterial).set_shader_parameter("camadas", textura)
		(m as ShaderMaterial).set_shader_parameter("com_camadas", textura != null)
