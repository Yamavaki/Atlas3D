class_name EdicaoTelhado
extends RefCounted
## Telhados de uma construção: o telhado automático (lê a planta e propõe as alas), apagar e mudar ala.
## Entrada: a receita e o caminho da construção (ou de um andar dela). Saída: {ops, nome} como as outras
## edições. O telhado mora em construcao.telhados (gira e anda com a casa; desfazer = um comando só).
##
## Telhado automático, andar por andar, de cima para baixo: a parte do andar que não tem andar em cima
## ganha telhado na altura do topo das paredes dele. Cômodos com parede baixa por fora (varanda, terraço)
## ficam sem telhado, e os marcados "descoberto" (pátio) também. Planta em ângulo reto (L, T, U, cruz, pátio) vira retângulos que se cruzam, cada
## um esticado até o outro lado do vizinho (sem calha no encontro); outra planta vira partes convexas.

const MAX_CASAS := 40  ## grade de retângulos até 40 x 40 linhas; mais que isso usa partes convexas


## Telhado automático da construção (troca o que houver). opc: inclinacao_graus, beiral_m, tipo, material.
static func automatico(dados: Dictionary, cam: Array, opc := {}) -> Dictionary:
	if cam.size() < 2:
		return _vazio()
	var cc := cam.slice(0, 2)
	var c = Receita.resolver(dados, cc)
	if typeof(c) != TYPE_DICTIONARY:
		return _vazio()
	var ids := _Ids.new(dados, c)
	var alas := alas_automaticas(c, opc)
	if alas.is_empty():
		return _vazio()
	for a: Dictionary in alas:
		a.id = ids.novo("al")
	var t := {"id": ids.novo("tl"), "material": String(opc.get("material", "telhado")), "alas": alas, "auto": true}
	var op := Operacoes.muda(dados, cc, {"telhados": [t]})
	return {"ops": [op] if not op.is_empty() else [], "nome": "Telhado automático"}


static func apagar(dados: Dictionary, cam: Array) -> Dictionary:
	var c = Receita.resolver(dados, cam.slice(0, 2))
	if typeof(c) != TYPE_DICTIONARY or c.get("telhados", []).is_empty():
		return _vazio()
	var op := Operacoes.muda(dados, cam.slice(0, 2), {"telhados": null})
	return {"ops": [op] if not op.is_empty() else [], "nome": "Tirar telhado"}


## Cômodo a céu aberto (pátio, quintal murado) ou coberto, no ponto p do andar: o automático pula os descobertos.
static func alternar_descoberto(dados: Dictionary, cam: Array, p: Vector2) -> Dictionary:
	var A = Receita.resolver(dados, cam)
	if typeof(A) != TYPE_DICTIONARY:
		return _vazio()
	var q := EdicaoAndares.comodo_em(A, p)
	if q.is_empty():
		return _vazio()
	var campos := {"descoberto": null}  # null tira o campo (volta a ser coberto)
	if not q.descoberto:
		campos.descoberto = true
	var r := EdicaoAndares.mudar_comodo(dados, cam, p, campos)
	r.nome = "Cômodo descoberto" if not q.descoberto else "Cômodo coberto"
	return r


## Muda campos de uma ala (tipo, inclinacao_graus, beiral_m, perfil, altura_max_m, oitoes, material...).
static func mudar_ala(dados: Dictionary, cam: Array, id_telhado: String, id_ala: String, campos: Dictionary) -> Dictionary:
	var alvo := cam.slice(0, 2) + ["telhados", id_telhado, "alas", id_ala]
	var op := Operacoes.muda(dados, alvo, campos)
	return {"ops": [op] if not op.is_empty() else [], "nome": "Mudar ala do telhado", "junta": "ala:%s:%s" % [id_ala, ",".join(campos.keys())]}


# ------------------------------------------------------------------ alas automáticas
const MAX_INCLINACAO := 75.0  ## a ala estreita não passa disto para igualar a cumeeira

