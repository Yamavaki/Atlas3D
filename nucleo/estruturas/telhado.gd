class_name Telhado
extends RefCounted
## Geometria do telhado, sem malha: as peças que aparecem (polígono + plano), os oitões e a altura num
## ponto. Quem faz a malha é MalhaEstrutura; quem testa linha de visão é Bloqueios.
##
## Modelo (plano da Etapa 5): o telhado é uma lista de alas. Cada ala é um polígono convexo apoiado numa
## altura (base_m, no espaço da construção: a altura do topo das paredes). Cada lado é água (o telhado
## sobe a partir dele) ou oitão (parede em triângulo). A altura num ponto da ala é o perfil aplicado à
## distância até a água mais próxima; o telhado é, em cada ponto, a ala mais alta. Empate fica com a
## ala que vem primeiro na lista.
##
## Ala na receita:
##   {id, contorno: [[x, z], ...], base_m, tipo: "quatro"|"duas"|"meia"|"plano"|"cone"|"cupula"|
##    "mansarda"|"abobada", inclinacao_graus, beiral_m, perfil: "reta"|"mansarda"|"arco"|"sino",
##    altura_max_m (acima da base), oitoes: [lados], lado (meia-água), material,
##    inclinacoes: {"lado": graus} (perfil reto: água com inclinação própria; a cumeeira sai do meio),
##    saia_m, saia_material ("" = a parede do andar; "vidro"): faixa em pé no contorno, de base - saia_m até
##    a base (lanternim, as bochechas da água-furtada)}
##    janela: {lado, largura_m, altura_m} (água-furtada: janela na frente, no lado "lado", que é oitão)}
## Telhado na receita: {id, material, alas: [...], auto, chamines: [{id, p: [x, z], tam_m, altura_m}],
##    furos: [{id, contorno: [[x, z], ...]}] (abertura no telhado: claraboia, telhado quebrado)}
## O contorno é a face de fora das paredes; o beiral passa dele e continua descendo.

const TIPOS := ["quatro", "duas", "meia", "plano", "cone", "cupula", "mansarda", "abobada"]
const PERFIS := ["reta", "mansarda", "arco", "sino"]
const INCLINACAO := 35.0
const BEIRAL := 0.4
const ESPESSURA := 0.12  ## espessura do telhado (testeira e forro)
const PLANO_ALTURA := 0.2  ## telhado plano fica esta altura acima da base (laje)
const MIN_AREA := 0.0004  ## pano menor que 2 cm x 2 cm é descartado
const EPS := 0.001
const FAIXAS := 8  ## faixas de um perfil curvo (arco, sino)


## Uma ala pronta para as contas.
class Ala:
	var indice := 0
	var id := ""
	var P := PackedVector2Array()  # contorno (anti-horário)
	var E := PackedVector2Array()  # contorno com o beiral
	var base := 0.0
	var beiral := 0.0
	var aguas: Array[int] = []
	var oitoes: Array[int] = []
	var n: Array[Vector2] = []  # normal de cada lado, para dentro
	var k: Array[float] = []  # P[i]·n[i]: d_i(p) = p·n[i] - k[i]
	var nos: Array[Vector2] = []  # perfil: (distância da água, altura acima da base)
	var material := ""
	var saia := 0.0  # ala em pé sobre o telhado (lanternim, água-furtada): o beiral não esconde o de baixo
	var d_topo := 0.0
	var pecas: Array = []  # peças da ala sozinha (antes de recortar pelas outras)

	func d(i: int, p: Vector2) -> float:
		return p.dot(n[i]) - k[i]


# ------------------------------------------------------------------ consulta
## Peças que aparecem do telhado: [{poli, plano: Vector3(c0, cx, cz) (altura = c0 + cx*x + cz*z),
## ala (índice), lado (água ou -1), uv: {e, n, k, d0, v0, esc}, material}]. Polígonos podem ser côncavos.
static func pecas(telhado: Dictionary, faixas := FAIXAS) -> Array:
	var alas := alas_de(telhado, faixas)
	return sem_furos(visiveis(alas), telhado)


## Tira das peças os furos do telhado (claraboia, telhado quebrado).
static func sem_furos(vis: Array, telhado: Dictionary) -> Array:
	var furos := furos_de(telhado)
	if furos.is_empty():
		return vis
	var saida: Array = []
	for pc: Dictionary in vis:
		var polis: Array = [pc.poli]
		for F: PackedVector2Array in furos:
			polis = _menos(polis, F)
		for poli: PackedVector2Array in polis:
			var nova := pc.duplicate()
			nova.poli = poli
			saida.append(nova)
	return saida


