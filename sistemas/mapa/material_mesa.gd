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


## Leva os campos do material da receita (EdicaoMateriais.CAMPOS) aos uniforms: muda na hora, sem refazer
## malha (o editor de materiais mexe aqui enquanto o mestre arrasta). A textura fica com quem chama.
static func aplicar(m: Material, d: Dictionary) -> void:
	if not e_da_mesa(m):
		return
	var sm := m as ShaderMaterial
	var p := EdicaoMateriais.com_padrao(d)
	sm.set_shader_parameter("tinta", Color.from_string(String(p.tinta), Color.WHITE))
	sm.set_shader_parameter("escala", Vector3.ONE / maxf(float(p.metros_por_repeticao), 0.01))
	var rep: Array = p.repeticao
	sm.set_shader_parameter("repeticao", Vector2(float(rep[0]), float(rep[1])))
	sm.set_shader_parameter("giro", deg_to_rad(float(p.giro)))
	var des: Array = p.deslocamento
	sm.set_shader_parameter("deslocamento", Vector2(float(des[0]), float(des[1])))
	sm.set_shader_parameter("aspereza", float(p.aspereza))
	sm.set_shader_parameter("forca_normal", float(p.relevo))
	sm.set_shader_parameter("brilho", float(p.brilho))
	sm.set_shader_parameter("contraste", float(p.contraste))
	sm.set_shader_parameter("saturacao", float(p.saturacao))
	sm.set_shader_parameter("matiz", deg_to_rad(float(p.matiz)))
	sm.set_shader_parameter("com_ajustes", EdicaoMateriais.tem_ajustes(p))
	var c2 := String(d.get("cor2", ""))
	sm.set_shader_parameter("com_cor2", c2 != "")
	if c2 != "":
		sm.set_shader_parameter("cor2", Color.from_string(c2, Color.WHITE))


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
