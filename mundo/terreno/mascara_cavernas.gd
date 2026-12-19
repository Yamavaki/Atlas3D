class_name MascaraCavernas
extends RefCounted
## Onde o terreno some por causa das cavernas: uma imagem (lado LADO m por pixel) que o shader do terreno
## lê para descartar. Dois casos: onde a caverna fica no raso (o terreno está abaixo do teto dela: boca,
## caverna na superfície) o terreno some sempre; o resto da pegada some só com a caverna aberta (o foco
## dentro dela), para a câmera ver o túnel embaixo do morro.
## As pegadas de cada caverna são feitas uma vez (montar); abrir e fechar só junta imagens prontas.

const LADO := 0.5
const BORDA := 0.6  ## m além do contorno (a parede de rocha)

var origem := Vector2.ZERO
var tam := Vector2i.ZERO
var textura: ImageTexture
var _base: Image  ## o que some sempre
var _pecas := {}  ## id da caverna -> {img: Image (LA8), pos: Vector2i}
var _abertas := {}
var _img: Image


## Faz as pegadas de todas as cavernas da receita. Devolve false se não há caverna (o shader desliga).
func montar(dados: Dictionary, t: Terreno, pular := {}) -> bool:
	_pecas.clear()
	_abertas.clear()
	var caixas := {}
	var total := Rect2()
	var primeira := true
	var dados_c := {}
	for c in dados.get("construcoes", []):
		if not EdicaoCavernas.e_caverna(c) or pular.has(String(c.get("id", ""))):
			continue
		var partes := Construcoes.pegada(c)
		if partes.is_empty():
			continue
		var cx := Rect2()
		for i in partes.size():
			var r := Vetor2D.caixa(partes[i]).grow(BORDA + LADO)
			cx = r if i == 0 else cx.merge(r)
		caixas[String(c.id)] = cx
		dados_c[String(c.id)] = [c, partes]
		total = cx if primeira else total.merge(cx)
		primeira = false
	if caixas.is_empty():
		textura = null
		return false
	origem = Vector2(floorf(total.position.x / LADO), floorf(total.position.y / LADO)) * LADO
	tam = Vector2i(ceili((total.end.x - origem.x) / LADO) + 1, ceili((total.end.y - origem.y) / LADO) + 1)
	_base = Image.create(tam.x, tam.y, false, Image.FORMAT_LA8)
	for cid in dados_c:
		var c: Dictionary = dados_c[cid][0]
		var partes: Array = dados_c[cid][1]
		var cx: Rect2 = caixas[cid]
		var p0 := Vector2i(floori((cx.position.x - origem.x) / LADO), floori((cx.position.y - origem.y) / LADO))
		var n := Vector2i(ceili(cx.size.x / LADO) + 1, ceili(cx.size.y / LADO) + 1)
		var grossas: Array = []
		for P in partes:
			for q in Geometry2D.offset_polygon(P, BORDA, Geometry2D.JOIN_ROUND):
				if not Geometry2D.is_polygon_clockwise(q) == Geometry2D.is_polygon_clockwise(P):
					continue
				grossas.append(q)
		var A := Construcoes.andar_de_baixo(c)
		var rel := Relevo.de(A)
		var inv := Construcoes.xf(c).affine_inverse()
		var piso := Construcoes.cota_mundo(c, A)
		var teto := EdicaoCavernas.TETO
		for q in Planta.do_andar(A).comodos:
			teto = maxf(teto, EdicaoCavernas.teto_de(q))
		# linha a linha: os trechos de dentro da pegada (união das partes crescidas)
		var reg := RegiaoRapida.de(grossas, true, LADO * 2.0)
		var cheio := PackedByteArray()
		cheio.resize(n.x * n.y * 2)
		var bytes_raso := PackedByteArray()
		bytes_raso.resize(n.x * n.y * 2)
		for j in n.y:
			var py := origem.y + (p0.y + j) * LADO
			var iv := reg.intervalos(py)
			for k in range(0, iv.size(), 2):
				var i0 := maxi(0, ceili((iv[k] - origem.x) / LADO) - p0.x)
				var i1 := mini(n.x - 1, floori((iv[k + 1] - origem.x) / LADO) - p0.x)
				for i in range(i0, i1 + 1):
					var o := (j * n.x + i) * 2
					cheio[o] = 255
					cheio[o + 1] = 255
					var p := Vector2(origem.x + (p0.x + i) * LADO, py)
					if t and t.altura_em(p) < piso + rel.altura_em(inv * p) + teto - 0.2:
						bytes_raso[o] = 255
						bytes_raso[o + 1] = 255
		var img := Image.create_from_data(n.x, n.y, false, Image.FORMAT_LA8, cheio)
		var raso := Image.create_from_data(n.x, n.y, false, Image.FORMAT_LA8, bytes_raso)
		_base.blend_rect(raso, Rect2i(Vector2i.ZERO, n), p0)
		_pecas[cid] = {"img": img, "pos": p0}
	_compor()
	return true


## Abre (pegada inteira) as cavernas de "abertas" {id: true}. Devolve se mudou.
func abrir(abertas: Dictionary) -> bool:
	var novas := {}
	for cid in abertas:
		if _pecas.has(cid):
			novas[cid] = true
	if novas == _abertas:
		return false
	_abertas = novas
	_compor()
	return true


func aberta(cid: String) -> bool:
	return _abertas.has(cid)


## O terreno some em p (mundo)? Para os testes.
func some_em(p: Vector2) -> bool:
	if _img == null:
		return false
	var i := floori((p.x - origem.x) / LADO + 0.5)
	var j := floori((p.y - origem.y) / LADO + 0.5)
	if i < 0 or j < 0 or i >= tam.x or j >= tam.y:
		return false
	return _img.get_pixel(i, j).r > 0.5


## Leva a máscara para o material do terreno (null: desliga).
func aplicar(m: ShaderMaterial) -> void:
	if m == null:
		return
	m.set_shader_parameter("com_caverna", textura != null)
	if textura == null:
		return
	m.set_shader_parameter("mascara_caverna", textura)
	m.set_shader_parameter("cav_origem", origem)
	m.set_shader_parameter("cav_tam", Vector2(tam) * LADO)


func _compor() -> void:
	_img = _base.duplicate() as Image
	for cid in _abertas:
		var pc: Dictionary = _pecas[cid]
		var img: Image = pc.img
		_img.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), pc.pos)
	if textura == null or textura.get_size() != Vector2(_img.get_size()):
		textura = ImageTexture.create_from_image(_img)
	else:
		textura.update(_img)
