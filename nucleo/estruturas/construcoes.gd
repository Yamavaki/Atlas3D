class_name Construcoes
extends RefCounted
## Cada casa (ou torre, muro, celeiro) é uma construção própria, com os andares e o telhado dela.
## Entrada: a receita e pontos no mundo. Saída: o caminho do andar onde desenhar, ou {ops, nome, andar}.
##
## Regra do desenho (pedido do Gustavo, 18/12): desenhar encostando numa casa (parede perto ou dentro de um
## cômodo dela, no mesmo nível) entra nela; desenhar solto no chão começa uma casa nova. Num andar de cima
## de uma casa, o desenho solto continua nela (sacada, balanço). "Separar" divide um mapa antigo, que tinha
## tudo numa construção só, em uma construção por grupo de paredes ligadas do térreo.

const PERTO := 0.06  ## m: encostar numa parede
const FOLGA := 0.5  ## m: em volta do térreo de cada casa, ao repartir os andares de cima


## Transformação da construção: do espaço dela para o mundo (x, z).
static func xf(c: Dictionary) -> Transform2D:
	var pos: Array = c.get("pos", [0, 0, 0])
	return Transform2D(-deg_to_rad(float(c.get("giro", 0))), Vector2(float(pos[0]), float(pos[2])))


## Altura (mundo) do piso do andar a da construção c.
static func cota_mundo(c: Dictionary, a: Dictionary) -> float:
	return float(c.get("pos", [0, 0, 0])[1]) + float(a.get("cota_m", 0.0))


## Nome livre para uma casa nova: "Casa 1", "Casa 2"...
static func nome_novo(dados: Dictionary) -> String:
	var usados := {}
	for c in dados.get("construcoes", []):
		usados[String(c.get("nome", ""))] = true
	var n := 1
	while usados.has("Casa %d" % n):
		n += 1
	return "Casa %d" % n


## Onde vai um desenho (pts no mundo, x e z; fechada = sala) feito na altura y_mundo, com o andar ativo cam:
## - o andar (de qualquer casa, nessa altura) que o desenho toca; a casa ativa ganha empate;
## - nada tocado: no térreo (ou sem andar ativo), [] = casa nova; num andar de cima, a casa ativa.
static func alvo(dados: Dictionary, cam: Array, pts: Array, fechada: bool, y_mundo: float) -> Array:
	var ativa := String(cam[1]) if cam.size() >= 4 else ""
	var achado: Array = []
	for c in dados.get("construcoes", []):
		if not _perto_da_caixa(c, pts):
			continue  # longe: nem monta a planta
		var inv := xf(c).affine_inverse()
		var loc: Array = pts.map(func(p: Vector2) -> Vector2: return inv * p)
		for a in c.get("andares", []):
			if absf(cota_mundo(c, a) - y_mundo) > 0.05:
				continue
			if toca(a, loc, fechada):
				var ca := ["construcoes", String(c.id), "andares", String(a.id)]
				if String(c.id) == ativa:
					return ca
				if achado.is_empty():
					achado = ca
	if not achado.is_empty():
		return achado
	if cam.size() < 4:
		return []
	var lista := EdicaoAndares.andares(dados, cam)
	if lista.is_empty():
		return []
	var c_at = Receita.resolver(dados, cam.slice(0, 2))
	if typeof(c_at) != TYPE_DICTIONARY or _vazia(c_at):
		return cam  # casa ainda sem nada: o desenho é dela
	if String(lista[0].get("id", "")) == String(cam[3]):
		return []  # térreo: desenho solto = casa nova
	return cam


