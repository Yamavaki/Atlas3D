class_name Caminho
extends RefCounted
## Movimento na grade: o token anda de casa em casa (8 vizinhas) sem cruzar o que barra movimento.
## Entrada: bloqueios, grade, casa de saída e de chegada, tamanho do token. Saída: lista de casas.
## Não sabe de regra de sistema (deslocamento por turno, terreno difícil): só diz por onde dá para ir.

const VIZINHAS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]


## Pode dar um passo de "de" para a casa vizinha "para"? Token grande confere cada casa que ocupa.
static func pode_passo(bl: Bloqueios, grade: Grade, de: Vector2i, para: Vector2i, tamanho := 1, cota := 0.0) -> bool:
	var delta := para - de
	if absi(delta.x) > 1 or absi(delta.y) > 1 or delta == Vector2i.ZERO:
		return false
	for o in grade.casas_ocupadas(de, tamanho):
		if bl.cruza(grade.centro(o), grade.centro(o + delta), Bloqueios.MOV, cota):
			return false
		# na diagonal, também não passa espremido entre duas paredes que se tocam no canto
		if delta.x != 0 and delta.y != 0:
			var lado1 := o + Vector2i(delta.x, 0)
			var lado2 := o + Vector2i(0, delta.y)
			var livre1 := not bl.cruza(grade.centro(o), grade.centro(lado1), Bloqueios.MOV, cota) and not bl.cruza(grade.centro(lado1), grade.centro(o + delta), Bloqueios.MOV, cota)
			var livre2 := not bl.cruza(grade.centro(o), grade.centro(lado2), Bloqueios.MOV, cota) and not bl.cruza(grade.centro(lado2), grade.centro(o + delta), Bloqueios.MOV, cota)
			if not livre1 and not livre2:
				return false
	return true


## Caminho mais curto (A*). Devolve [de, ..., para], ou [] se não há caminho dentro do limite de casas visitadas.
static func achar(bl: Bloqueios, grade: Grade, de: Vector2i, para: Vector2i, tamanho := 1, cota := 0.0, limite := 20000) -> Array[Vector2i]:
	var vazio: Array[Vector2i] = []
	if de == para:
		return [de] as Array[Vector2i]
	var diag := 1.5 if grade.regra_diagonal == "1-2-1" else 1.001
	var aberto := Heap.new()
	var custo := {de: 0.0}
	var veio := {}
	aberto.poe(_h(de, para, diag), de)
	var visitadas := 0
	while not aberto.vazio():
		var atual: Vector2i = aberto.tira()
		if atual == para:
			var saida: Array[Vector2i] = [atual]
			while veio.has(atual):
				atual = veio[atual]
				saida.push_front(atual)
			return saida
		visitadas += 1
		if visitadas > limite:
			break
		for dv in VIZINHAS:
			var prox: Vector2i = atual + dv
			var passo := diag if dv.x != 0 and dv.y != 0 else 1.0
			var novo: float = custo[atual] + passo
			if custo.has(prox) and custo[prox] <= novo:
				continue
			if not pode_passo(bl, grade, atual, prox, tamanho, cota):
				continue
			custo[prox] = novo
			veio[prox] = atual
			aberto.poe(novo + _h(prox, para, diag), prox)
	return vazio


