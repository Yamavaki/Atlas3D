class_name BibliotecaTexturas
extends RefCounted
## As texturas que um material pode usar: cada "<nome>_cor.(jpg|png)" das pastas (com _cor512 e _normal
## do lado, se houver). A receita guarda a base (caminho sem "_cor.jpg"), como o ConstrutorMapa lê.
## Entrada: as pastas. Saída: [{base, nome, pasta, arquivo}] e miniaturas (cache).

const PASTAS := [["res://assets/proprios/texturas", "Próprias"], ["res://assets/terceiros/texturas", "Pacotes"],
	["user://texturas", "Minhas"]]
const LADO_MINI := 40

static var _lista: Array = []
static var _minis := {}  ## base -> ImageTexture


static func lista(recarregar := false) -> Array:
	if not _lista.is_empty() and not recarregar:
		return _lista
	_lista = []
	for p in PASTAS:
		var vistos := {}
		var da_pasta: Array = []
		if not DirAccess.dir_exists_absolute(String(p[0])):
			continue
		for f in DirAccess.get_files_at(String(p[0])):
			var nome := f.trim_suffix(".import")  # jogo exportado: só o .import fica na pasta
			for ext in ["_cor.jpg", "_cor.png"]:
				if nome.ends_with(ext):
					var base := String(p[0]).path_join(nome.trim_suffix(ext))
					if not vistos.has(base):
						vistos[base] = true
						da_pasta.append({"base": base, "nome": nome.trim_suffix(ext).replace("_", " ").capitalize(),
							"pasta": p[1], "arquivo": String(p[0]).path_join(nome)})
		da_pasta.sort_custom(func(a, b): return String(a.nome) < String(b.nome))
		_lista.append_array(da_pasta)
	return _lista


static func de(base: String) -> Dictionary:
	for t in lista():
		if t.base == base:
			return t
	return {}


## Miniatura da textura (40 px, com a tinta por cima), para listas e botões.
static func miniatura(base: String, tinta := Color.WHITE) -> Texture2D:
	var chave := "%s|%s" % [base, tinta.to_html(false)]
	if _minis.has(chave):
		return _minis[chave]
	var img: Image = null
	for arq in [base + "_cor512.jpg", base + "_cor512.png", String(de(base).get("arquivo", ""))]:
		if arq != "" and ResourceLoader.exists(arq):
			var tex: Texture2D = load(arq)
			img = tex.get_image() if tex else null
			break
	if img == null:
		img = Image.create(LADO_MINI, LADO_MINI, false, Image.FORMAT_RGB8)
		img.fill(Color.WHITE)
	else:
		img = img.duplicate()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGB8)
		img.resize(LADO_MINI, LADO_MINI, Image.INTERPOLATE_BILINEAR)
	if tinta != Color.WHITE:
		for y in img.get_height():
			for x in img.get_width():
				img.set_pixel(x, y, img.get_pixel(x, y) * tinta)
	var tex_mini := ImageTexture.create_from_image(img)
	_minis[chave] = tex_mini
	return tex_mini
