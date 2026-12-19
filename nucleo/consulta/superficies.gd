class_name Superficies
extends RefCounted
## Grade de superfícies (como a do Baldur's Gate 3): em cada casa da grade, a lista dos chãos onde se fica
## em pé, de baixo para cima (terreno, piso de andar, degrau de escada, telhado), as ligações de cada chão
## com os chãos das 8 casas vizinhas e a região (o pedaço do mapa ligado a ele andando).
## Entrada: Bloqueios (paredes, pisos, escadas, telhados e terreno) e a Grade. Saída: chaos(casa),
## no_em(casa, y), ligacoes(no), regiao(no), ligados(a, b).
## Não vai na receita: refaz-se quando os Bloqueios mudam (ou invalidar(caixa) num pedaço). Calcula sob
## demanda, em pedaços de PEDACO x PEDACO casas. Um "nó" é Vector3i(casa.x, casa.y, índice do chão na casa).
## Não sabe de regra de sistema nem de tamanho de token (token grande confere as casas que ocupa).

const PEDACO := 16
const MESMO := 0.05  ## m: chãos mais perto que isto na mesma casa são um só
const FOLGA_AREA := 16.0  ## m: sem terreno, a área andável é a das construções com esta folga
const VIZINHAS := Caminho.VIZINHAS
const SEM := Vector3i(0, 0, -1)  ## nó nenhum
const MAX_INCLINACAO_TELHADO := 50.0  ## graus: pano mais íngreme que isso não se anda (torre, cone)
const PULO := 0.7  ## m: passa do andar (terraço, varanda, janela de sótão) para o telhado rente, e volta

var bl: Bloqueios
var grade: Grade
## Casas onde há chão (fora: beira do mapa). Com terreno, a área dele; sem, a das construções com folga.
var area := Rect2i()
var _niveis: Array = []  ## Bloqueios.niveis() (guardado: pergunta-se em toda casa)
var _pedacos := {}  ## Vector2i (pedaço) -> {Vector2i (casa): [chão]}
var _ligacoes := {}  ## nó -> [nó]
var _regioes := {}  ## nó -> int
var _n_regioes := 0
var _completas := {}  ## região -> true: percorrida inteira
var _enchendo := -1  ## região sendo percorrida aos poucos (-1: nenhuma)
var _fila: Array[Vector3i] = []
var _fila_i := 0
var _degraus := {}  ## casa -> [{y, escada, construcao}] (montado uma vez)
var _cadeias: Array = []  ## por escada: [[casa, y, tolerância], ...] do pé ao topo
var _cadeias_em := {}  ## casa -> [índice da cadeia]: as escadas que passam pela casa
var _pulos := {}  ## nó -> [nó]: ligações pela escada (cada cadeia resolvida quando uma casa dela é perguntada)
var _cadeia_feita := {}  ## índice da cadeia -> true


static func de(bloqueios: Bloqueios, g: Grade) -> Superficies:
	var s := Superficies.new()
	s.bl = bloqueios
	s.grade = g
	s.area = s._area()
	s._niveis = bloqueios.niveis()
	s._montar_escadas()
	return s


# ------------------------------------------------------------------ chãos
## Os chãos da casa, de baixo para cima: [{y (m, mundo), tipo ("terreno", "piso", "degrau", "telhado"),
## andar (cota do andar; no telhado o andar de baixo dele; no terreno NAN), construcao (id ou ""),
## escada (id, só no degrau), livre (m até o chão de cima; INF no último)}].
func chaos(casa: Vector2i) -> Array:
	var k := pedaco_de(casa)
	if not _pedacos.has(k):
		_pedacos[k] = {}
	var pd: Dictionary = _pedacos[k]
	if not pd.has(casa):
		pd[casa] = _calcular(casa)
	return pd[casa]


func pedaco_de(casa: Vector2i) -> Vector2i:
	return Vector2i(floori(float(casa.x) / PEDACO), floori(float(casa.y) / PEDACO))


