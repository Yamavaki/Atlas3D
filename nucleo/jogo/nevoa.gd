class_name Nevoa
extends RefCounted
## Névoa de guerra e luz pintada numa grade fina sobre o mapa (texels de "passo" metros).
## Entrada: polígonos de visão (Visao) e de luz (Luz). Saída: bytes prontos para virar textura:
##   visivel   (1 byte por texel): 255 = visto agora
##   explorado (1 byte por texel): 255 = já foi visto alguma vez (guarda entre atualizações)
##   luz       (3 bytes por texel): cor da luz pintada (nível baixo), já com a queda e as paredes
##   coberto   (1 byte por texel): 255 = dentro de casa, debaixo de laje ou telhado (nível baixo: sem
##             sombra do sol, o sol não entra ali)
## Só contas: quem desenha é a CamadaVisao. Preencher é por faixas (scanline), barato mesmo em mapa grande.

const LADO_MAX := 2048  ## textura no máximo 2048 × 2048

var origem := Vector2.ZERO  ## canto do mapa (m)
var passo := 0.25  ## metros por texel
var largura := 1
var altura := 1
var visivel := PackedByteArray()
var explorado := PackedByteArray()
var luz := PackedByteArray()
var coberto := PackedByteArray()
## Outros andares que o token vê pelos vãos (Visao.entre_andares): [{cota, vis: Image, exp: Image}] (L8, do
## mesmo tamanho). Pintados com Image.fill_rect por faixa: rápido mesmo com o vão projetado ficando grande.
var camadas: Array = []


## Grade que cobre a caixa (com folga), com o texel mais fino que cabe em LADO_MAX.
static func cobrindo(caixa: Rect2, passo_m := 0.25, folga := 4.0) -> Nevoa:
	var n := Nevoa.new()
	var c := caixa.grow(folga)
	n.passo = maxf(passo_m, maxf(c.size.x, c.size.y) / LADO_MAX)
	n.origem = c.position
	n.largura = maxi(1, ceili(c.size.x / n.passo))
	n.altura = maxi(1, ceili(c.size.y / n.passo))
	n.visivel.resize(n.largura * n.altura)
	n.explorado.resize(n.largura * n.altura)
	n.luz.resize(n.largura * n.altura * 3)
	n.coberto.resize(n.largura * n.altura)
	return n


## Uma névoa da mesma grade, só com luz e coberto (para pintar em outro núcleo e trocar depois).
func irma() -> Nevoa:
	var n := Nevoa.new()
	n.passo = passo
	n.origem = origem
	n.largura = largura
	n.altura = altura
	n.luz.resize(largura * altura * 3)
	n.coberto.resize(largura * altura)
	return n


## Marca o que fica debaixo de laje ou telhado (polígonos no mundo).
func pintar_coberto(poligonos: Array) -> void:
	coberto.fill(0)
	for poli in poligonos:
		_preencher(poli, func(i: int, _p: Vector2) -> void:
			coberto[i] = 255)


func imagem_coberto() -> Image:
	return Image.create_from_data(largura, altura, false, Image.FORMAT_L8, coberto)


## Troca o que está visível agora (e soma ao explorado).
func ver(poligonos: Array) -> void:
	var todas: Array = []
	for poli in poligonos:
		todas.append_array(faixas(poli))
	ver_faixas(todas)


## O mesmo de ver, com as faixas já contadas (faixas(), que pode rodar em outro núcleo).
func ver_faixas(lista: Array) -> void:
	# pinta faixas inteiras numa imagem (fill_rect é nativo): texel por texel levava ~7 ms por passo
	var vis := Image.create_empty(largura, altura, false, Image.FORMAT_L8)
	var expl := Image.create_from_data(largura, altura, false, Image.FORMAT_L8, explorado)
	for f in lista:
		var r := Rect2i(f.y, f.x, f.z - f.y + 1, 1)
		vis.fill_rect(r, Color.WHITE)
		expl.fill_rect(r, Color.WHITE)
	visivel = vis.get_data()
	explorado = expl.get_data()


## Pinta uma camada de outro andar: vis = só o de agora; expl (o explorado daquele andar) soma.
func ver_camada(vis: Image, expl: Image, poligonos: Array) -> void:
	var todas: Array = []
	for poli in poligonos:
		todas.append_array(faixas(poli))
	ver_camada_faixas(vis, expl, todas)


func ver_camada_faixas(vis: Image, expl: Image, lista: Array) -> void:
	vis.fill(Color.BLACK)
	for f in lista:
		var r := Rect2i(f.y, f.x, f.z - f.y + 1, 1)
		vis.fill_rect(r, Color.WHITE)
		expl.fill_rect(r, Color.WHITE)


func imagem_vazia() -> Image:
	return Image.create_empty(largura, altura, false, Image.FORMAT_L8)


## Visível agora no andar "cota" (camada 0 = o andar do token, nas outras pelos vãos)?
func visivel_na_camada(cota: float, p: Vector2) -> bool:
	for c in camadas:
		if absf(float(c.cota) - cota) < 0.05:
			var t := texel(p)
			return _dentro(t) and (c.vis as Image).get_pixel(t.x, t.y).r > 0.5
	return false


func esquecer() -> void:
	explorado.fill(0)
	visivel.fill(0)