## O desenho (pts no espaço do andar) encosta nas paredes do andar A ou cai dentro de um cômodo dele?
static func toca(A: Dictionary, pts: Array, fechada: bool) -> bool:
	if pts.is_empty():
		return false
	var X := Planta.expandir(A, 4, 1.0)
	var nos := Planta.pontos(X)
	var segs: Array = []
	var n := pts.size()
	for i in (n if fechada and n > 2 else n - 1):
		segs.append([pts[i], pts[(i + 1) % n]])
	if segs.is_empty():
		segs.append([pts[0], pts[0]])
	var forma := PackedVector2Array(pts) if fechada and n > 2 else PackedVector2Array()
	for t in X.get("trechos", []):
		if not nos.has(String(t.de)) or not nos.has(String(t.para)):
			continue
		var a: Vector2 = nos[String(t.de)]
		var b: Vector2 = nos[String(t.para)]
		for s in segs:
			var q := Geometry2D.get_closest_points_between_segments(a, b, s[0], s[1])
			if q[0].distance_to(q[1]) < PERTO:
				return true
		if not forma.is_empty() and Geometry2D.is_point_in_polygon(a, forma):
			return true  # a sala nova engole parede desta casa
	for q in Planta.do_andar(A).comodos:
		for p in pts:
			if Geometry2D.is_point_in_polygon(p, q.contorno):
				return true
	return false


static func _vazia(c: Dictionary) -> bool:
	for a in c.get("andares", []):
		if not a.get("trechos", []).is_empty() or not a.get("pilares", []).is_empty() or not a.get("escadas", []).is_empty():
			return false
	return true


# ------------------------------------------------------------------ busca rápida (mapas grandes)
## Caixa da casa no mundo (x, z), pelos nós de todos os andares, com "folga" m em volta. Barata (só nós):
## quem procura "qual casa está aqui" olha primeiro a caixa e só faz a planta das casas perto.
static func caixa(c: Dictionary, folga := 1.0) -> Rect2:
	var t := xf(c)
	var r := Rect2()
	var tem := false
	for a in c.get("andares", []):
		for nd in a.get("nos", []):
			var p: Vector2 = t * _v(nd.get("p", [0, 0]))
			if not tem:
				r = Rect2(p, Vector2.ZERO)
				tem = true
			else:
				r = r.expand(p)
	return r.grow(folga) if tem else Rect2(Vector2(INF, INF), Vector2.ZERO)


static func _perto_da_caixa(c: Dictionary, pts: Array) -> bool:
	var r := caixa(c)
	for p in pts:
		if r.has_point(p):
			return true
	if pts.size() > 1:
		var b := Rect2(pts[0], Vector2.ZERO)
		for p in pts:
			b = b.expand(p)
		return b.intersects(r, true)
	return false


# ------------------------------------------------------------------ juntar
## Junta a casa id_b na casa id_a (andares na mesma altura viram um só; os outros entram como andares
## novos; o telhado vem junto). Paredes no mesmo lugar ficam duplicadas (casas geminadas). Um passo.
static func juntar(dados: Dictionary, id_a: String, id_b: String) -> Dictionary:
	var vazio := {"ops": [], "nome": "", "andar": []}
	if id_a == id_b:
		return vazio
	var ca = Receita.resolver(dados, ["construcoes", id_a])
	var cb = Receita.resolver(dados, ["construcoes", id_b])
	if typeof(ca) != TYPE_DICTIONARY or typeof(cb) != TYPE_DICTIONARY:
		return vazio
	# do espaço de b para o de a
	var m := xf(ca).affine_inverse() * xf(cb)
	var dy := float(cb.get("pos", [0, 0, 0])[1]) - float(ca.get("pos", [0, 0, 0])[1])
	var ids := EdicaoAndares._Ids.new(dados)
	var ops: Array = []
	var andares_a: Array = ca.get("andares", [])
	for b in cb.get("andares", []):
		var nb: Dictionary = _leva(b, m)
		var cota := float(b.get("cota_m", 0.0)) + dy
		var igual_a := {}
		for a in andares_a:
			if absf(float(a.get("cota_m", 0.0)) - cota) < 0.05:
				igual_a = a
		if igual_a.is_empty():
			nb["id"] = ids.novo("a")
			nb["cota_m"] = snappedf(cota, 0.001)
			ops.append(Operacoes.cria(["construcoes", id_a, "andares"], nb))
		else:
			var campos := {}
			for k in ["nos", "trechos", "aberturas", "comodos", "escadas", "pilares"]:
				if nb.has(k) and not nb[k].is_empty():
					campos[k] = igual_a.get(k, []) + nb[k]
			if not campos.is_empty():
				ops.append(Operacoes.muda(dados, ["construcoes", id_a, "andares", String(igual_a.id)], campos))
	var tels: Array = []
	# ids do telhado são por casa: os que vêm de b ganham ids novos para não repetir os de a
	var ids_a := _Ids2.new(ca.get("telhados", []))
	for t in cb.get("telhados", []):
		var nt: Dictionary = t.duplicate(true)
		nt["id"] = ids_a.novo("tl")
		for lista in [["alas", "al"], ["chamines", "ch"], ["furos", "fu"]]:
			for x in nt.get(lista[0], []):
				x["id"] = ids_a.novo(lista[1])
		for al in nt.get("alas", []):
			al["contorno"] = al.get("contorno", []).map(func(p): return _arr(m * _v(p)))
			if al.has("base_m"):
				al["base_m"] = snappedf(float(al.base_m) + dy, 0.001)
		for ch in nt.get("chamines", []):
			ch["p"] = _arr(m * _v(ch.get("p", [0, 0])))
		for f in nt.get("furos", []):
			f["contorno"] = f.get("contorno", []).map(func(p): return _arr(m * _v(p)))
		tels.append(nt)
	if not tels.is_empty():
		ops.append(Operacoes.muda(dados, ["construcoes", id_a], {"telhados": ca.get("telhados", []) + tels}))
	ops.append(Operacoes.apaga(dados, ["construcoes"], id_b))
	ops = ops.filter(func(o): return not o.is_empty())
	var primeiro: Array = andares_a
	var cam: Array = ["construcoes", id_a, "andares", String(primeiro[0].id)] if not primeiro.is_empty() else []
	return {"ops": ops, "nome": "Juntar casas", "andar": cam}