## O chão da casa mais perto da altura y (até "tolerancia" m): o nó, ou SEM.
func no_em(casa: Vector2i, y: float, tolerancia := 0.3) -> Vector3i:
	var lista := chaos(casa)
	var melhor := -1
	var dist := tolerancia
	for i in lista.size():
		var d := absf(float(lista[i].y) - y)
		if d <= dist:
			dist = d
			melhor = i
	return SEM if melhor < 0 else Vector3i(casa.x, casa.y, melhor)


## O chão de um nó ({} para SEM ou nó que não existe).
func chao(no: Vector3i) -> Dictionary:
	if no.z < 0:
		return {}
	var lista := chaos(Vector2i(no.x, no.y))
	return lista[no.z] if no.z < lista.size() else {}


## Esquece o que foi calculado nos pedaços que tocam a caixa (mundo) e nos vizinhos deles (as ligações
## olham uma casa para o lado). As regiões são refeitas inteiras na próxima pergunta.
func invalidar(caixa: Rect2) -> void:
	var a := pedaco_de(grade.casa_de(caixa.position)) - Vector2i.ONE
	var b := pedaco_de(grade.casa_de(caixa.end)) + Vector2i.ONE
	for j in range(a.y, b.y + 1):
		for i in range(a.x, b.x + 1):
			_pedacos.erase(Vector2i(i, j))
	var x0 := a.x * PEDACO
	var x1 := (b.x + 1) * PEDACO
	var y0 := a.y * PEDACO
	var y1 := (b.y + 1) * PEDACO
	for no: Vector3i in _ligacoes.keys():
		if no.x >= x0 - 1 and no.x <= x1 and no.y >= y0 - 1 and no.y <= y1:
			_ligacoes.erase(no)
	_regioes.clear()
	_completas.clear()
	_n_regioes = 0
	_enchendo = -1
	_fila = []
	_pulos.clear()
	_cadeia_feita.clear()


## Cópia para outros Bloqueios que só mudaram dentro da caixa (porta abriu): fica o que foi calculado
## longe dela (pedaços, ligações, escadas); a caixa e as regiões são refeitas. Só na linha principal, sem
## conta desta rodando noutro núcleo (os pedaços enchem sob demanda).
func para(novo: Bloqueios, caixa: Rect2) -> Superficies:
	var s := Superficies.new()
	s.bl = novo
	s.grade = grade
	s.area = area
	s._niveis = _niveis
	s._degraus = _degraus
	s._cadeias = _cadeias
	s._cadeias_em = _cadeias_em
	s._pedacos = _pedacos.duplicate()
	s._ligacoes = _ligacoes.duplicate()
	s.invalidar(caixa)
	return s


func _calcular(casa: Vector2i) -> Array:
	if not area.has_point(casa):
		return []
	var p := grade.centro(casa)
	var lista: Array = []
	if bl.terreno and bl.terreno_andavel(p):
		_por(lista, {"y": bl.chao_em(p), "tipo": "terreno", "andar": NAN, "construcao": ""})
	# com terreno só há piso dentro das casas (caixa dos pisos); sem, o andar mais baixo é chão em todo lugar
	if bl.terreno == null or bl.piso_perto(p, 0.01):
		for n in _niveis:
			var cota := float(n)
			if not bl.tem_piso(p, cota) or bl.na_escada(p, cota):
				continue
			var pz := bl.piso_em(p, cota)
			var ch := {"y": cota, "tipo": "piso", "andar": cota, "construcao": String(pz.get("construcao", ""))}
			if pz.has("relevo"):  # chão de caverna: sobe e desce como o terreno
				ch.y = cota + Bloqueios.altura_relevo(pz, p)
				ch["relevo"] = true
			_por(lista, ch)
	for d in _degraus.get(casa, []):
		_por(lista, {"y": float(d.y), "tipo": "degrau", "andar": bl.andar_de(float(d.y)), "construcao": d.construcao, "escada": d.escada})
	var tl := bl.telhado_pano(p)
	if not tl.is_empty():
		_por(lista, {"y": float(tl.y), "tipo": "telhado", "andar": bl.andar_sob(float(tl.y)), "construcao": tl.construcao})
	if not bl.topos.is_empty():
		_por_topos(lista, p)
	if lista.size() > 1:
		lista.sort_custom(func(a, b): return float(a.y) < float(b.y))
	for i in lista.size():
		lista[i].livre = float(lista[i + 1].y) - float(lista[i].y) if i + 1 < lista.size() else INF
	return lista


