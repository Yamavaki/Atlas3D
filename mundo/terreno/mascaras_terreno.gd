class_name MascarasTerreno
extends RefCounted
## Pintura do terreno numa textura (um pixel por ponto do terreno), lida pelo shader (terreno.gdshader).
## Duas imagens RGBA: a = camadas 2..5, b = camadas 6..7. Pintar refaz só os pixels dos blocos tocados e
## manda a imagem para a placa: a malha do relevo não é refeita (pintar fica leve em mapa grande).
## Entrada: Terreno e a área (mundo). Saída: as texturas e os uniforms no material.

var _t: Terreno
var _i0 := 0  ## ponto do pixel (0, 0)
var _j0 := 0
var _img_a: Image
var _img_b: Image
var _tex_a: ImageTexture
var _tex_b: ImageTexture


## Monta as duas texturas cobrindo a área (mundo) e põe no material.
func montar(t: Terreno, area: Rect2, m: ShaderMaterial) -> void:
	_t = t
	_i0 = floori(area.position.x / t.lado)
	_j0 = floori(area.position.y / t.lado)
	var w := maxi(1, ceili(area.end.x / t.lado) - _i0 + 1)
	var h := maxi(1, ceili(area.end.y / t.lado) - _j0 + 1)
	_img_a = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	_img_b = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	_img_a.fill(Color(0, 0, 0, 0))
	_img_b.fill(Color(0, 0, 0, 0))
	for k in t.blocos():
		_escrever_bloco(k)
	_tex_a = ImageTexture.create_from_image(_img_a)
	_tex_b = ImageTexture.create_from_image(_img_b)
	m.set_shader_parameter("mascaras_a", _tex_a)
	m.set_shader_parameter("mascaras_b", _tex_b)
	m.set_shader_parameter("masc_origem", Vector2(_i0, _j0))
	m.set_shader_parameter("masc_tam", Vector2(w, h))
	m.set_shader_parameter("masc_lado", t.lado)


## Refaz os pixels dos blocos (Vector2i) com o terreno novo e manda as texturas. Sem blocos = tudo
## (ordem, visibilidade ou camada apagada mudam o que vai em cada canal).
func atualizar(t: Terreno, blocos: Array) -> void:
	_t = t
	if _img_a == null:
		return
	if blocos.is_empty():
		_img_a.fill(Color(0, 0, 0, 0))
		_img_b.fill(Color(0, 0, 0, 0))
		blocos = t.blocos()
	for k in blocos:
		_escrever_bloco(k)
	_tex_a.update(_img_a)
	_tex_b.update(_img_b)


## Valor (0..1) do canal da camada n (1..6) no ponto (i, j); para os testes.
func valor(n: int, i: int, j: int) -> float:
	var img := _img_a if n <= 4 else _img_b
	var x := i - _i0
	var y := j - _j0
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return 0.0
	var c := img.get_pixel(x, y)
	return [c.r, c.g, c.b, c.a][(n - 1) % 4]


func _escrever_bloco(k: Vector2i) -> void:
	var B := Terreno.BLOCO
	var w := _img_a.get_width()
	var h := _img_a.get_height()
	var pin := _t.mascaras_do_bloco(k)
	var canais: Array = []  ## 6 PackedByteArray (vazio = camada sem pintura ou escondida)
	for n in range(1, 7):
		var b := PackedByteArray()
		if n < mini(_t.camadas.size(), Terreno.MAX_CAMADAS) and _t.camadas[n].get("visivel", true):
			b = pin.get(String(_t.camadas[n].get("id", "")), PackedByteArray())
		canais.append(b)
	var vazio := canais.all(func(b): return b.is_empty())
	for jj in B:
		var y := k.y * B + jj - _j0
		if y < 0 or y >= h:
			continue
		for ii in B:
			var x := k.x * B + ii - _i0
			if x < 0 or x >= w:
				continue
			if vazio:
				_img_a.set_pixel(x, y, Color(0, 0, 0, 0))
				_img_b.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var p := jj * B + ii
			var v: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
			for c in 6:
				var b: PackedByteArray = canais[c]
				if not b.is_empty():
					v[c] = b[p] / 255.0
			_img_a.set_pixel(x, y, Color(v[0], v[1], v[2], v[3]))
			_img_b.set_pixel(x, y, Color(v[4], v[5], 0, 0))