## Cópia do andar com os pontos levados por m (do espaço de uma casa para o de outra).
static func _leva(a: Dictionary, m: Transform2D) -> Dictionary:
	var n: Dictionary = a.duplicate(true)
	for nd in n.get("nos", []):
		nd["p"] = _arr(m * _v(nd.get("p", [0, 0])))
	for q in n.get("comodos", []):
		if q.has("ponto"):
			q["ponto"] = _arr(m * _v(q.ponto))
	for e in n.get("escadas", []):
		if e.has("centro"):
			e["centro"] = _arr(m * _v(e.centro))
		if e.has("pontos"):
			e["pontos"] = e.pontos.map(func(p): return _arr(m * _v(p)))
	for pl in n.get("pilares", []):
		if pl.has("p"):
			pl["p"] = _arr(m * _v(pl.p))
	return n


static func _arr(p: Vector2) -> Array:
	return [snappedf(p.x, 0.001), snappedf(p.y, 0.001)]


# ------------------------------------------------------------------ separar mapa antigo
## Divide a construção id_c: cada grupo de paredes ligadas do térreo vira uma casa (o maior fica nela).
## Os andares de cima, escadas, pilares, cômodos e alas do telhado vão para a casa em cuja planta
## (com FOLGA m em volta) estão. Um passo do histórico; vazio se houver uma casa só.
static func separar(dados: Dictionary, id_c: String) -> Dictionary:
	var vazio := {"ops": [], "nome": "", "andar": []}
	var cc := ["construcoes", id_c]
	var c = Receita.resolver(dados, cc)
	if typeof(c) != TYPE_DICTIONARY:
		return vazio
	var lista := EdicaoAndares.andares(dados, cc + ["andares", ""])
	if lista.is_empty():
		return vazio
	var grupos := _grupos(lista[0])
	if grupos.size() < 2:
		return vazio
	# planta de cada grupo: o contorno convexo dos nós, com folga
	var nos0 := Planta.pontos(lista[0])
	var plantas: Array = []
	for g in grupos:
		var P := PackedVector2Array()
		for id in g:
			P.append(nos0[id])
		var casco := Geometry2D.convex_hull(P)
		var cresc := Geometry2D.offset_polygon(casco, FOLGA)
		plantas.append(cresc[0] if not cresc.is_empty() else casco)
	# o grupo maior fica; os outros saem
	var maior := 0
	for i in plantas.size():
		if absf(Vetor2D.area(plantas[i])) > absf(Vetor2D.area(plantas[maior])):
			maior = i
	var ids := EdicaoAndares._Ids.new(dados)
	var usados := {}
	for k in dados.get("construcoes", []):
		usados[String(k.get("nome", ""))] = true
	var ops: Array = []
	var novas: Array = []  # {id, nome, andares: [], telhados: []}
	var n_casa := 1
	for i in plantas.size():
		if i == maior:
			novas.append({})
			continue
		while usados.has("Casa %d" % n_casa):
			n_casa += 1
		usados["Casa %d" % n_casa] = true
		var nova := {"id": ids.novo("c"), "nome": "Casa %d" % n_casa, "pos": c.get("pos", [0, 0, 0]).duplicate(),
			"giro": c.get("giro", 0), "modo": c.get("modo", "completa"), "andares": [], "telhados": []}
		novas.append(nova)
	var qual := func(p: Vector2) -> int: return _grupo_de(plantas, p)
	# cada andar: reparte paredes (com nós e aberturas), cômodos, escadas e pilares
	for a in c.get("andares", []):
		var nos := Planta.pontos(a)
		var partes: Array = []
		for i in plantas.size():
			partes.append({"nos": {}, "trechos": [], "aberturas": [], "comodos": [], "escadas": [], "pilares": []})
		var trecho_de := {}
		for t in a.get("trechos", []):
			if not nos.has(String(t.de)) or not nos.has(String(t.para)):
				continue
			var k: int = qual.call((nos[String(t.de)] + nos[String(t.para)]) * 0.5)
			partes[k].trechos.append(t)
			partes[k].nos[String(t.de)] = true
			partes[k].nos[String(t.para)] = true
			trecho_de[String(t.id)] = k
		for ab in a.get("aberturas", []):
			partes[int(trecho_de.get(String(ab.get("trecho", "")), maior))].aberturas.append(ab)
		for q in a.get("comodos", []):
			partes[qual.call(_v(q.get("ponto", [0, 0])))].comodos.append(q)
		for e in a.get("escadas", []):
			var pe: Variant = e.get("centro", e.get("pontos", [[0, 0]])[0] if not e.get("pontos", []).is_empty() else [0, 0])
			partes[qual.call(_v(pe))].escadas.append(e)
		for pl in a.get("pilares", []):
			partes[qual.call(_v(pl.get("p", [0, 0])))].pilares.append(pl)
		var sobra: Dictionary = {}  # o que fica no andar de origem
		for campo in ["trechos", "aberturas", "comodos", "escadas", "pilares"]:
			sobra[campo] = partes[maior][campo]
		var nos_ficam: Array = a.get("nos", []).filter(func(nd): return partes[maior].nos.has(String(nd.id)) or not _em_algum(partes, String(nd.id)))
		sobra["nos"] = nos_ficam
		ops.append(Operacoes.muda(dados, cc + ["andares", String(a.id)], sobra))
		for i in plantas.size():
			if i == maior or partes[i].trechos.is_empty() and partes[i].escadas.is_empty() and partes[i].pilares.is_empty():
				continue
			var na := {}
			for k in a:
				if k not in ["id", "nos", "trechos", "aberturas", "comodos", "escadas", "pilares"]:
					na[k] = a[k]
			na["id"] = ids.novo("a")
			na["nos"] = a.get("nos", []).filter(func(nd): return partes[i].nos.has(String(nd.id)))
			for campo in ["trechos", "aberturas", "comodos", "escadas", "pilares"]:
				na[campo] = partes[i][campo]
			novas[i].andares.append(na)
	# telhado: cada ala vai para a casa onde está o meio dela (chaminés e furos idem)
	var tels_ficam: Array = []
	for t in c.get("telhados", []):
		var por_casa: Array = []
		for i in plantas.size():
			por_casa.append({"alas": [], "chamines": [], "furos": []})
		for al in t.get("alas", []):
			por_casa[qual.call(_meio(al.get("contorno", [])))].alas.append(al)
		for ch in t.get("chamines", []):
			por_casa[qual.call(_v(ch.get("p", [0, 0])))].chamines.append(ch)
		for f in t.get("furos", []):
			por_casa[qual.call(_meio(f.get("contorno", [])))].furos.append(f)
		var fica: Dictionary = t.duplicate(true)
		for campo in ["alas", "chamines", "furos"]:
			if t.has(campo) or not por_casa[maior][campo].is_empty():
				fica[campo] = por_casa[maior][campo]
		tels_ficam.append(fica)
		for i in plantas.size():
			if i == maior or por_casa[i].alas.is_empty():
				continue
			var nt: Dictionary = t.duplicate(true)
			nt["id"] = ids.novo("tl")
			for campo in ["alas", "chamines", "furos"]:
				nt[campo] = por_casa[i][campo]
			novas[i].telhados.append(nt)
	if c.has("telhados"):
		ops.append(Operacoes.muda(dados, cc, {"telhados": tels_ficam}))
	for i in plantas.size():
		if i != maior and not novas[i].andares.is_empty():
			ops.append(Operacoes.cria(["construcoes"], novas[i]))
	ops = ops.filter(func(o): return not o.is_empty())
	var cam_fica := cc + ["andares", String(lista[0].id)]
	return {"ops": ops, "nome": "Separar casas", "andar": cam_fica}


