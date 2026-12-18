class_name PaletaCores
extends RefCounted
## Paleta das cores dos objetos: cada cor usada no mapa ganha um número (1..2047) numa textura 256x8.
## O objeto desenhado em lote (MultiMesh) guarda só 4 números (um por parte) no INSTANCE_CUSTOM, que no
## Compatibility pode ter pouca precisão: inteiros até 2048 são exatos mesmo em meia precisão.
## Número 0 = sem cor (o modelo como veio). Alfa da cor = força (1 = a cor inteira).

const LARGURA := 256
const LINHAS := 8
const MAX := LARGURA * LINHAS

static var _padrao: PaletaCores

var textura: ImageTexture
var _img: Image
var _de_cor := {}  ## "rrggbbaa" -> número
var _n := 1
var _sujo := false


static func padrao() -> PaletaCores:
	if _padrao == null:
		_padrao = PaletaCores.new()
	return _padrao


func _init() -> void:
	_img = Image.create(LARGURA, LINHAS, false, Image.FORMAT_RGBA8)
	_img.fill(Color(0, 0, 0, 0))
	textura = ImageTexture.create_from_image(_img)


## Número da cor (cria se for nova). Paleta cheia: a cor mais parecida que já existe.
func indice(c: Color) -> int:
	var chave := c.to_html(true)
	if _de_cor.has(chave):
		return int(_de_cor[chave])
	if _n >= MAX:
		return _parecida(c)
	var i := _n
	_n += 1
	_de_cor[chave] = i
	_img.set_pixel(i % LARGURA, floori(i / float(LARGURA)), c)
	_sujo = true
	return i


## Os 4 números das partes de um objeto da receita (cores: {"0": "#rrggbb"}), prontos para o INSTANCE_CUSTOM.
func custom_de(cores: Variant) -> Color:
	var c := [0.0, 0.0, 0.0, 0.0]
	if typeof(cores) == TYPE_DICTIONARY:
		for k in cores:
			var p := int(k)
			if p >= 0 and p < 4 and String(cores[k]) != "":
				c[p] = float(indice(Color.from_string(String(cores[k]), Color.WHITE)))
	return Color(c[0], c[1], c[2], c[3])


## Leva as cores novas à textura (uma vez por quadro, por quem desenha).
func subir() -> void:
	if _sujo:
		_sujo = false
		textura.update(_img)


func cor(i: int) -> Color:
	return _img.get_pixel(i % LARGURA, floori(i / float(LARGURA))) if i > 0 and i < MAX else Color(0, 0, 0, 0)


func _parecida(cor_: Color) -> int:
	var melhor := 1
	var dist := INF
	for i in range(1, MAX):
		var c := cor(i)
		var d := Vector4(c.r - cor_.r, c.g - cor_.g, c.b - cor_.b, c.a - cor_.a).length_squared()
		if d < dist:
			dist = d
			melhor = i
	return melhor
