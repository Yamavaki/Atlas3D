class_name Visao
extends RefCounted
## O que se vê (ou o que a luz alcança) a partir de um ponto: polígono de visão no plano X-Z.
## Entrada: Bloqueios, origem (m, mundo), alcance (m), máscara (VISAO ou LUZ), cota do andar.
## Saída: PackedVector2Array em volta da origem, em ordem de ângulo. Sem nós do Godot: testável sem tela.
##
## Método: raios até cada ponta de parede perto (e um pouco antes e depois dela) mais um anel de raios
## no alcance; cada raio para na primeira parede. É o mesmo cálculo para visão de token e para luz.

const ANEL := 48  ## raios do círculo do alcance (sem parede, o polígono é um círculo de 48 lados)
const OLHO := 1.6  ## m: altura do olho acima do chão
const ALVO := 1.0  ## m: do alvo atrás do morro, quanto precisa aparecer (meio corpo) para ser visto
const PASSO_MORRO := 1.0  ## m entre amostras do relevo ao longo de um raio (o terreno tem um ponto por metro)
const DESVIO := 0.0005  ## radianos: raio "raspando" cada ponta, para ver atrás do canto


## olho (m, mundo): para quem está em cima de um telhado; só tapa o que é mais alto que o olho (prédio mais
## alto, parede de torre), de qualquer andar. NAN = o andar "cota" de sempre.
static func poligono(bl: Bloqueios, origem: Vector2, alcance: float, mascara := Bloqueios.VISAO, cota := 0.0, olho := NAN) -> PackedVector2Array:
	var caixa := Rect2(origem - Vector2.ONE * alcance, Vector2.ONE * alcance * 2.0)
	var segs: Array = []
	if bl:
		segs = bl.perto(caixa, mascara, cota) if is_nan(olho) else bl.perto_acima(caixa, olho, origem, mascara)
	# pontas relativas à origem, em listas compactas (o laço de dentro é o que pesa)
	var pa := PackedVector2Array()
	var pe := PackedVector2Array()
	var angulos := PackedFloat32Array()
	var anel := ANEL * 2 if bl and bl.terreno else ANEL  # o morro corta cada raio numa distância: mais raios
	for i in anel:
		angulos.append(TAU * i / anel)
	var olho_y := olho if not is_nan(olho) else cota + OLHO
	var r2 := alcance * alcance
	for s in segs:
		var a: Vector2 = s.a - origem
		var b: Vector2 = s.b - origem
		pa.append(a)
		pe.append(b - a)
		for p in [a, b]:
			if p.length_squared() > r2:
				continue
			var ang := fposmod(p.angle(), TAU)  # mesma faixa do anel (0..TAU), senão a ordem se perde
			angulos.append(fposmod(ang - DESVIO, TAU))
			angulos.append(ang)
			angulos.append(fposmod(ang + DESVIO, TAU))
	angulos.sort()
	var cestos := _cestos(pa, pe)
	# morro: o relevo é contado só nos raios do anel (passo regular); o raio de uma ponta de parede usa o
	# menor dos dois raios do anel em volta dele (amostrar o chão em milhares de raios custava ~0,2 s)
	var morros := PackedFloat32Array()
	if bl and bl.terreno:
		for i in anel:
			morros.append(_morro(bl.terreno, origem, Vector2.from_angle(TAU * i / anel), alcance, olho_y))
	var saida := PackedVector2Array()
	var ultimo := Vector2.INF
	var ang_ant := -1.0
	for ang in angulos:
		if ang - ang_ant < 1e-6:
			continue  # pontas repetidas (paredes que se encostam)
		ang_ant = ang
		var d := Vector2.from_angle(ang)
		var t_min := alcance
		# só as paredes da fatia de ângulo do raio (numa cidade, de milhares para poucas dezenas)
		for k: int in cestos[mini(floori(ang / TAU * FATIAS), FATIAS - 1)]:
			# raio origem + t·d contra o segmento pa + u·pe (produto vetorial 2D)
			var e := pe[k]
			var den := d.x * e.y - d.y * e.x
			if absf(den) < 1e-12:
				continue
			var w := pa[k]
			var t := (w.x * e.y - w.y * e.x) / den
			if t < 0.0 or t >= t_min:
				continue
			var u := (w.x * d.y - w.y * d.x) / den
			if u >= 0.0 and u <= 1.0:
				t_min = t
		if not morros.is_empty():
			var f := ang / TAU * anel
			var i0 := floori(f) % anel
			var exato := absf(f - roundf(f)) < 1e-4
			t_min = minf(t_min, morros[roundi(f) % anel] if exato else minf(morros[i0], morros[(i0 + 1) % anel]))
		var p := origem + d * t_min
		if p.distance_squared_to(ultimo) > 1e-8:
			saida.append(p)
			ultimo = p
	return saida


const FATIAS := 720  ## fatias de ângulo do índice das paredes (meio grau cada)