## Contornos (anti-horário) dos furos do telhado.
static func furos_de(telhado: Dictionary) -> Array:
	var saida: Array = []
	for f in telhado.get("furos", []):
		var P := PackedVector2Array()
		for q in f.get("contorno", []):
			P.append(Vector2(float(q[0]), float(q[1])))
		if P.size() >= 3:
			if Vetor2D.area(P) < 0.0:
				P.reverse()
			saida.append(P)
	return saida


## Janelas na frente das águas-furtadas: [{a, b (lado da frente), centro: Vector2, n (para fora),
## largura, y0, y1}] (espaço da construção). A janela fica na saia da frente, subindo pelo oitão.
static func janelas(telhado: Dictionary) -> Array:
	var saida: Array = []
	var alas: Array = []
	for a in telhado.get("alas", []):
		var j: Dictionary = a.get("janela", {})
		if j.is_empty():
			continue
		var A := _ala(a, 1, "")
		if A == null:
			continue
		var i := int(j.get("lado", 0))
		if i < 0 or i >= A.P.size():
			continue
		var pa := A.P[i]
		var pb := A.P[(i + 1) % A.P.size()]
		var larg := minf(float(j.get("largura_m", 0.9)), pa.distance_to(pb) - 0.3)
		if larg < 0.2:
			continue
		var saia := float(a.get("saia_m", 0.0))
		var y0 := A.base - saia + 0.2
		# o peitoril fica acima do telhado de baixo na frente (o pé da saia)
		if alas.is_empty():
			alas = alas_de(telhado)
		var ala_pronta: Ala = null
		for B: Ala in alas:
			if B.id == A.id:
				ala_pronta = B
		var L := maxf(pa.distance_to(pb), 0.001)
		var alto := float(j.get("altura_m", 1.0))
		var y1 := minf(y0 + alto, A.base + 0.5)
		# a janela cabe no oitão da frente: os cantos de cima ficam embaixo das águas da própria ala
		# (oitão estreito: a janela estreita até ficar com pelo menos 0,5 m de altura)
		while larg >= 0.3:
			var c0 := pa.lerp(pb, 0.5 - larg * 0.5 / L)
			var c1 := pa.lerp(pb, 0.5 + larg * 0.5 / L)
			var y0c := y0
			y1 = minf(y0 + alto, A.base + 0.5)
			if ala_pronta:
				for q: Vector2 in [c0, c1, (pa + pb) * 0.5]:
					var hq := _altura_das_outras(alas, ala_pronta, q)
					if not is_nan(hq):
						y0c = maxf(y0c, hq + 0.15)
				for q: Vector2 in [c0, c1]:
					var hp := altura_em(ala_pronta.pecas, q + A.n[i] * 0.05)
					if not is_nan(hp):
						y1 = minf(y1, hp - 0.08)
			y1 = minf(y1, y0c + alto)
			if y1 - y0c >= 0.5:
				y0 = y0c
				break
			larg -= 0.1
		if larg < 0.3 or y1 - y0 < 0.3:
			continue
		saida.append({"a": pa, "b": pb, "centro": (pa + pb) * 0.5, "n": -A.n[i], "largura": larg, "y0": y0, "y1": y1})
	return saida


## As alas do telhado prontas (com as peças de cada uma).
static func alas_de(telhado: Dictionary, faixas := FAIXAS) -> Array:
	var saida: Array = []
	var mat_padrao := String(telhado.get("material", "telhado"))
	for a in telhado.get("alas", []):
		var A := _ala(a, faixas, mat_padrao)
		if A:
			A.indice = saida.size()
			for pc: Dictionary in A.pecas:
				pc.ala = A.indice
			saida.append(A)
	return saida