## Pinta a luz das fontes: luzes = Luz.da_receita(...), poligonos = Luz.poligonos(...).
func pintar_luz(luzes: Array, poligonos: Dictionary) -> void:
	luz.fill(0)
	for l in luzes:
		var poli: PackedVector2Array = poligonos.get(l.id, PackedVector2Array())
		var cor: Color = l.cor
		var forca := clampf(float(l.energia) / 2.0, 0.2, 2.0)
		var centro: Vector2 = l.p
		var alcance := float(l.alcance)
		_preencher(poli, func(i: int, p: Vector2) -> void:
			var q := Luz.queda(p.distance_to(centro), alcance) * forca
			var j := i * 3
			luz[j] = mini(255, luz[j] + int(cor.r * q * 255.0))
			luz[j + 1] = mini(255, luz[j + 1] + int(cor.g * q * 255.0))
			luz[j + 2] = mini(255, luz[j + 2] + int(cor.b * q * 255.0)))


func texel(p: Vector2) -> Vector2i:
	return Vector2i(floori((p.x - origem.x) / passo), floori((p.y - origem.y) / passo))


func visivel_em(p: Vector2) -> bool:
	var t := texel(p)
	return _dentro(t) and visivel[t.y * largura + t.x] > 0


func explorado_em(p: Vector2) -> bool:
	var t := texel(p)
	return _dentro(t) and explorado[t.y * largura + t.x] > 0


func luz_em(p: Vector2) -> Color:
	var t := texel(p)
	if not _dentro(t):
		return Color.BLACK
	var j := (t.y * largura + t.x) * 3
	return Color8(luz[j], luz[j + 1], luz[j + 2])


func imagem_visivel() -> Image:
	return Image.create_from_data(largura, altura, false, Image.FORMAT_L8, visivel)


func imagem_explorado() -> Image:
	return Image.create_from_data(largura, altura, false, Image.FORMAT_L8, explorado)


func imagem_luz() -> Image:
	return Image.create_from_data(largura, altura, false, Image.FORMAT_RGB8, luz)


func _dentro(t: Vector2i) -> bool:
	return t.x >= 0 and t.y >= 0 and t.x < largura and t.y < altura


## Faixas de texels dentro do polígono: [Vector3i(linha, x0, x1)]. Só lê a grade (origem, passo, tamanho):
## pode rodar em outro núcleo. Cada aresta é vista uma vez (cai nas linhas que cruza); antes cada linha
## olhava todas as arestas (polígono de visão de 60 m: centenas de linhas × centenas de arestas).
func faixas(poli: PackedVector2Array) -> Array[Vector3i]:
	var saida: Array[Vector3i] = []
	var n := poli.size()
	if n < 3:
		return saida
	var caixa := Rect2(poli[0], Vector2.ZERO)
	for p in poli:
		caixa = caixa.expand(p)
	var y0 := maxi(0, floori((caixa.position.y - origem.y) / passo))
	var y1 := mini(altura - 1, ceili((caixa.end.y - origem.y) / passo))
	if y1 < y0:
		return saida
	var cortes: Array = []
	cortes.resize(y1 - y0 + 1)
	for i in cortes.size():
		cortes[i] = []  # Array (referência): PackedFloat32Array dentro de Array é cópia e o append se perdia
	var ip := 1.0 / passo
	for k in n:
		var a := poli[k]
		var b := poli[(k + 1) % n]
		if is_equal_approx(a.y, b.y):
			continue
		var lo := minf(a.y, b.y)
		var hi := maxf(a.y, b.y)
		# linhas cujo centro z = origem + (ty + 0,5) × passo fica em [lo, hi)
		var t0 := maxi(y0, ceili((lo - origem.y) * ip - 0.5))
		var t1 := mini(y1, ceili((hi - origem.y) * ip - 0.5) - 1)
		var inv := (b.x - a.x) / (b.y - a.y)
		for ty in range(t0, t1 + 1):
			var z := origem.y + (ty + 0.5) * passo
			(cortes[ty - y0] as Array).append(a.x + (z - a.y) * inv)
	for i in cortes.size():
		var c: Array = cortes[i]
		if c.size() < 2:
			continue
		c.sort()
		var ty := y0 + i
		for j in range(0, c.size() - 1, 2):
			var x0 := maxi(0, ceili((c[j] - origem.x) * ip - 0.5))
			var x1 := mini(largura - 1, floori((c[j + 1] - origem.x) * ip - 0.5))
			if x1 >= x0:
				saida.append(Vector3i(ty, x0, x1))
	return saida


func _faixas(poli: PackedVector2Array) -> Array[Vector3i]:
	return faixas(poli)


## Chama faz(índice, centro do texel) para cada texel cujo centro está dentro do polígono.
func _preencher(poli: PackedVector2Array, faz: Callable) -> void:
	var n := poli.size()
	if n < 3:
		return
	var caixa := Rect2(poli[0], Vector2.ZERO)
	for p in poli:
		caixa = caixa.expand(p)
	var y0 := maxi(0, floori((caixa.position.y - origem.y) / passo))
	var y1 := mini(altura - 1, ceili((caixa.end.y - origem.y) / passo))
	for ty in range(y0, y1 + 1):
		var z := origem.y + (ty + 0.5) * passo
		var cortes: Array[float] = []
		for k in n:
			var a := poli[k]
			var b := poli[(k + 1) % n]
			if (a.y <= z and b.y > z) or (b.y <= z and a.y > z):
				cortes.append(a.x + (z - a.y) / (b.y - a.y) * (b.x - a.x))
		cortes.sort()
		var linha := ty * largura
		for c in range(0, cortes.size() - 1, 2):
			var x0 := maxi(0, ceili((cortes[c] - origem.x) / passo - 0.5))
			var x1 := mini(largura - 1, floori((cortes[c + 1] - origem.x) / passo - 0.5))
			for tx in range(x0, x1 + 1):
				faz.call(linha + tx, Vector2(origem.x + (tx + 0.5) * passo, z))