## Índice das paredes por fatia de ângulo vista da origem: para cada fatia, as paredes (índice em pa/pe)
## que algum raio dela pode cruzar. Parede que passa pela origem entra em todas.
static func _cestos(pa: PackedVector2Array, pe: PackedVector2Array) -> Array:
	var cestos: Array = []
	cestos.resize(FATIAS)
	for i in FATIAS:
		cestos[i] = PackedInt32Array()
	var escala := FATIAS / TAU
	for k in pa.size():
		var a := pa[k]
		var b := a + pe[k]
		var ia := 0
		var varre := FATIAS - 1
		if a.length_squared() > 1e-10 and b.length_squared() > 1e-10:
			var aa := fposmod(a.angle(), TAU)
			var giro := wrapf(b.angle() - a.angle(), -PI, PI)
			if absf(giro) < PI - 1e-4:  # (quase meia volta: a parede passa pela origem, vai em todas)
				var ini := aa if giro >= 0.0 else fposmod(aa + giro, TAU)
				ia = floori(ini * escala)
				varre = floori((ini + absf(giro)) * escala) - ia + 1
		for j in mini(varre + 1, FATIAS):
			var c: PackedInt32Array = cestos[(ia + j) % FATIAS]
			c.append(k)
			cestos[(ia + j) % FATIAS] = c
	return cestos


## Até onde o raio (origem + t·d, no plano) vê por cima do relevo: para no primeiro ponto em que um alvo
## em pé ali (ALVO m) fica escondido atrás de um morro mais perto. O que reaparece depois (outro morro mais
## alto lá longe) não volta: o polígono é uma estrela a partir do olho.
static func _morro(t: Terreno, origem: Vector2, d: Vector2, t_max: float, olho_y: float) -> float:
	var maior := -INF  # maior inclinação (do olho) do chão já visto
	var s := PASSO_MORRO
	while s < t_max:
		var h := t.altura_em(origem + d * s)
		if (h + ALVO - olho_y) / s < maior - 1e-4:
			return s
		maior = maxf(maior, (h - olho_y) / s)
		s += PASSO_MORRO
	return t_max


## A linha de a até b está livre para a máscara (visão por padrão)?
static func ve(bl: Bloqueios, a: Vector2, b: Vector2, mascara := Bloqueios.VISAO, cota := 0.0) -> bool:
	return bl == null or not bl.cruza(a, b, mascara, cota)


## O ponto está dentro do polígono (de visão ou de luz)?
static func dentro(poli: PackedVector2Array, p: Vector2) -> bool:
	return poli.size() >= 3 and Geometry2D.is_point_in_polygon(p, poli)


## Um vê o outro? Olho a "olho" m acima do piso de cada um (andares diferentes, de fora para dentro).
## Usa Bloqueios.cruza_3d. Serve para ataque e para "quem está à vista" entre andares.
static func ve_entre(bl: Bloqueios, a: Vector2, cota_a: float, b: Vector2, cota_b: float, olho := 1.6) -> bool:
	if bl == null:
		return true
	return not bl.cruza_3d(Vector3(a.x, cota_a + olho, a.y), Vector3(b.x, cota_b + olho, b.y))


## O que o olho do token (no andar "cota", "olho" m acima do piso) vê nos outros andares pelos vãos: o
## buraco da escada, o vazio do mezanino, e fora da casa (janela, varanda). Entrada: o polígono de visão do
## próprio andar (poligono(...)) e as cotas dos andares que interessam. Saída: {cota: [polígonos]} (mundo),
## cada polígono simples; juntos são o que se vê daquele andar.
##
## Conta por projeção a partir do olho: a reta que passa pelo vão na altura da laje e desce (ou sobe) até o
## andar alvo cai numa homotetia do vão, com centro no olho. Os pisos (com os furos) dos andares do meio e os
## panos de telhado entre o olho e o alvo tapam; no andar alvo, as paredes dele cortam (polígono de visão
## dali, a partir do vão).
static func entre_andares(bl: Bloqueios, origem: Vector2, cota: float, alcance: float, proprio: PackedVector2Array, alvos: Array, olho := 1.6) -> Dictionary:
	var saida := {}
	if bl == null or proprio.size() < 3:
		return saida
	var E := cota + olho
	var niv := bl.niveis()
	for alvo in alvos:
		var L := float(alvo)
		if absf(L - cota) < 0.05:
			continue
		var abaixo := L < cota
		# r: altura de referência (a laje por onde se olha); pecas: o que se vê dela (no plano de r)
		var r := cota
		var entrada := L  # altura em que a reta entra no espaço do andar alvo
		if abaixo:
			if bl.e_chao(cota):
				saida[L] = []
				continue
			for m in niv:
				if float(m) > L + 0.05:
					entrada = float(m)
					break
		else:
			r = INF
			for m in niv:
				if float(m) > cota + 0.05:
					r = minf(r, float(m))
			if r == INF:
				continue
		var pecas: Array = [proprio]
		for m in niv:
			var mf := float(m)
			# lajes no caminho: a de referência e as do meio (abaixo: (L, cota]; acima: [r, L))
			var no_meio := (mf > L + 0.05 and mf < cota + 0.05) if abaixo else (mf > r - 0.05 and mf < L - 0.05)
			if not no_meio:
				continue
			if bl.e_chao(mf):
				continue  # chão de outra casa (no morro): não tem laje fora dela
			pecas = _menos_pisos(pecas, bl.pisos_em(mf), origem, (E - r) / (E - mf))
		# telhados entre o olho e o alvo
		var lo := minf(E, L + 0.5)
		var hi := maxf(E, L + 0.5)
		for tl in bl.telhados:
			var tira: Array = []
			for pg in tl.get("pegadas", []):
				var ym := (float(pg.y0) + float(pg.y1)) * 0.5
				if ym > lo and ym < hi and absf(E - ym) > 0.05:
					tira.append({"poli": _hom(pg.poli, origem, (E - r) / (E - ym)), "furos": []})
			if not tira.is_empty():
				pecas = _menos_pisos(pecas, tira, origem, 1.0)
		var f_alvo := (E - (L + 0.5)) / (E - r)
		var f_entra := (E - entrada) / (E - r)
		var res: Array = []
		for pc: PackedVector2Array in pecas:
			if pc.size() < 3:
				continue
			var no_alvo := _hom(pc, origem, f_alvo)
			var ent := _hom(pc, origem, f_entra)
			# paredes do andar alvo: vê-se o que a visão dali alcança a partir de baixo do olho ou do meio do vão
			var de: Array[Vector2] = [origem]
			var c := Vector2.ZERO
			for q in ent:
				c += q
			c /= ent.size()
			if Geometry2D.is_point_in_polygon(c, ent) and c.distance_to(origem) > 0.3:
				de.append(c)
			for d in de:
				var dali := poligono(bl, d, alcance * maxf(1.0, absf(f_alvo)) + 2.0, Bloqueios.VISAO, L)
				for x in Geometry2D.intersect_polygons(no_alvo, dali):
					if x.size() >= 3:
						res.append(x)
		saida[L] = res
	return saida