## Recorta as peças de cada ala onde outra ala é mais alta.
static func visiveis(alas: Array) -> Array:
	var saida: Array = []
	for A: Ala in alas:
		for pc: Dictionary in A.pecas:
			var polis: Array = [pc.poli]
			var cp: Vector3 = pc.plano
			for B: Ala in alas:
				if B == A:
					continue
				var limiar := EPS if B.indice > A.indice else -EPS
				var caixa_p := Vetor2D.caixa(pc.poli)
				for q: Dictionary in B.pecas:
					if not Vetor2D.caixa(q.poli).intersects(caixa_p):
						continue
					var cq: Vector3 = q.plano
					var w := Vector2(cq.y - cp.y, cq.z - cp.z)
					# onde B (peça q) fica mais alta que a peça: w·p + (cq.x - cp.x) >= limiar
					var S := corta(q.poli, -w, (cq.x - cp.x) - limiar)
					if B.saia > 0.01 and A.saia <= 0.01:
						# o beiral da ala em pé passa por cima do telhado de baixo sem esconder o que fica embaixo
						var dentro := Geometry2D.intersect_polygons(S, B.P)
						S = dentro[0] if dentro.size() > 0 else PackedVector2Array()
					if absf(Vetor2D.area(S)) < MIN_AREA:
						continue
					polis = _menos(polis, S)
					if polis.is_empty():
						break
				if polis.is_empty():
					break
			for poli: PackedVector2Array in polis:
				var nova := pc.duplicate()
				nova.poli = poli
				saida.append(nova)
	return saida


## Altura do telhado no ponto (espaço da construção), ou NAN fora dele.
static func altura_em(pecas_vis: Array, p: Vector2) -> float:
	var h := NAN
	for pc: Dictionary in pecas_vis:
		if Vetor2D.caixa(pc.poli, 0.001).has_point(p) and Geometry2D.is_point_in_polygon(p, pc.poli):
			var y := altura_plano(pc.plano, p)
			h = y if is_nan(h) else maxf(h, y)
	return h


static func altura_plano(c: Vector3, p: Vector2) -> float:
	return c.x + c.y * p.x + c.z * p.y


## Oitões de cada ala: [{a, b (o lado, na face de fora), n (para dentro), base, fora, dentro, espessura,
## ala}]. "fora" e "dentro" são trechos [{t0, t1, h0, h1}] (t de 0 a 1 ao longo de a-b) da altura do
## telhado da própria ala na face de fora e na de dentro; cada trecho vira um quadrilátero desde a base.
static func oitoes(alas: Array, espessura_parede := 0.2) -> Array:
	var saida: Array = []
	for A: Ala in alas:
		for i in A.oitoes:
			var a := A.P[i]
			var b := A.P[(i + 1) % A.P.size()]
			var ni := A.n[i]
			var fora := _perfil_no_lado(A, a + ni * EPS, b + ni * EPS)
			var dentro := _perfil_no_lado(A, a + ni * espessura_parede, b + ni * espessura_parede)
			if fora.is_empty():
				continue
			saida.append({"a": a, "b": b, "n": ni, "base": A.base, "fora": fora, "dentro": dentro, "espessura": espessura_parede, "ala": A.indice})
	return saida


## Altura da ala ao longo do segmento a-b: [{t0, t1, h0, h1}] (t de 0 a 1), só onde passa da base.
static func _perfil_no_lado(A: Ala, a: Vector2, b: Vector2) -> Array:
	var saida: Array = []
	var L := a.distance_to(b)
	if L < EPS:
		return saida
	for pc: Dictionary in A.pecas:
		for linha in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a, b]), pc.poli):
			if linha.size() < 2:
				continue
			var p0: Vector2 = linha[0]
			var p1: Vector2 = linha[linha.size() - 1]
			var t0 := (p0 - a).dot(b - a) / (L * L)
			var t1 := (p1 - a).dot(b - a) / (L * L)
			if t1 < t0:
				var x := t0
				t0 = t1
				t1 = x
				var y := p0
				p0 = p1
				p1 = y
			if t1 - t0 < 1e-4:
				continue
			var h0 := altura_plano(pc.plano, p0)
			var h1 := altura_plano(pc.plano, p1)
			if maxf(h0, h1) > A.base + 0.01:
				saida.append({"t0": t0, "t1": t1, "h0": h0, "h1": h1})
	saida.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x.t0) < float(y.t0))
	return saida


## Base mais baixa das alas (a altura onde o telhado começa), ou INF sem alas.
static func base_min(telhado: Dictionary) -> float:
	var m := INF
	for a in telhado.get("alas", []):
		m = minf(m, float(a.get("base_m", 0)))
	return m


