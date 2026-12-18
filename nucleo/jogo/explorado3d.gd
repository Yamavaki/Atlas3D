class_name Explorado3D
extends RefCounted
## O que já foi visto alguma vez, em 3D: uma grade de cubinhos (voxels) sobre o mapa. Cada ponto que o
## olho do token enxergou (OlhoVisao.pontos_vistos) marca o cubinho dele. A névoa mostra em cinza o que está
## marcado: o telhado e a parede de fora vistos da rua continuam cinza depois, sem regra por andar.
## Entrada: pontos do mundo. Saída: bytes (1 por cubinho, 255 = visto) e imagens para uma Texture3D.
## Só contas: quem desenha é a CamadaVisao.

const MAX_CUBOS := 4_000_000  ## no máximo ~4 MB (a grade engrossa no mapa muito grande)

var origem := Vector3.ZERO  ## canto de baixo do primeiro cubinho (m)
var lado := 1.0  ## m (x e z)
var lado_y := 0.5  ## m (altura)
var nx := 1
var ny := 1
var nz := 1
var bytes := PackedByteArray()
var versao := 0  ## sobe quando algum cubinho novo é marcado (a textura só é refeita então)
var sujas := {}  ## camadas de altura (j) com cubinho novo desde a última subida (sobe só elas)


## Grade que cobre a caixa (mundo), com os cubinhos mais finos que cabem em MAX_CUBOS.
static func cobrindo(caixa: AABB, lado_m := 1.0, lado_y_m := 0.5) -> Explorado3D:
	var e := Explorado3D.new()
	e.lado = lado_m
	e.lado_y = lado_y_m
	while true:
		e.nx = maxi(1, ceili(caixa.size.x / e.lado))
		e.nz = maxi(1, ceili(caixa.size.z / e.lado))
		e.ny = maxi(1, ceili(caixa.size.y / e.lado_y))
		if e.nx * e.ny * e.nz <= MAX_CUBOS:
			break
		e.lado *= 1.25
		e.lado_y *= 1.25
	e.origem = caixa.position
	e.bytes.resize(e.nx * e.ny * e.nz)
	return e


func tamanho() -> Vector3:
	return Vector3(nx * lado, ny * lado_y, nz * lado)


func cobre(caixa: AABB) -> bool:
	return AABB(origem, tamanho()).encloses(caixa)


func _indice(p: Vector3) -> int:
	var i := floori((p.x - origem.x) / lado)
	var j := floori((p.y - origem.y) / lado_y)
	var k := floori((p.z - origem.z) / lado)
	if i < 0 or j < 0 or k < 0 or i >= nx or j >= ny or k >= nz:
		return -1
	return (j * nz + k) * nx + i


## Marca os pontos (mundo). Devolve quantos cubinhos eram novos.
func marcar(pontos: PackedVector3Array) -> int:
	var novos := 0
	# o mesmo que _indice, por dentro do laço (chamar função por ponto custava a metade do tempo)
	var ox := origem.x
	var oy := origem.y
	var oz := origem.z
	var il := 1.0 / lado
	var ily := 1.0 / lado_y
	for p in pontos:
		var i := floori((p.x - ox) * il)
		var j := floori((p.y - oy) * ily)
		var k := floori((p.z - oz) * il)
		if i < 0 or j < 0 or k < 0 or i >= nx or j >= ny or k >= nz:
			continue
		var n := (j * nz + k) * nx + i
		if bytes[n] == 0:
			bytes[n] = 255
			novos += 1
			sujas[j] = true
	if novos > 0:
		versao += 1
	return novos


func visto(p: Vector3) -> bool:
	var n := _indice(p)
	return n >= 0 and bytes[n] != 0


func limpar() -> void:
	bytes.fill(0)
	versao += 1
	for j in ny:
		sujas[j] = true


## Uma imagem L8 (nx × nz) por camada de altura, de baixo para cima: o formato da ImageTexture3D.
func imagens() -> Array[Image]:
	var saida: Array[Image] = []
	var camada := nx * nz
	for j in ny:
		saida.append(Image.create_from_data(nx, nz, false, Image.FORMAT_L8, bytes.slice(j * camada, (j + 1) * camada)))
	sujas.clear()
	return saida


## A camada de altura j (L8, nx × nz), para subir só ela na textura.
func imagem_camada(j: int) -> Image:
	var camada := nx * nz
	return Image.create_from_data(nx, nz, false, Image.FORMAT_L8, bytes.slice(j * camada, (j + 1) * camada))