## Caminho entre andares (A* em casa + andar). Anda na grade de cada andar sem sair do piso e troca de
## andar pelas escadas (Bloqueios.ligacoes), degrau por degrau: cada casa da escada é um passo, com a
## altura do degrau (casas_da_escada). O token pode parar no meio da escada (cota_de/cota_para = altura
## do degrau) quando o deslocamento acaba ali.
## Devolve {casas: Array[Vector2i], cotas: Array[float], custo: float} ou {} se não há caminho.
static func achar_andares(bl: Bloqueios, grade: Grade, de: Vector2i, cota_de: float, para: Vector2i, cota_para: float, tamanho := 1, limite := 40000) -> Dictionary:
	var niveis := bl.niveis()
	var diag := 1.5 if grade.regra_diagonal == "1-2-1" else 1.001
	# escadas: pé (andar de baixo) -> degraus -> topo (andar de cima). Nó de degrau: z = -1 - k.
	var pulos := {}
	var alturas := {}  # z do degrau -> altura (m)
	var degraus_em := {}  # casa -> [z dos degraus nela]
	var casa_do := {}  # z do degrau -> casa
	for lg in bl.ligacoes:
		var np := _nivel(niveis, float(lg.cota_pe))
		var nt := _nivel(niveis, float(lg.cota_topo))
		if np < 0 or nt < 0:
			continue
		var cp := saida_da_escada(bl, grade, lg, false)
		var ct := saida_da_escada(bl, grade, lg, true)
		var cadeia: Array = [Vector3i(cp.x, cp.y, np)]
		for d in casas_da_escada(grade, lg):
			if d.casa == cp or d.casa == ct:
				continue
			var z := -1 - alturas.size()
			alturas[z] = float(d.cota)
			var cs: Vector2i = d.casa
			casa_do[z] = cs
			if not degraus_em.has(cs):
				degraus_em[cs] = []
			degraus_em[cs].append(z)
			cadeia.append(Vector3i(cs.x, cs.y, z))
		cadeia.append(Vector3i(ct.x, ct.y, nt))
		for k in range(1, cadeia.size()):
			var a: Vector3i = cadeia[k - 1]
			var b: Vector3i = cadeia[k]
			var dx := absi(b.x - a.x)
			var dz := absi(b.y - a.y)
			var passo := float(maxi(1, maxi(dx, dz))) if (dx > 1 or dz > 1) else (diag if dx == 1 and dz == 1 else 1.0)
			if not pulos.has(a):
				pulos[a] = []
			if not pulos.has(b):
				pulos[b] = []
			pulos[a].append([b, passo])
			pulos[b].append([a, passo])
	var ini := _no(niveis, degraus_em, alturas, de, cota_de)
	var fim := _no(niveis, degraus_em, alturas, para, cota_para)
	# casa do chão embaixo da escada: o alvo é o degrau que fica em cima dela (o mais perto)
	# (ou no buraco do piso de cima, onde a escada chega): o alvo é o degrau mais perto dali
	var sem_chao := fim.z >= 0 and fim.z != 1 << 20 and bl.na_escada(grade.centro(para), float(niveis[fim.z]), true)
	if sem_chao and not casa_do.is_empty():
		var melhor := 1 << 20
		var dist := INF
		for z in casa_do:
			var c: Vector2i = casa_do[z]
			var dd := float(maxi(absi(c.x - para.x), absi(c.y - para.y))) + absf(float(alturas[z]) - cota_para) * 0.01
			if dd < dist:
				dist = dd
				melhor = z
		if melhor == 1 << 20 or dist > 1.5:
			return {}  # longe de qualquer degrau: não há chão ali
		fim = Vector3i(casa_do[melhor].x, casa_do[melhor].y, melhor)
		para = casa_do[melhor]
	if ini.z == 1 << 20 or fim.z == 1 << 20:
		return {}
	if fim.z >= 0 and (not _cabe(bl, grade, para, float(niveis[fim.z]), tamanho) or _na_escada(bl, grade, para, float(niveis[fim.z]), tamanho)):
		return {}
	var aberto := Heap.new()
	var custo := {ini: 0.0}
	var veio := {}
	aberto.poe(_h(de, para, diag), ini)
	var visitadas := 0
	while not aberto.vazio():
		var atual: Vector3i = aberto.tira()
		if atual == fim:
			var lista: Array[Vector2i] = []
			var cotas: Array[float] = []
			var x := atual
			while true:
				lista.push_front(Vector2i(x.x, x.y))
				cotas.push_front(float(niveis[x.z]) if x.z >= 0 else float(alturas[x.z]))
				if not veio.has(x):
					break
				x = veio[x]
			return {"casas": lista, "cotas": cotas, "custo": custo[atual]}
		visitadas += 1
		if visitadas > limite:
			break
		var aqui := Vector2i(atual.x, atual.y)
		var vizinhos: Array = []
		if atual.z >= 0:  # no degrau só se vai para o degrau de cima ou de baixo
			for dv in VIZINHAS:
				var prox: Vector2i = aqui + dv
				var passo := diag if dv.x != 0 and dv.y != 0 else 1.0
				vizinhos.append([Vector3i(prox.x, prox.y, atual.z), passo, true])
		for pl in pulos.get(atual, []):
			vizinhos.append([pl[0], pl[1], false])
		for v in vizinhos:
			var prox: Vector3i = v[0]
			var novo: float = custo[atual] + float(v[1])
			if custo.has(prox) and custo[prox] <= novo:
				continue
			if v[2]:
				var cota := float(niveis[atual.z])
				var casa := Vector2i(prox.x, prox.y)
				if not pode_passo(bl, grade, aqui, casa, tamanho, cota) or not _cabe(bl, grade, casa, cota, tamanho) or _na_escada(bl, grade, casa, cota, tamanho):
					continue
			custo[prox] = novo
			veio[prox] = atual
			aberto.poe(novo + _h(Vector2i(prox.x, prox.y), para, diag), prox)
	return {}


