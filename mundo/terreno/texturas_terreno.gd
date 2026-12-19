class_name TexturasTerreno
extends RefCounted
## Texturas das camadas do terreno: cada camada pode ter uma textura (base da BibliotecaTexturas), o
## tamanho dela em metros e o giro. As cores da camada tingem a textura (a textura entra com a luz média
## dela tirada: uma grama cinza clara vira a cor que a camada pedir).
## Entrada: camadas do Terreno e o lado da textura (512 no baixo, 1024 nos outros). Saída: um
## Texture2DArray (uma fatia por textura usada, repetidas uma vez só) e os uniforms do terreno.gdshader.

const METROS_PADRAO := 4.0
const PASTA := "res://assets/proprios/texturas/"
## Textura de cada material quando a camada não diz (camada com "textura": "" fica sem textura).
const DO_MATERIAL := {"grama": "chao_grama", "terra": "chao_terra", "areia": "chao_areia", "neve": "chao_neve",
	"lama": "chao_lama", "musgo": "chao_musgo", "calcamento": "pedras"}

static var _imagens := {}  ## "base|lado" -> [Image com mipmaps, luz média]


## Base (caminho sem "_cor.png") da textura da camada; "" = sem textura.
static func base_da_camada(cm: Dictionary) -> String:
	if cm.has("textura"):
		return String(cm.textura) if cm.textura is String else ""
	var nome: String = DO_MATERIAL.get(String(cm.get("material", "grama")), "")
	return PASTA + nome if nome != "" else ""


static func metros(cm: Dictionary) -> float:
	var v: Variant = cm.get("metros")
	return maxf(0.25, float(v)) if v is float or v is int else METROS_PADRAO


static func giro(cm: Dictionary) -> float:
	var v: Variant = cm.get("giro")
	return float(v) if v is float or v is int else 0.0


## Põe as texturas das camadas no material (sampler "texturas" e indice/escala/giro/luz por camada).
## Só refaz o Texture2DArray se o conjunto de texturas mudou (mudar tamanho ou giro é só uniform).
## n = quantas camadas o shader tem (o terreno 7; a pintura das formas 4, no material_mesa).
static func aplicar(m: ShaderMaterial, camadas: Array, lado: int, n := Terreno.MAX_CAMADAS) -> void:
	var fatias: Array = []  ## bases, na ordem das fatias
	var indice := PackedInt32Array()
	var escala := PackedFloat32Array()
	var giros := PackedFloat32Array()
	var luz := PackedFloat32Array()
	for k in n:
		var cm: Dictionary = camadas[k] if k < camadas.size() else {}
		var base := base_da_camada(cm) if not cm.is_empty() else ""
		var img: Array = _imagem(base, lado) if base != "" else []
		if img.is_empty():
			indice.append(-1)
			luz.append(1.0)
		else:
			if not base in fatias:
				fatias.append(base)
			indice.append(fatias.find(base))
			luz.append(float(img[1]))
		escala.append(1.0 / metros(cm) if not cm.is_empty() else 0.25)
		giros.append(deg_to_rad(giro(cm)) if not cm.is_empty() else 0.0)
	var chave := str([fatias, lado])
	if not m.has_meta("texturas") or String(m.get_meta("texturas")) != chave:
		m.set_meta("texturas", chave)
		var arr: Texture2DArray = null
		if not fatias.is_empty():
			var imgs: Array[Image] = []
			for b in fatias:
				imgs.append(_imagem(String(b), lado)[0] as Image)
			arr = Texture2DArray.new()
			arr.create_from_images(imgs)
		m.set_shader_parameter("texturas", arr)
	m.set_shader_parameter("tex_indice", indice)
	m.set_shader_parameter("tex_escala", escala)
	m.set_shader_parameter("tex_giro", giros)
	m.set_shader_parameter("tex_luz", luz)


## [imagem RGBA8 lado×lado com mipmaps, luz média (linear)] da textura; [] se não há arquivo.
static func _imagem(base: String, lado: int) -> Array:
	var chave := "%s|%d" % [base, lado]
	if _imagens.has(chave):
		return _imagens[chave]
	var img: Image = null
	var nomes: Array = [base + "_cor512", base + "_cor"] if lado <= 512 else [base + "_cor", base + "_cor512"]
	for n in nomes:
		for ext in [".png", ".jpg"]:
			if img == null and ResourceLoader.exists(n + ext):
				var tex: Texture2D = load(n + ext)
				img = tex.get_image() if tex else null
	var saida: Array = []
	if img != null:
		img = img.duplicate()
		if img.is_compressed():
			img.decompress()
		img.clear_mipmaps()
		img.convert(Image.FORMAT_RGBA8)
		if img.get_width() != lado or img.get_height() != lado:
			img.resize(lado, lado, Image.INTERPOLATE_BILINEAR)
		img.generate_mipmaps()
		var media := img.duplicate() as Image
		media.resize(16, 16, Image.INTERPOLATE_TRILINEAR)  # usa os mipmaps: média de verdade
		var soma := 0.0
		for y in 16:
			for x in 16:
				var c := media.get_pixel(x, y).srgb_to_linear()
				soma += (c.r + c.g + c.b) / 3.0
		saida = [img, maxf(0.05, soma / 256.0)]
	_imagens[chave] = saida
	return saida


## Esquece as imagens guardadas (textura nova na pasta).
static func esquecer() -> void:
	_imagens.clear()