## Grupos de nós ligados por paredes no andar A (cada grupo = uma casa).
static func _grupos(A: Dictionary) -> Array:
	var pai := {}
	for nd in A.get("nos", []):
		pai[String(nd.id)] = String(nd.id)
	var raiz := func(x: String) -> String:
		while pai[x] != x:
			x = pai[x]
		return x
	for t in A.get("trechos", []):
		var u := String(t.de)
		var v := String(t.para)
		if pai.has(u) and pai.has(v):
			pai[raiz.call(u)] = raiz.call(v)
	var por_raiz := {}
	for t in A.get("trechos", []):
		if not pai.has(String(t.de)):
			continue
		var r: String = raiz.call(String(t.de))
		if not por_raiz.has(r):
			por_raiz[r] = {}
		por_raiz[r][String(t.de)] = true
		por_raiz[r][String(t.para)] = true
	var saida: Array = []
	for r in por_raiz:
		saida.append(por_raiz[r].keys())
	return saida


static func _grupo_de(plantas: Array, p: Vector2) -> int:
	var melhor := 0
	var dmin := INF
	for i in plantas.size():
		var P: PackedVector2Array = plantas[i]
		if Geometry2D.is_point_in_polygon(p, P):
			return i
		for j in P.size():
			var d := Geometry2D.get_closest_point_to_segment(p, P[j], P[(j + 1) % P.size()]).distance_to(p)
			if d < dmin:
				dmin = d
				melhor = i
	return melhor


static func _em_algum(partes: Array, id: String) -> bool:
	for pt in partes:
		if pt.nos.has(id):
			return true
	return false


static func _v(a: Variant) -> Vector2:
	if typeof(a) == TYPE_ARRAY and (a as Array).size() >= 2:
		return Vector2(float(a[0]), float(a[1]))
	return Vector2.ZERO


static func _meio(contorno: Array) -> Vector2:
	if contorno.is_empty():
		return Vector2.ZERO
	var s := Vector2.ZERO
	for p in contorno:
		s += _v(p)
	return s / contorno.size()


## Ids livres dentro dos telhados de uma casa (e de tudo que já foi dado).
class _Ids2:
	var usados := {}

	func _init(telhados: Array) -> void:
		for t in telhados:
			usados[String(t.get("id", ""))] = true
			for lista in ["alas", "chamines", "furos"]:
				for x in t.get(lista, []):
					usados[String(x.get("id", ""))] = true

	func novo(prefixo: String) -> String:
		var n := 1
		while usados.has("%s%d" % [prefixo, n]):
			n += 1
		var id := "%s%d" % [prefixo, n]
		usados[id] = true
		return id