## Alas propostas para a construção (sem id), da maior para a menor.
static func alas_automaticas(c: Dictionary, opc := {}) -> Array:
	var lista: Array = c.get("andares", []).duplicate()
	lista.sort_custom(func(p, q): return float(p.get("cota_m", 0)) < float(q.get("cota_m", 0)))
	var saida: Array = []
	for i in lista.size():
		var a: Dictionary = lista[i]
		var acima: Array = []  # contornos dos andares de cima (tudo o que eles cobrem)
		for j in range(i + 1, lista.size()):
			for q in Planta.do_andar(lista[j]).comodos:
				acima.append(q.contorno)
		var info := _andar(a)
		if info.comodos.is_empty():
			continue
		var base := float(a.get("cota_m", 0)) + float(a.get("pe_direito_m", 3.0))
		var partes := _retangulos(info.comodos, acima, info.angulo)
		if partes.is_empty():
			partes = _convexas(info.comodos, acima)
		var meia: float = info.espessura * 0.5
		var alas_andar: Array = []
		for P: PackedVector2Array in partes:
			var E := _cresce(P, meia)
			if E.size() < 3:
				continue
			var ala := {
				"id": "", "tipo": String(opc.get("tipo", "quatro")), "base_m": snappedf(base, 0.0001),
				"contorno": Array(E).map(func(v: Vector2) -> Array: return [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001)]),
			}
			for k in ["inclinacao_graus", "beiral_m", "material"]:
				if opc.has(k):
					ala[k] = opc[k]
			alas_andar.append(ala)
		alas_andar.sort_custom(func(p, q): return absf(Vetor2D.area(_poli(p.contorno))) > absf(Vetor2D.area(_poli(q.contorno))))
		if bool(opc.get("mesma_cumeeira", true)):
			_mesma_cumeeira(alas_andar, float(opc.get("inclinacao_graus", Telhado.INCLINACAO)))
		saida.append_array(alas_andar)
	# a mais alta primeiro: no empate quem vem antes ganha
	saida.sort_custom(func(p, q): return float(p.base_m) > float(q.base_m) + 0.01)
	return saida


## Cumeeira na mesma altura (pedido do Gustavo, 17/12): no mesmo andar, a ala mais estreita fica mais
## inclinada para a cumeeira dela chegar na altura da mais larga (a mais larga fica com "inclinacao").
## Altura da cumeeira de uma água reta = distância da beirada à cumeeira × tan(inclinação).
## Exceção: ala com um lado na mesma linha do lado de outra ala (parede reta que passa pelas duas) fica com a
## mesma inclinação, senão aquele lado do telhado vira dois planos com um degrau no meio.
static func _mesma_cumeeira(alas: Array, inclinacao: float) -> void:
	if alas.size() < 2:
		return
	var dist: Array[float] = []
	var linhas: Array = []  # por ala: [[n, k, comprido]] de cada lado (n para fora, k = n·p)
	var maior := 0.0
	for ala: Dictionary in alas:
		var A := Telhado._ala(ala, 1, "")
		var d := A.d_topo if A else 0.0
		dist.append(d)
		maior = maxf(maior, d)
		var ls: Array = []
		if A:
			var nl := A.P.size()
			var maior_lado := 0
			for i in nl:
				if A.P[i].distance_to(A.P[(i + 1) % nl]) > A.P[maior_lado].distance_to(A.P[(maior_lado + 1) % nl]):
					maior_lado = i
			for i in A.n.size():
				# "comprido" = lado paralelo ao maior (corre junto da cumeeira)
				ls.append([A.n[i], A.k[i], absf(A.n[i].dot(A.n[maior_lado])) > 0.999])
		linhas.append(ls)
	if maior <= 0.01:
		return
	var h := maior * tan(deg_to_rad(inclinacao))
	for i in alas.size():
		if dist[i] <= 0.01 or dist[i] >= maior - 0.01 or _lado_alinhado(linhas, i):
			continue
		alas[i]["inclinacao_graus"] = snappedf(minf(rad_to_deg(atan(h / dist[i])), MAX_INCLINACAO), 0.01)


## A ala i tem algum lado comprido (que corre junto da cumeeira) na mesma reta, e virado para o
## mesmo lado, que um lado de outra ala? Ali a parede é reta e o telhado tem que ser um plano só.
static func _lado_alinhado(linhas: Array, i: int) -> bool:
	for li: Array in linhas[i]:
		if not bool(li[2]):
			continue
		for j in linhas.size():
			if j == i:
				continue
			for lj: Array in linhas[j]:
				if (li[0] as Vector2).dot(lj[0]) > 0.999 and absf(float(li[1]) - float(lj[1])) < 0.02:
					return true
	return false


