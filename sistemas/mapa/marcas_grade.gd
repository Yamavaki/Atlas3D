class_name MarcasGrade
extends RefCounted
## Casas da grade marcadas com cor (casa debaixo do mouse, destino do token, área de uma magia), pintadas
## pelo shader da grade no próprio chão: seguem o relevo, os pisos e os telhados, sem malha extra.
## Cada marca vale numa altura (y do mundo, ± FAIXA): numa casa com terreno e telhado, só o chão certo.
## Entrada: marcar(casas, cor, y). Saída: duas imagens (cor e altura) e a janela de casas que cobrem,
## que a GradeVisivel manda para os materiais. Sem regra de jogo.

const FAIXA := 0.8  ## m: a marca pinta o chão até esta distância (em altura) da altura pedida
const MAX_LADO := 128  ## casas: janela máxima das marcas

var versao := 0  ## sobe a cada mudança (quem desenha só manda a imagem quando muda)
var _marcas := {}  ## Vector2i -> [Color, y]


func limpar() -> void:
	if _marcas.is_empty():
		return
	_marcas.clear()
	versao += 1


## Marca as casas com a cor, na altura y (NAN = qualquer altura). Uma casa marcada de novo fica com a
## última cor.
func marcar(casas: Array, cor: Color, y := NAN) -> void:
	for c in casas:
		_marcas[c as Vector2i] = [cor, y]
	versao += 1


func vazio() -> bool:
	return _marcas.is_empty()


func cor_em(casa: Vector2i) -> Color:
	return _marcas[casa][0] if _marcas.has(casa) else Color(0, 0, 0, 0)


## Janela de casas (canto e tamanho) que cobre as marcas, no máximo MAX_LADO de lado.
func janela() -> Rect2i:
	if _marcas.is_empty():
		return Rect2i(0, 0, 1, 1)
	var r := Rect2i(_marcas.keys()[0], Vector2i.ONE)
	for c in _marcas:
		r = r.expand(c).expand(c + Vector2i.ONE)
	r.size = r.size.min(Vector2i(MAX_LADO, MAX_LADO))
	return r


## Imagem de cor (RGBA8, um pixel por casa da janela) e de altura (RF: y da marca; NAN vira -1e6 = qualquer).
func imagens() -> Array[Image]:
	var r := janela()
	var cor := Image.create_empty(r.size.x, r.size.y, false, Image.FORMAT_RGBA8)
	var alt := Image.create_empty(r.size.x, r.size.y, false, Image.FORMAT_RF)
	cor.fill(Color(0, 0, 0, 0))
	alt.fill(Color(-1.0e6, 0, 0))
	for c in _marcas:
		var p: Vector2i = c - r.position
		if p.x < 0 or p.y < 0 or p.x >= r.size.x or p.y >= r.size.y:
			continue
		cor.set_pixelv(p, _marcas[c][0])
		var y: float = _marcas[c][1]
		alt.set_pixelv(p, Color(-1.0e6 if is_nan(y) else y, 0, 0))
	return [cor, alt]