## Nó do A* para uma casa numa altura: o degrau que está nessa casa e altura, senão o andar.
## z = 1 << 20: não há andar nem degrau ali.
static func _no(niveis: Array, degraus_em: Dictionary, alturas: Dictionary, casa: Vector2i, cota: float) -> Vector3i:
	var melhor := 1 << 20
	var dist := 0.3
	for z in degraus_em.get(casa, []):
		var d := absf(float(alturas[z]) - cota)
		if d < dist:
			dist = d
			melhor = z
	if melhor == 1 << 20:
		var n := _nivel(niveis, cota)
		if n >= 0:
			melhor = n
	return Vector3i(casa.x, casa.y, melhor)


## Casas da escada, do pé ao topo, cada uma com a altura do degrau em que se pisa nela: [{casa, cota}].
## Segue a linha do meio; a altura é a do degrau debaixo do ponto da linha mais perto do centro da casa.
static func casas_da_escada(grade: Grade, lg: Dictionary) -> Array:
	var saida: Array = []
	var L: PackedVector2Array = lg.get("linha", PackedVector2Array())
	if L.size() < 2:
		return saida
	var total := Vetor2D.comprimento(L)
	var passo := maxf(grade.lado_m * 0.2, 0.05)
	var perto := INF
	var s := passo * 0.5
	while s < total:
		var p: Vector2 = Vetor2D.ponto_em(L, s).p
		var casa := grade.casa_de(p)
		var d := p.distance_to(grade.centro(casa))
		if saida.is_empty() or saida[-1].casa != casa:
			saida.append({"casa": casa, "cota": _altura_degrau(lg, p, s / total)})
			perto = d
		elif d < perto:
			perto = d
			saida[-1].cota = _altura_degrau(lg, p, s / total)
		s += passo
	return saida


## Altura (mundo) do degrau debaixo de p; fora de todos, a altura em linha reta pela fração t da subida.
static func _altura_degrau(lg: Dictionary, p: Vector2, t: float) -> float:
	for pz in lg.get("pisadas", []):
		if Geometry2D.is_point_in_polygon(p, pz.poli):
			return float(pz.y)
	return lerpf(float(lg.cota_pe), float(lg.cota_topo), t)


## A casa por onde se entra na escada (topo = false) ou se sai dela em cima (topo = true): a primeira
## saída com piso e sem parede no caminho (reto, depois pelos lados). Escada que bate numa parede sai de lado.
static func saida_da_escada(bl: Bloqueios, grade: Grade, lg: Dictionary, topo: bool) -> Vector2i:
	var lista: Array = lg.get("topos" if topo else "pes", [lg.topo if topo else lg.pe])
	var cota := float(lg.cota_topo if topo else lg.cota_pe)
	var dentro: Vector2 = lg.get("dentro_topo" if topo else "dentro_pe", lista[0])
	for p: Vector2 in lista:
		var casa := grade.casa_de(p)
		var c := grade.centro(casa)
		var em_cima := false  # a casa não pode ficar em cima (ou embaixo) da própria escada
		for P: PackedVector2Array in lg.get("contornos", []):
			em_cima = em_cima or Geometry2D.is_point_in_polygon(c, P)
		if not em_cima and bl.tem_piso(c, cota) and not bl.cruza_sem(dentro, c, String(lg.id), Bloqueios.MOV, cota):
			return casa
	return grade.casa_de(lista[0])