## Homotetia: cada ponto vai para o + (p - o) * f.
static func _hom(P: PackedVector2Array, o: Vector2, f: float) -> PackedVector2Array:
	var Q := PackedVector2Array()
	Q.resize(P.size())
	for i in P.size():
		Q[i] = o + (P[i] - o) * f
	return Q


## Tira das peças os pisos (cada um com os seus furos, que voltam), levados ao plano de referência pela
## homotetia f. Peças continuam simples (sem furo): se um piso cair inteiro dentro, a peça é partida antes.
static func _menos_pisos(pecas: Array, pisos: Array, o: Vector2, f: float) -> Array:
	for pz in pisos:
		var P := _hom(pz.poli, o, f) if not is_equal_approx(f, 1.0) else PackedVector2Array(pz.poli)
		var novas: Array = []
		for pc: PackedVector2Array in pecas:
			novas.append_array(_menos_um(pc, P, 0))
			var cw := Geometry2D.is_polygon_clockwise(pc)
			for fu in pz.get("furos", []):
				var F := _hom(fu, o, f) if not is_equal_approx(f, 1.0) else PackedVector2Array(fu)
				# só a parte do furo que cai neste piso (o furo da escada vem repetido em todos os cômodos)
				for FP in Geometry2D.intersect_polygons(F, P):
					for x in Geometry2D.intersect_polygons(pc, FP):
						if x.size() >= 3 and Geometry2D.is_polygon_clockwise(x) == cw:
							novas.append(x)
		pecas = novas
	return pecas


static func _menos_um(a: PackedVector2Array, b: PackedVector2Array, prof: int) -> Array:
	var r := Geometry2D.clip_polygons(a, b)
	var cw := Geometry2D.is_polygon_clockwise(a)
	var tem_furo := false
	for x in r:
		if Geometry2D.is_polygon_clockwise(x) != cw:
			tem_furo = true
	if not tem_furo:
		return r.filter(func(x: PackedVector2Array) -> bool: return x.size() >= 3)
	if prof >= 4:
		return r.filter(func(x: PackedVector2Array) -> bool: return x.size() >= 3 and Geometry2D.is_polygon_clockwise(x) == cw)
	# o piso caiu inteiro dentro da peça: parte a peça numa linha que passa pelo meio do piso e tira de cada metade
	var cx := Vetor2D.caixa(a).grow(1.0)
	var meio := 0.0
	for q in b:
		meio += q.x
	meio /= b.size()
	var saida: Array = []
	for lado in [Rect2(cx.position, Vector2(meio - cx.position.x, cx.size.y)), Rect2(Vector2(meio, cx.position.y), Vector2(cx.end.x - meio, cx.size.y))]:
		var R: Rect2 = lado
		var ret := PackedVector2Array([R.position, Vector2(R.end.x, R.position.y), R.end, Vector2(R.position.x, R.end.y)])
		if Geometry2D.is_polygon_clockwise(ret) != cw:
			ret.reverse()
		for metade in Geometry2D.intersect_polygons(a, ret):
			if metade.size() >= 3:
				saida.append_array(_menos_um(metade, b, prof + 1))
	return saida