## Saias das alas: [{a, b (lado do contorno), y0, y1, material ("" = parede), pe: PackedVector2Array [(t, y)]
## (o pé da faixa de a (t=0) a b (t=1): a altura do telhado das outras alas embaixo, entre y0 e y1; reta
## entre as amostras), vidro_de (só saia de vidro: altura onde a mureta acaba e o vidro começa)}]
## (espaço da construção). O pé segue o telhado de baixo: a saia não fica pendurada nem atravessa o forro.
static func saias(telhado: Dictionary) -> Array:
	var saida: Array = []
	var alas := alas_de(telhado)
	var por_id := {}
	for A: Ala in alas:
		por_id[A.id] = A
	for a in telhado.get("alas", []):
		var s := float(a.get("saia_m", 0.0))
		if s <= 0.01 or not por_id.has(String(a.get("id", ""))):
			continue
		var A: Ala = por_id[String(a.get("id", ""))]
		var y0 := A.base - s
		var vidro := String(a.get("saia_material", "")) == "vidro"
		# o telhado das outras alas como aparece (o encontro de duas alas também dobra a linha do pé)
		var vis_outras := visiveis(alas.filter(func(B: Ala) -> bool: return B != A))
		for i in A.P.size():
			var pa := A.P[i]
			var pb := A.P[(i + 1) % A.P.size()]
			var pe := _pe_da_saia(vis_outras, alas, A, pa, pb, y0, A.base)
			var lado := {"a": pa, "b": pb, "y0": y0, "y1": A.base, "pe": pe,
				"material": String(a.get("saia_material", ""))}
			if vidro:
				# mureta do telhado de baixo até um pouco acima do ponto mais alto do pé neste lado
				var pe_max := y0
				for q in pe:
					pe_max = maxf(pe_max, q.y)
				lado["vidro_de"] = maxf(minf(pe_max + MURETA, A.base - 0.25), y0)
			saida.append(lado)
	return saida


const MURETA := 0.18  ## mureta embaixo do vidro do lanternim, acima do telhado


## O pé de uma saia no lado a-b: amostras (t, y) da altura do telhado de baixo (peças visíveis das outras
## alas), presa entre y0 e y1. As amostras caem nas bordas das peças (entre elas a altura varia em linha reta).
static func _pe_da_saia(vis: Array, alas: Array, A: Ala, a: Vector2, b: Vector2, y0: float, y1: float) -> PackedVector2Array:
	var L := a.distance_to(b)
	var ts: Array[float] = [0.0, 1.0]
	if L > EPS:
		for pc: Dictionary in vis:
			for linha in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a, b]), pc.poli):
				for q: Vector2 in linha:
					ts.append(clampf((q - a).dot(b - a) / (L * L), 0.0, 1.0))
	ts.sort()
	var pe := PackedVector2Array()
	for t in ts:
		if not pe.is_empty() and t - pe[pe.size() - 1].x < 1e-4:
			continue
		var h := _altura_das_outras(alas, A, a.lerp(b, t))  # = a peça visível, sem errar na borda dela
		pe.append(Vector2(t, clampf(h, y0, y1) if not is_nan(h) else y0))
	return pe


## Altura mais alta das alas (menos A) no ponto, ou NAN.
static func _altura_das_outras(alas: Array, A: Ala, p: Vector2) -> float:
	var h := NAN
	for B: Ala in alas:
		if B == A:
			continue
		for pc: Dictionary in B.pecas:
			if Vetor2D.caixa(pc.poli, 0.002).has_point(p) and (Geometry2D.is_point_in_polygon(p, pc.poli) or Vetor2D.dist_poli(pc.poli, p, true) < 0.002):
				var y := altura_plano(pc.plano, p)
				h = y if is_nan(h) else maxf(h, y)
	return h


## Chaminés: [{id, poli (planta, quadrado), y0 (um pouco abaixo do telhado), y1 (topo)}].
static func chamines(telhado: Dictionary, pecas_vis: Array) -> Array:
	var saida: Array = []
	for ch in telhado.get("chamines", []):
		var p: Array = ch.get("p", [0, 0])
		var c := Vector2(float(p[0]), float(p[1]))
		var r := float(ch.get("tam_m", 0.8)) * 0.5
		var poli := PackedVector2Array([c + Vector2(-r, -r), c + Vector2(r, -r), c + Vector2(r, r), c + Vector2(-r, r)])
		var lo := INF
		var hi := -INF
		for q in poli:
			var h := altura_em(pecas_vis, q)
			if is_nan(h):
				h = altura_em(pecas_vis, c)
			if not is_nan(h):
				lo = minf(lo, h)
				hi = maxf(hi, h)
		if lo == INF:
			continue
		saida.append({"id": String(ch.get("id", "")), "poli": poli, "y0": lo - 0.3, "y1": hi + float(ch.get("altura_m", 1.0))})
	return saida