## Cômodos do andar que levam telhado (sem parede baixa por fora), espessura das paredes de fora e o
## ângulo da planta (do maior trecho de fora, de 0 a 90°).
static func _andar(a: Dictionary) -> Dictionary:
	var pl := Planta.do_andar(a)
	var pe := float(a.get("pe_direito_m", 3.0))
	var por_par := {}
	for t in a.get("trechos", []):
		por_par[_chave(String(t.de), String(t.para))] = t
	var uso := {}
	for q in pl.comodos:
		var ns: Array = q.nos
		for k in ns.size():
			var ch := _chave(String(ns[k]), String(ns[(k + 1) % ns.size()]))
			uso[ch] = int(uso.get(ch, 0)) + 1
	var comodos: Array = []
	var esp := 0.0
	var angulo := 0.0
	var maior := 0.0
	for q in pl.comodos:
		var ns: Array = q.nos
		var aberto := false
		for k in ns.size():
			var ch := _chave(String(ns[k]), String(ns[(k + 1) % ns.size()]))
			if int(uso.get(ch, 0)) != 1 or not por_par.has(ch):
				continue
			var t: Dictionary = por_par[ch]
			if EdicaoAndares.altura_trecho(t, pe) < pe - 0.01:
				aberto = true
			esp = maxf(esp, float(t.get("espessura_m", 0.2)))
			var p: Vector2 = pl.nos[String(t.de)]
			var r: Vector2 = pl.nos[String(t.para)]
			if p.distance_to(r) > maior:
				maior = p.distance_to(r)
				angulo = fposmod(rad_to_deg((r - p).angle()), 90.0)
		if not aberto and not q.descoberto:
			comodos.append(q)
	return {"comodos": comodos, "espessura": esp if esp > 0.0 else 0.2, "angulo": angulo}


## Retângulos que se cruzam cobrindo a parte dos cômodos sem nada em cima. [] se a planta não for em
## ângulo reto (no ângulo dela) ou se a grade passar de MAX_CASAS.
static func _retangulos(comodos: Array, acima: Array, angulo: float) -> Array:
	var gira := Transform2D(deg_to_rad(-angulo), Vector2.ZERO)
	var volta := gira.affine_inverse()
	var xs := {}
	var zs := {}
	var polis: Array = []
	var furos: Array = []
	for q in comodos:
		polis.append(gira * PackedVector2Array(q.contorno))
		furos.append(q.furos.map(func(F: PackedVector2Array) -> PackedVector2Array: return gira * F))
	var de_cima: Array = []
	for P: PackedVector2Array in acima:
		de_cima.append(gira * P)
	for P: PackedVector2Array in polis + de_cima:
		for k in P.size():
			var a := P[k]
			var b := P[(k + 1) % P.size()]
			if absf(a.x - b.x) > 0.002 and absf(a.y - b.y) > 0.002:
				return []  # lado torto: não é ângulo reto
			xs[snappedf(a.x, 0.001)] = true
			zs[snappedf(a.y, 0.001)] = true
	var X: Array = xs.keys()
	var Z: Array = zs.keys()
	X.sort()
	Z.sort()
	var nx := X.size() - 1
	var nz := Z.size() - 1
	if nx < 1 or nz < 1 or nx > MAX_CASAS or nz > MAX_CASAS:
		return []
	# casas da grade dentro da área
	var dentro := []
	for i in nx:
		var linha := []
		for j in nz:
			var m := Vector2((float(X[i]) + float(X[i + 1])) * 0.5, (float(Z[j]) + float(Z[j + 1])) * 0.5)
			linha.append(_na_area(m, polis, furos, de_cima))
		dentro.append(linha)
	# somas para saber num instante se um retângulo de casas está todo dentro
	var soma := []
	for i in nx + 1:
		var linha := []
		linha.resize(nz + 1)
		linha.fill(0)
		soma.append(linha)
	for i in nx:
		for j in nz:
			soma[i + 1][j + 1] = int(soma[i][j + 1]) + int(soma[i + 1][j]) - int(soma[i][j]) + (1 if dentro[i][j] else 0)
	var cheio := func(i0: int, j0: int, i1: int, j1: int) -> bool:
		if i0 < 0 or j0 < 0 or i1 >= nx or j1 >= nz:
			return false
		var s: int = soma[i1 + 1][j1 + 1] - soma[i0][j1 + 1] - soma[i1 + 1][j0] + soma[i0][j0]
		return s == (i1 - i0 + 1) * (j1 - j0 + 1)
	# retângulos máximos (não crescem para lado nenhum)
	var maximos: Array = []
	for i0 in nx:
		for j0 in nz:
			if not dentro[i0][j0]:
				continue
			for i1 in range(i0, nx):
				if not cheio.call(i0, j0, i1, j0):
					break
				for j1 in range(j0, nz):
					if not cheio.call(i0, j0, i1, j1):
						break
					if cheio.call(i0 - 1, j0, i1, j1) or cheio.call(i0, j0 - 1, i1, j1) or cheio.call(i0, j0, i1 + 1, j1) or cheio.call(i0, j0, i1, j1 + 1):
						continue
					maximos.append([i0, j0, i1, j1])
	# escolhe os que cobrem mais área ainda descoberta (empate: o maior)
	var coberta := {}
	var escolhidos: Array = []
	while true:
		var melhor: Array = []
		var ganho := 0.0
		var total := 0.0
		for r: Array in maximos:
			var g := 0.0
			var t := 0.0
			for i in range(r[0], r[2] + 1):
				for j in range(r[1], r[3] + 1):
					var ar := (float(X[i + 1]) - float(X[i])) * (float(Z[j + 1]) - float(Z[j]))
					t += ar
					if not coberta.has(Vector2i(i, j)):
						g += ar
			if g > ganho + 1e-6 or (absf(g - ganho) <= 1e-6 and t > total):
				melhor = r
				ganho = g
				total = t
		if melhor.is_empty() or ganho < 1e-4:
			break
		escolhidos.append(melhor)
		for i in range(melhor[0], melhor[2] + 1):
			for j in range(melhor[1], melhor[3] + 1):
				coberta[Vector2i(i, j)] = true
	var saida: Array = []
	for r: Array in escolhidos:
		var x0 := float(X[r[0]])
		var x1 := float(X[r[2] + 1])
		var z0 := float(Z[r[1]])
		var z1 := float(Z[r[3] + 1])
		saida.append(volta * PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]))
	return saida