## Mesa, cadeira, caixote (Bloqueios.topos): o tampo vira chão da casa (se cobre o centro dela ou se o
## objeto pequeno está nela) e tapa o chão onde o objeto está (não se fica debaixo da mesa). Andar e casa
## são os do chão tapado. Sobe-se como degrau (Bloqueios.DEGRAU): cadeira do chão, mesa pela cadeira.
func _por_topos(lista: Array, p: Vector2) -> void:
	var lado := grade.lado_m
	var achados := bl.topos_em(p, Rect2(p - Vector2(lado, lado) * 0.5, Vector2(lado, lado)))
	if achados.is_empty():
		return
	achados.sort_custom(func(a, b): return float(a.y) < float(b.y))
	for t in achados:
		var y0 := float(t.y0)
		var y := float(t.y)
		var andar := NAN
		var construcao := ""
		for i in range(lista.size() - 1, -1, -1):
			var c: Dictionary = lista[i]
			if c.tipo == "objeto" or float(c.y) < y0 - 0.15 or float(c.y) >= y - MESMO:
				continue
			andar = float(c.andar)
			construcao = String(c.construcao)
			lista.remove_at(i)
		_por(lista, {"y": y, "tipo": "objeto", "andar": andar, "construcao": construcao, "objeto": t.id})


## Põe o chão na lista, a não ser que já haja um na mesma altura (o piso vence o telhado rente: terraço).
func _por(lista: Array, c: Dictionary) -> void:
	for o in lista:
		if absf(float(o.y) - float(c.y)) < MESMO:
			return
	lista.append(c)


func _area() -> Rect2i:
	var r := Rect2()
	if bl.terreno:
		r = bl.area_terreno
	else:
		var tem := false
		for s in bl.segmentos:
			var cx := Rect2(s.a, Vector2.ZERO).expand(s.b)
			r = cx if not tem else r.merge(cx)
			tem = true
		for tl in bl.telhados:
			r = tl.caixa if not tem else r.merge(tl.caixa)
			tem = true
		r = r.grow(FOLGA_AREA) if tem else Rect2(-Vector2.ONE * FOLGA_AREA, Vector2.ONE * FOLGA_AREA * 2.0)
	var a := grade.casa_de(r.position)
	var b := grade.casa_de(r.end)
	return Rect2i(a, b - a + Vector2i.ONE)


# ------------------------------------------------------------------ escadas
## Degraus por casa e a cadeia de cada escada (pé, degraus, topo), como o Caminho anda nela.
func _montar_escadas() -> void:
	for lg in bl.ligacoes:
		var cp := Caminho.saida_da_escada(bl, grade, lg, false)
		var ct := Caminho.saida_da_escada(bl, grade, lg, true)
		# o pé pode estar no terreno (escada de fora) e o topo no telhado (escada de mão): tolerância maior
		var cadeia: Array = [[cp, float(lg.cota_pe), Bloqueios.DEGRAU + 0.1]]
		for d in Caminho.casas_da_escada(grade, lg):
			if d.casa == cp or d.casa == ct:
				continue
			if not _degraus.has(d.casa):
				_degraus[d.casa] = []
			_degraus[d.casa].append({"y": float(d.cota), "escada": String(lg.id), "construcao": String(lg.get("construcao", ""))})
			cadeia.append([d.casa, float(d.cota), MESMO])
		cadeia.append([ct, float(lg.cota_topo), PULO])
		for c in cadeia:
			if not _cadeias_em.has(c[0]):
				_cadeias_em[c[0]] = []
			if not _cadeias_em[c[0]].has(_cadeias.size()):
				_cadeias_em[c[0]].append(_cadeias.size())
		_cadeias.append(cadeia)