## Ponto mais alto do telhado (espaço da construção).
static func topo(pecas_vis: Array) -> float:
	var m := -INF
	for pc: Dictionary in pecas_vis:
		for p: Vector2 in pc.poli:
			m = maxf(m, altura_plano(pc.plano, p))
	return m


# ------------------------------------------------------------------ ala
static func _ala(a: Dictionary, faixas: int, mat_padrao: String) -> Ala:
	var P := PackedVector2Array()
	for x in a.get("contorno", []):
		var v := Vector2(float(x[0]), float(x[1]))
		if P.is_empty() or v.distance_to(P[P.size() - 1]) > EPS:
			P.append(v)
	if P.size() >= 2 and P[0].distance_to(P[P.size() - 1]) <= EPS:
		P.remove_at(P.size() - 1)
	if P.size() < 3 or absf(Vetor2D.area(P)) < MIN_AREA:
		return null
	if Vetor2D.area(P) < 0.0:
		P.reverse()
	var A := Ala.new()
	A.id = String(a.get("id", ""))
	A.P = P
	A.base = float(a.get("base_m", 0.0))
	A.saia = float(a.get("saia_m", 0.0))
	A.material = String(a.get("material", mat_padrao))
	var tipo := String(a.get("tipo", "quatro"))
	A.beiral = maxf(0.0, float(a.get("beiral_m", 0.0 if tipo in ["cupula", "plano"] else BEIRAL)))
	var nl := P.size()
	for i in nl:
		var e := (P[(i + 1) % nl] - P[i]).normalized()
		var ni := Vector2(-e.y, e.x)
		A.n.append(ni)
		A.k.append(P[i].dot(ni))
	# águas e oitões
	var aguas: Array[int] = []
	if a.has("oitoes"):
		var oi: Array = a.oitoes
		for i in nl:
			if not (i in oi or float(i) in oi):
				aguas.append(i)
	else:
		match tipo:
			"plano":
				pass
			"duas", "abobada":
				var i0 := _lado_maior(P)
				var j0 := _oposto(P, i0)
				aguas.append(i0)
				if j0 >= 0 and j0 != i0:
					aguas.append(j0)
			"meia":
				aguas.append(clampi(int(a.get("lado", _lado_maior(P))), 0, nl - 1))
			_:
				for i in nl:
					aguas.append(i)
	A.aguas = aguas
	for i in nl:
		if not i in aguas and tipo != "plano":
			A.oitoes.append(i)
	A.E = _com_beiral(A)
	# peso de cada água: inclinação própria ("inclinacoes": {lado: graus}, só perfil reto e sem altura máxima)
	# sobre a geral. Com pesos diferentes a cumeeira sai do meio (um lado mais em pé que o outro).
	var peso := {}
	var t_geral := tan(deg_to_rad(clampf(float(a.get("inclinacao_graus", INCLINACAO)), 10.0, 85.0)))
	var perfil_reto := String(a.get("perfil", "reta")) == "reta" and not tipo in ["mansarda", "cupula", "abobada"] and not a.has("altura_max_m")
	for i in aguas:
		peso[i] = 1.0
		var proprias: Dictionary = a.get("inclinacoes", {})
		if perfil_reto and proprias.has(str(i)):
			peso[i] = tan(deg_to_rad(clampf(float(proprias[str(i)]), 10.0, 85.0))) / t_geral
	# regiões de cada água (onde ela é a mais baixa: peso × distância) e a maior distância (cumeeira)
	var regioes := {}
	for i in aguas:
		var R := A.E
		for j in aguas:
			if j != i:
				var wi := float(peso[i])
				var wj := float(peso[j])
				R = corta(R, A.n[i] * wi - A.n[j] * wj, A.k[i] * wi - A.k[j] * wj)
		if absf(Vetor2D.area(R)) < MIN_AREA:
			continue
		regioes[i] = R
		for p in R:
			A.d_topo = maxf(A.d_topo, A.d(i, p))
	if aguas.is_empty() or regioes.is_empty():
		var hp := float(a.get("altura_m", PLANO_ALTURA))
		A.pecas = [{"poli": A.E, "plano": Vector3(A.base + hp, 0, 0), "ala": 0, "lado": -1, "uv": {}, "material": A.material}]
		return A
	A.nos = _perfil(a, tipo, A.d_topo, A.beiral, faixas)
	for i: int in regioes:
		var R: PackedVector2Array = regioes[i]
		var e := Vector2(A.n[i].y, -A.n[i].x)
		var v0 := 0.0
		var w := float(peso[i])
		for f in A.nos.size() - 1:
			var d0 := A.nos[f].x
			var d1 := A.nos[f + 1].x
			var h0 := A.nos[f].y * w
			var h1 := A.nos[f + 1].y * w
			if d1 - d0 < 1e-5:
				continue
			var s := (h1 - h0) / (d1 - d0)
			var esc := sqrt(1.0 + s * s)
			var S := R
			if f > 0:
				S = corta(S, -A.n[i], -A.k[i] - d0)
			if f < A.nos.size() - 2:
				S = corta(S, A.n[i], A.k[i] + d1)
			if absf(Vetor2D.area(S)) >= MIN_AREA:
				var c0 := A.base + h0 - s * (A.k[i] + d0)
				A.pecas.append({
					"poli": S, "plano": Vector3(c0, s * A.n[i].x, s * A.n[i].y), "ala": 0, "lado": i,
					"uv": {"e": e, "n": A.n[i], "k": A.k[i], "d0": d0, "v0": v0, "esc": esc}, "material": A.material,
				})
			v0 += (d1 - d0) * esc
	return A