static func _na_area(m: Vector2, polis: Array, furos: Array, de_cima: Array) -> bool:
	for P: PackedVector2Array in de_cima:
		if Geometry2D.is_point_in_polygon(m, P):
			return false
	for k in polis.size():
		if Geometry2D.is_point_in_polygon(m, polis[k]):
			var furo := false
			for F: PackedVector2Array in furos[k]:
				if Geometry2D.is_point_in_polygon(m, F):
					furo = true
			if not furo:
				return true
	return false


## Planta que não é em ângulo reto: junta os cômodos, tira o que tem andar em cima e corta em partes convexas.
static func _convexas(comodos: Array, acima: Array) -> Array:
	var juntos: Array = []
	for q in comodos:
		juntos = _junta(juntos, q.contorno)
	for P: PackedVector2Array in acima:
		var r: Array = []
		for J: PackedVector2Array in juntos:
			r.append_array(Geometry2D.clip_polygons(J, P))
		juntos = r
	var saida: Array = []
	for J: PackedVector2Array in juntos:
		if Geometry2D.is_polygon_clockwise(J) != Geometry2D.is_polygon_clockwise(juntos[0]):
			continue  # furo (pátio fechado): fica sem telhado por cima
		for C in Geometry2D.decompose_polygon_in_convex(J):
			if absf(Vetor2D.area(C)) > Telhado.MIN_AREA:
				saida.append(C)
	return saida


static func _junta(lista: Array, P: PackedVector2Array) -> Array:
	var atual := P
	var resto: Array = []
	for J: PackedVector2Array in lista:
		var m := Geometry2D.merge_polygons(atual, J)
		if m.size() == 1:
			atual = m[0]
		else:
			resto.append(J)
	resto.append(atual)
	return resto


## Polígono convexo crescido d para fora (cantos em ponta).
static func _cresce(P: PackedVector2Array, d: float) -> PackedVector2Array:
	var r := Geometry2D.offset_polygon(P, d, Geometry2D.JOIN_MITER)
	return r[0] if r.size() == 1 else P


static func _poli(L: Array) -> PackedVector2Array:
	var P := PackedVector2Array()
	for x in L:
		P.append(Vector2(float(x[0]), float(x[1])))
	return P


static func _chave(u: String, v: String) -> String:
	return u + "|" + v if u < v else v + "|" + u


static func _vazio() -> Dictionary:
	return {"ops": [], "nome": ""}


## Ids novos sem repetir os da receita nem os já dados nesta edição.
class _Ids:
	var usados: Dictionary

	func _init(dados: Dictionary, c: Dictionary) -> void:
		usados = Receita.ids(dados)
		# os ids do telhado que vai sair continuam contando (o desfazer põe de volta)
		for t in c.get("telhados", []):
			usados[String(t.get("id", ""))] = true
			for a in t.get("alas", []):
				usados[String(a.get("id", ""))] = true

	func novo(prefixo: String) -> String:
		var n := 1
		while usados.has("%s%d" % [prefixo, n]):
			n += 1
		var id := "%s%d" % [prefixo, n]
		usados[id] = true
		return id