## Alguma casa que o token ocuparia fica em cima/embaixo de uma escada desse andar (pelo chão não se entra)?
static func _na_escada(bl: Bloqueios, grade: Grade, casa: Vector2i, cota: float, tamanho: int) -> bool:
	if bl.ligacoes.is_empty():
		return false
	for o in grade.casas_ocupadas(casa, tamanho):
		if bl.na_escada(grade.centro(o), cota):
			return true
	return false


## O token cabe na casa (todas as casas que ocupa têm piso nesse andar)?
static func _cabe(bl: Bloqueios, grade: Grade, casa: Vector2i, cota: float, tamanho: int) -> bool:
	for o in grade.casas_ocupadas(casa, tamanho):
		if not bl.tem_piso(grade.centro(o), cota):
			return false
	return true


static func _nivel(niveis: Array, cota: float) -> int:
	for i in niveis.size():
		if absf(float(niveis[i]) - cota) < 0.5:
			return i
	return -1


## Casas que um pulo de escada custa.
static func _pulo(a: Vector2i, b: Vector2i) -> int:
	return maxi(1, maxi(absi(b.x - a.x), absi(b.y - a.y)))


## Casas de um caminho entre andares ({casas, cotas} de achar_andares): anda + escadas.
static func casas_andares(grade: Grade, r: Dictionary) -> int:
	var cs: Array = r.get("casas", [])
	var ct: Array = r.get("cotas", [])
	var n := 0
	var trecho: Array = []
	for i in cs.size():
		if i > 0 and absf(float(ct[i]) - float(ct[i - 1])) > 0.01:
			n += casas(grade, trecho) + _pulo(cs[i - 1], cs[i])
			trecho = []
		trecho.append(cs[i])
	return n + casas(grade, trecho)


## Quantas casas o caminho custa, pela regra de diagonal da grade.
static func casas(grade: Grade, cam: Array) -> int:
	var n := 0
	var diagonais := 0
	for i in range(1, cam.size()):
		var d: Vector2i = cam[i] - cam[i - 1]
		if d.x != 0 and d.y != 0:
			diagonais += 1
			n += 2 if grade.regra_diagonal == "1-2-1" and diagonais % 2 == 0 else 1
		else:
			n += 1
	return n


static func _h(a: Vector2i, b: Vector2i, diag: float) -> float:
	var dx := absi(a.x - b.x)
	var dz := absi(a.y - b.y)
	return (maxi(dx, dz) - mini(dx, dz)) + mini(dx, dz) * diag


## Fila de prioridade simples (menor custo sai primeiro).
class Heap:
	var _p: Array[float] = []
	var _v: Array = []

	func vazio() -> bool:
		return _p.is_empty()

	func poe(p: float, v: Variant) -> void:
		_p.append(p)
		_v.append(v)
		var i := _p.size() - 1
		while i > 0:
			var pai := (i - 1) >> 1
			if _p[pai] <= _p[i]:
				break
			_troca(i, pai)
			i = pai

	func tira() -> Variant:
		var topo = _v[0]
		var ult := _p.size() - 1
		_troca(0, ult)
		_p.remove_at(ult)
		_v.remove_at(ult)
		var i := 0
		var n := _p.size()
		while true:
			var e := 2 * i + 1
			var d := e + 1
			var m := i
			if e < n and _p[e] < _p[m]:
				m = e
			if d < n and _p[d] < _p[m]:
				m = d
			if m == i:
				break
			_troca(i, m)
			i = m
		return topo

	func _troca(i: int, j: int) -> void:
		var tp := _p[i]
		_p[i] = _p[j]
		_p[j] = tp
		var tv = _v[i]
		_v[i] = _v[j]
		_v[j] = tv
