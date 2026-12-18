class_name BibliotecaAssets
extends RefCounted
## Carrega os modelos dos assets (Catalogo) uma vez e devolve as malhas prontas para desenhar: cada
## superfície ganha o material_asset com o número da parte (cor por parte pela PaletaCores).
## Entrada: id do asset (ou caminho antigo) e se quer o modelo baixo. Saída: [{malha, xf}] + caixa.
## Aceita .res (malha), .glb e .tscn (cena: junta as MeshInstance3D com a posição delas).

const SHADER := preload("res://sistemas/mapa/material_asset.gdshader")
const EXTENSOES := [".res", ".tres", ".glb", ".tscn"]

static var _malhas := {}  ## "arquivo|baixo" -> {pecas: [{malha, xf}], caixa: AABB}
static var _materiais := {}  ## material de origem (id) + parte -> ShaderMaterial


## {pecas: [{malha: Mesh, xf: Transform3D}], caixa: AABB} do asset, ou {} se o arquivo não existe.
static func modelo(asset: String, baixo := false) -> Dictionary:
	var e: Dictionary = Catalogo.padrao().de(asset)
	var base := String(e.arquivo)
	var chave := "%s|%s" % [base, baixo]
	if _malhas.has(chave):
		return _malhas[chave]
	var arq := arquivo_de(base, baixo)
	if arq == "":
		_malhas[chave] = {}
		return {}
	var r := _carregar(arq)
	_malhas[chave] = r
	return r


## Caminho do arquivo que existe (o _baixo, se pedido e houver).
static func arquivo_de(base: String, baixo := false) -> String:
	for ext in EXTENSOES:
		if base.ends_with(ext) and ResourceLoader.exists(base):
			return base
	if baixo:
		for ext in EXTENSOES:
			if ResourceLoader.exists(base + "_baixo" + ext):
				return base + "_baixo" + ext
	for ext in EXTENSOES:
		if ResourceLoader.exists(base + ext):
			return base + ext
	return ""


static func esquecer() -> void:
	_malhas.clear()
	_materiais.clear()


static func _carregar(arq: String) -> Dictionary:
	var res = load(arq)
	var pecas: Array = []
	if res is Mesh:
		pecas.append({"malha": _converter(res), "xf": Transform3D.IDENTITY})
	elif res is PackedScene:
		var raiz := (res as PackedScene).instantiate()
		if raiz is Node3D:
			var lista: Array = raiz.find_children("*", "MeshInstance3D", true, false)
			if raiz is MeshInstance3D:
				lista.insert(0, raiz)
			for mi in lista:
				var m := mi as MeshInstance3D
				if m.mesh == null:
					continue
				pecas.append({"malha": _converter(m.mesh, m), "xf": _relativo(raiz, m)})
		raiz.free()
	if pecas.is_empty():
		return {}
	var caixa := AABB()
	var primeira := true
	for p in pecas:
		var c: AABB = p.xf * (p.malha as Mesh).get_aabb()
		caixa = c if primeira else caixa.merge(c)
		primeira = false
	return {"pecas": pecas, "caixa": caixa}


static func _relativo(raiz: Node, no: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = no
	while n != null and n != raiz:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


## Cópia da malha com o material_asset em cada superfície (a de origem fica como está).
static func _converter(m: Mesh, mi: MeshInstance3D = null) -> Mesh:
	var nova: Mesh = m.duplicate()
	for s in m.get_surface_count():
		var mat: Material = m.surface_get_material(s)
		if mi and mi.get_surface_override_material(s):
			mat = mi.get_surface_override_material(s)
		nova.surface_set_material(s, material(mat, mini(s, Catalogo.MAX_PARTES - 1)))
	return nova


## material_asset para a parte, copiando cor, textura, normal e aspereza do material de origem.
static func material(origem: Material, parte: int) -> ShaderMaterial:
	var chave := "%d|%d" % [origem.get_instance_id() if origem else 0, parte]
	if _materiais.has(chave):
		return _materiais[chave]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("parte", parte)
	m.set_shader_parameter("paleta", PaletaCores.padrao().textura)
	var cor := Color.WHITE
	var tex: Texture2D = null
	if origem is BaseMaterial3D:
		var b := origem as BaseMaterial3D
		cor = b.albedo_color
		tex = b.albedo_texture
		m.set_shader_parameter("aspereza", b.roughness)
		m.set_shader_parameter("metalico", b.metallic)
		if b.normal_enabled and b.normal_texture:
			m.set_shader_parameter("textura_normal", b.normal_texture)
			m.set_shader_parameter("com_normal", true)
		if b.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
			m.set_shader_parameter("corte_alfa", b.alpha_scissor_threshold)
		elif b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			m.set_shader_parameter("corte_alfa", 0.5)
	m.set_shader_parameter("cor_base", cor)
	if tex:
		m.set_shader_parameter("textura", tex)
	m.set_shader_parameter("lum_media", _lum(cor, tex))
	_materiais[chave] = m
	return m


## Luminância média da parte (textura x cor): a cor escolhida pelo mestre vira essa média.
static func _lum(cor: Color, tex: Texture2D) -> float:
	var media := Color.WHITE
	if tex:
		var img := tex.get_image()
		if img:
			img = img.duplicate()
			if img.is_compressed():
				img.decompress()
			if not img.is_compressed() and not img.is_empty():
				img.clear_mipmaps()
				img.resize(4, 4, Image.INTERPOLATE_BILINEAR)
				var soma := Color(0, 0, 0, 0)
				for y in 4:
					for x in 4:
						soma += img.get_pixel(x, y)
				media = soma / 16.0
	media = media.srgb_to_linear()  # o shader conta em linear (source_color)
	var lin := cor.srgb_to_linear()
	var c := Color(media.r * lin.r, media.g * lin.g, media.b * lin.b)
	return maxf(c.r * 0.299 + c.g * 0.587 + c.b * 0.114, 0.02)