## Liga os nós das escadas que passam pela casa (só elas: numa cidade, resolver todas de uma vez custava
## centenas de ms no primeiro clique).
func _resolver_pulos(casa: Vector2i) -> void:
	for i: int in _cadeias_em.get(casa, []):
		if _cadeia_feita.has(i):
			continue
		_cadeia_feita[i] = true
		var cadeia: Array = _cadeias[i]
		var nos: Array = []
		for c in cadeia:
			var no := no_em(c[0], c[1], c[2])
			if no != SEM:
				nos.append(no)
			elif nos.size() > 0 and c == cadeia[-1]:
				nos = []  # o topo não tem onde chegar: a escada não liga nada (como no Caminho)
		for k in range(1, nos.size()):
			_pular(nos[k - 1], nos[k])
			_pular(nos[k], nos[k - 1])


func _pular(a: Vector3i, b: Vector3i) -> void:
	if not _pulos.has(a):
		_pulos[a] = []
	if not _pulos[a].has(b):
		_pulos[a].append(b)


# ------------------------------------------------------------------ ligações
## Os chãos vizinhos para onde se vai num passo a partir do nó (8 casas em volta e a escada).
func ligacoes(no: Vector3i) -> Array:
	if _ligacoes.has(no):
		return _ligacoes[no]
	_resolver_pulos(Vector2i(no.x, no.y))
	var saida: Array = []
	var A := chao(no)
	if not A.is_empty() and A.tipo != "degrau":
		var casa := Vector2i(no.x, no.y)
		for dv: Vector2i in VIZINHAS:
			var b := casa + dv
			var lista := chaos(b)
			for j in lista.size():
				if lista[j].tipo != "degrau" and passa(casa, A, b, lista[j]):
					saida.append(Vector3i(b.x, b.y, j))
	for o in _pulos.get(no, []):
		saida.append(o)
	_ligacoes[no] = saida
	return saida


## Dá para dar um passo do chão A (na casa a) para o chão B (na casa vizinha b)? Regras por par de tipos:
## no mesmo andar, sem parede no meio (nem espremido na diagonal); no terreno, degrau ou encosta; entre
## terreno, piso e telhado, a diferença de um degrau (ou do pulo, para o telhado) sem parede na altura do corpo.
func passa(a: Vector2i, A: Dictionary, b: Vector2i, B: Dictionary) -> bool:
	var ya: float = A.y
	var yb: float = B.y
	if A.tipo == "piso" and B.tipo == "piso":
		if A.has("relevo") or B.has("relevo"):  # caverna: rampa e degrau como no terreno, paredes do andar
			return absf(float(A.andar) - float(B.andar)) < MESMO and Bloqueios.sobe(grade.centro(a), ya, grade.centro(b), yb) \
				and Caminho.pode_passo(bl, grade, a, b, 1, float(A.andar))
		return absf(ya - yb) < MESMO and Caminho.pode_passo(bl, grade, a, b, 1, ya)
	if A.tipo == "terreno" and B.tipo == "terreno":
		var pa := grade.centro(a)
		var pb := grade.centro(b)
		return Bloqueios.sobe(pa, ya, pb, yb) and (bl.sem_pecas(pa, pb) or _corpo_passa(a, ya, b, yb))
	if A.tipo == "telhado" and B.tipo == "telhado":
		return _passo_telhado(a, ya, b, yb)
	var limite := PULO if A.tipo == "telhado" or B.tipo == "telhado" else Bloqueios.DEGRAU
	return absf(ya - yb) <= limite and _corpo_passa(a, ya, b, yb)