## Contorno com o beiral: cada lado anda "beiral" para fora (os oitões também: beiral de empena).
static func _com_beiral(A: Ala) -> PackedVector2Array:
	if A.beiral <= EPS:
		return A.P
	var nl := A.P.size()
	var E := PackedVector2Array()
	for i in nl:
		var j := (i - 1 + nl) % nl
		# linha j: p·n[j] = k[j] - beiral; linha i: p·n[i] = k[i] - beiral
		var m := Transform2D(Vector2(A.n[j].x, A.n[i].x), Vector2(A.n[j].y, A.n[i].y), Vector2.ZERO)
		if absf(m.determinant()) < 1e-6:
			E.append(A.P[i] - A.n[i] * A.beiral)
			continue
		E.append(m.affine_inverse().basis_xform(Vector2(A.k[j] - A.beiral, A.k[i] - A.beiral)))
	return E


## Perfil da ala: pontos (distância da água, altura acima da base), do beiral até a cumeeira.
static func _perfil(a: Dictionary, tipo: String, d_topo: float, beiral: float, faixas: int) -> Array[Vector2]:
	var perfil := String(a.get("perfil", {"mansarda": "mansarda", "cupula": "arco", "abobada": "arco"}.get(tipo, "reta")))
	var incl_padrao := 70.0 if perfil == "mansarda" else INCLINACAO
	var t := tan(deg_to_rad(clampf(float(a.get("inclinacao_graus", incl_padrao)), 10.0, 85.0)))
	var nos: Array[Vector2] = []
	var dt := maxf(d_topo, 0.01)
	var n := clampi(faixas, 2, 16)
	match perfil:
		"mansarda":
			var t2 := tan(deg_to_rad(clampf(float(a.get("inclinacao_topo_graus", 20.0)), 5.0, 85.0)))
			var db := dt * clampf(float(a.get("quebra", 0.35)), 0.05, 0.95)
			nos = [Vector2(0, 0), Vector2(db, db * t), Vector2(dt, db * t + (dt - db) * t2)]
		"arco":
			var H := float(a.get("altura_m", dt))
			for f in n + 1:
				var x := float(f) / n
				nos.append(Vector2(dt * x, H * sqrt(maxf(0.0, 1.0 - (1.0 - x) * (1.0 - x)))))
		"sino":
			var H := dt * t
			for f in n + 1:
				var x := float(f) / n
				nos.append(Vector2(dt * x, H * (1.0 - sqrt(maxf(0.0, 1.0 - x * x)))))
		_:
			nos = [Vector2(0, 0), Vector2(dt, dt * t)]
	# altura máxima: corta o topo (fica plano)
	if a.has("altura_max_m"):
		nos = _limita(nos, float(a.altura_max_m))
	# beiral: continua a primeira inclinação para fora (entre 10° e 60°)
	if beiral > EPS:
		var s_real := (nos[1].y - nos[0].y) / maxf(nos[1].x - nos[0].x, 1e-5)
		var s0 := clampf(s_real, tan(deg_to_rad(10.0)), tan(deg_to_rad(60.0)))
		if is_equal_approx(s0, s_real):
			nos[0] = Vector2(-beiral, -beiral * s0)
		else:
			nos.insert(0, Vector2(-beiral, -beiral * s0))
	return nos


static func _limita(nos: Array[Vector2], hmax: float) -> Array[Vector2]:
	var saida: Array[Vector2] = [nos[0]]
	for f in range(1, nos.size()):
		var a := nos[f - 1]
		var b := nos[f]
		if b.y <= hmax:
			saida.append(b)
			continue
		if a.y < hmax:
			var x := a.x + (b.x - a.x) * (hmax - a.y) / (b.y - a.y)
			saida.append(Vector2(x, hmax))
		saida.append(Vector2(nos[nos.size() - 1].x, hmax))
		break
	return saida


static func _lado_maior(P: PackedVector2Array) -> int:
	var melhor := 0
	var L := -1.0
	for i in P.size():
		var c := P[i].distance_to(P[(i + 1) % P.size()])
		if c > L + 1e-6:
			L = c
			melhor = i
	return melhor


## O lado mais oposto (antiparalelo) ao lado i.
static func _oposto(P: PackedVector2Array, i: int) -> int:
	var nl := P.size()
	var di := (P[(i + 1) % nl] - P[i]).normalized()
	var melhor := -1
	var m := INF
	for j in nl:
		if j == i:
			continue
		var dj := (P[(j + 1) % nl] - P[j]).normalized()
		var x := di.dot(dj)
		if x < m - 1e-6:
			m = x
			melhor = j
	return melhor


# ------------------------------------------------------------------ polígonos
## Polígono convexo cortado pelo semiplano p·w - c <= 0 (fica o lado de dentro).
static func corta(P: PackedVector2Array, w: Vector2, c: float) -> PackedVector2Array:
	var saida := PackedVector2Array()
	var nl := P.size()
	for i in nl:
		var a := P[i]
		var b := P[(i + 1) % nl]
		var fa := a.dot(w) - c
		var fb := b.dot(w) - c
		if fa <= 0.0:
			saida.append(a)
		if (fa < 0.0 and fb > 0.0) or (fa > 0.0 and fb < 0.0):
			saida.append(a + (b - a) * (fa / (fa - fb)))
	return saida


## Polígonos menos S (convexo). Quando S fica inteiro dentro de um polígono (sairia um furo),
## corta o polígono ao meio pelo centro de S e tira de cada metade.
static func _menos(polis: Array, S: PackedVector2Array) -> Array:
	var saida: Array = []
	var cs := Vetor2D.caixa(S)
	for v: PackedVector2Array in polis:
		if not Vetor2D.caixa(v).intersects(cs):
			saida.append(v)
			continue
		var cw := Geometry2D.is_polygon_clockwise(v)
		var r := Geometry2D.clip_polygons(v, S)
		if _tem_furo(r, cw):
			var cx := cs.get_center().x
			var cv := Vetor2D.caixa(v, 1.0)
			var esq := PackedVector2Array([cv.position, Vector2(cx, cv.position.y), Vector2(cx, cv.end.y), Vector2(cv.position.x, cv.end.y)])
			var dir := PackedVector2Array([Vector2(cx, cv.position.y), Vector2(cv.end.x, cv.position.y), cv.end, Vector2(cx, cv.end.y)])
			r = []
			for metade in [esq, dir]:
				for m in Geometry2D.intersect_polygons(v, metade):
					r.append_array(Geometry2D.clip_polygons(m, S))
		for x: PackedVector2Array in r:
			if absf(Vetor2D.area(x)) >= MIN_AREA and not _e_furo(x, cw):
				saida.append(x)
	return saida


static func _tem_furo(r: Array, cw: bool) -> bool:
	for x: PackedVector2Array in r:
		if _e_furo(x, cw):
			return true
	return false


## Furo devolvido pelo Geometry2D: gira ao contrário do polígono de fora (como diz a doc do clip_polygons).
## (Antes se olhava se o 1º ponto caía dentro de outro pedaço: um ponto na borda do vizinho apagava um
## pedaço inteiro do telhado.)
static func _e_furo(x: PackedVector2Array, cw: bool) -> bool:
	return Geometry2D.is_polygon_clockwise(x) != cw