## Entre alturas diferentes (terreno, andar, telhado): só barra a parede que sobe até a altura do corpo (a
## parede baixa do puxado fica debaixo do beiral; a do sobrado, sem porta, barra).
func _corpo_passa(a: Vector2i, ya: float, b: Vector2i, yb: float) -> bool:
	var pa := grade.centro(a)
	var pb := grade.centro(b)
	return not bl.cruza_3d(Vector3(pa.x, ya + 0.8, pa.y), Vector3(pb.x, yb + 0.8, pb.y), Bloqueios.MOV, true)


## De uma casa do telhado para a vizinha: não muito íngreme e sem parede de andar mais alto no meio (a parede
## do sobrado que sobe do telhado do puxado).
func _passo_telhado(a: Vector2i, h1: float, b: Vector2i, h2: float) -> bool:
	var dist := grade.centro(a).distance_to(grade.centro(b))
	return absf(h2 - h1) <= dist * tan(deg_to_rad(MAX_INCLINACAO_TELHADO)) + 0.01 and _corpo_passa(a, h1, b, h2)


# ------------------------------------------------------------------ regiões
## A região do nó: chãos com o mesmo número estão ligados andando (escadas contam). -1 para SEM.
## A primeira pergunta numa região percorre ela inteira (depois é de graça). Para não travar a tela num
## mapa grande, quem pode esperar usa preparar() + avancar() aos poucos e ligados_se_souber().
func regiao(no: Vector3i) -> int:
	if chao(no).is_empty():
		return -1
	if _enchendo >= 0:
		avancar(INF)  # termina a que está pela metade (pode ser a deste nó)
	if not _regioes.has(no):
		preparar(no)
		avancar(INF)
	return int(_regioes[no])


## Dá para ir de um nó ao outro andando? (sem A*: as regiões respondem na hora "não há caminho")
func ligados(a: Vector3i, b: Vector3i) -> bool:
	var ra := regiao(a)
	return ra >= 0 and ra == regiao(b)


## 1 = ligados, 0 = não, -1 = ainda não se sabe (a região de nenhum dos dois foi percorrida inteira).
func ligados_se_souber(a: Vector3i, b: Vector3i) -> int:
	for x in [a, b]:
		if _regioes.has(x) and _completas.has(_regioes[x]):
			return 1 if _regioes.get(a, -1) == _regioes.get(b, -2) else 0
	return -1


## Começa a percorrer a região do nó (se ainda não se sabe e não há outra pela metade).
func preparar(no: Vector3i) -> void:
	if _enchendo >= 0 or _regioes.has(no) or chao(no).is_empty():
		return
	_enchendo = _n_regioes
	_n_regioes += 1
	_regioes[no] = _enchendo
	_fila = [no]
	_fila_i = 0


## Anda a região que está sendo percorrida por até "usec" microssegundos. true = acabou (ou não havia).
func avancar(usec: float) -> bool:
	if _enchendo < 0:
		return true
	var t0 := Time.get_ticks_usec()
	while _fila_i < _fila.size():
		var atual: Vector3i = _fila[_fila_i]
		_fila_i += 1
		for o: Vector3i in ligacoes(atual):
			if not _regioes.has(o):
				_regioes[o] = _enchendo
				_fila.append(o)
		if Time.get_ticks_usec() - t0 > usec:
			return false
	_completas[_enchendo] = true
	_enchendo = -1
	_fila = []
	return true


## Quantos nós (chãos) há nos pedaços já calculados (medida).
func calculados() -> int:
	var n := 0
	for k in _pedacos:
		for casa in _pedacos[k]:
			n += (_pedacos[k][casa] as Array).size()
	return n
