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
			parou_no_tempo = true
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


## Grade de superfícies do último par (bloqueios, grade): refeita quando os bloqueios mudam (receita, portas).
static var _sup: Superficies = null
static var visitadas_ultimo := 0  ## nós que o último achar_chaos abriu (medida)
static var parou_no_tempo := false  ## o último achar parou por tempo ou pelo limite de casas (não se sabe se há caminho)
## Até quanto a altura pedida pode ficar do chão da casa (um degrau e um pouco).
const ALCANCE := Bloqueios.DEGRAU + 0.1


static func superficies(bl: Bloqueios, grade: Grade) -> Superficies:
	# a grade pela medida, não pelo objeto: EditorCena.grade faz uma nova a cada pedido (e refazer a grade de
	# superfícies a cada quadro custava ~6 ms parado, com a região do token recomeçando sempre)
	if _sup == null or not is_same(_sup.bl, bl) or not _sup.grade.igual(grade):
		_sup = Superficies.de(bl, grade)
	return _sup


## Os Bloqueios trocaram por uma cópia que só mudou na caixa (porta): a grade de superfícies guardada passa
## para a nova sem começar do zero.
static func trocar_bloqueios(velho: Bloqueios, novo: Bloqueios, caixa: Rect2) -> void:
	if _sup != null and is_same(_sup.bl, velho):
		_sup = _sup.para(novo, caixa)


## Caminho entre andares, escadas, terreno e telhados: A* sobre os chãos da grade de superfícies
## (Superficies). A escada é andada degrau por degrau; o token pode parar no meio dela (cota = altura do
## degrau). Devolve {casas: Array[Vector2i], cotas: Array[float], custo: float} ou {} se não há caminho.
## limite_us: tempo máximo (a prévia do mouse não pode travar a tela); estourou = {} e parou_no_tempo.
static func achar_andares(bl: Bloqueios, grade: Grade, de: Vector2i, cota_de: float, para: Vector2i, cota_para: float, tamanho := 1, limite := 40000, limite_us := INF) -> Dictionary:
	var s := superficies(bl, grade)
	var ini := s.no_em(de, cota_de, ALCANCE)
	var fim := destino(s, para, cota_para)
	parou_no_tempo = false
	if ini == Superficies.SEM or fim == Superficies.SEM:
		return {}
	return achar_chaos(s, ini, fim, tamanho, limite, limite_us)


## O chão onde se quer chegar: o da casa na altura pedida; embaixo de uma escada (ou no buraco dela, no
## andar de cima) não há chão: o alvo é o degrau mais perto, na casa ou numa vizinha. SEM se não há.
static func destino(s: Superficies, para: Vector2i, cota: float) -> Vector3i:
	var no := s.no_em(para, cota, ALCANCE)
	if no != Superficies.SEM or not s.bl.na_escada(s.grade.centro(para), cota, true):
		return no
	var melhor := Superficies.SEM
	var dist := INF
	for dv in [Vector2i.ZERO] + VIZINHAS:
		var c: Vector2i = para + dv
		var lista := s.chaos(c)
		for i in lista.size():
			if lista[i].tipo != "degrau":
				continue
			var d := float(maxi(absi(dv.x), absi(dv.y))) + absf(float(lista[i].y) - cota) * 0.01
			if d < dist:
				dist = d
				melhor = Vector3i(c.x, c.y, i)
	return melhor


## A* de um chão a outro (nós da Superficies). Regiões já conhecidas respondem "sem caminho" na hora.
## Token grande (tamanho x tamanho casas, "de" no canto): cada casa que ocupa tem que ter o mesmo chão e
## passar junto (na escada não se confere: ela é estreita para todos, como antes).
static func achar_chaos(s: Superficies, ini: Vector3i, fim: Vector3i, tamanho := 1, limite := 40000, limite_us := INF) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	if s.ligados_se_souber(ini, fim) == 0:
		return {}
	if tamanho > 1 and not _cabe(s, fim, tamanho):
		return {}
	var diag := 1.5 if s.grade.regra_diagonal == "1-2-1" else 1.001
	var para := Vector2i(fim.x, fim.y)
	var aberto := Heap.new()
	var custo := {ini: 0.0}
	var veio := {}
	aberto.poe(_h(Vector2i(ini.x, ini.y), para, diag), ini)
	var visitadas := 0
	while not aberto.vazio():
		var atual: Vector3i = aberto.tira()
		visitadas_ultimo = visitadas
		if atual == fim:
			var lista: Array[Vector2i] = []
			var cotas: Array[float] = []
			var x := atual
			while true:
				lista.push_front(Vector2i(x.x, x.y))
				cotas.push_front(float(s.chao(x).y))
				if not veio.has(x):
					break
				x = veio[x]
			return {"casas": lista, "cotas": cotas, "custo": custo[atual]}
		visitadas += 1
		if visitadas > limite:
			parou_no_tempo = true
			break
		if visitadas % 32 == 0 and Time.get_ticks_usec() - t0 > limite_us:
			parou_no_tempo = true
			break
		var degrau: bool = s.chao(atual).tipo == "degrau"
		for prox: Vector3i in s.ligacoes(atual):
			var dx := absi(prox.x - atual.x)
			var dz := absi(prox.y - atual.y)
			var passo := float(maxi(dx, dz)) if (dx > 1 or dz > 1) else (diag if dx == 1 and dz == 1 else 1.0)
			var novo: float = custo[atual] + passo
			if custo.has(prox) and custo[prox] <= novo:
				continue
			if tamanho > 1 and not degrau and s.chao(prox).tipo != "degrau" and not _passo_grande(s, atual, prox, tamanho):
				continue
			custo[prox] = novo
			veio[prox] = atual
			aberto.poe(novo + _h(Vector2i(prox.x, prox.y), para, diag), prox)
	return {}


## O chão da casa que faz par com o chão A de outra casa do mesmo token: o mais perto na altura, até um
## degrau (o token grande na porta fica meio no terreno, meio no piso); piso com piso, só o mesmo andar.
## SEM se não há.
static func _par(s: Superficies, casa: Vector2i, A: Dictionary) -> Vector3i:
	var lista := s.chaos(casa)
	var melhor := Superficies.SEM
	var dist := INF
	for i in lista.size():
		var B: Dictionary = lista[i]
		if B.tipo == "degrau":
			continue
		var tol := Superficies.MESMO if A.tipo == "piso" and B.tipo == "piso" else (Superficies.PULO if A.tipo == "telhado" or B.tipo == "telhado" else Bloqueios.DEGRAU)
		var d := absf(float(B.y) - float(A.y))
		if d <= tol and d < dist:
			dist = d
			melhor = Vector3i(casa.x, casa.y, i)
	return melhor


## O token grande cabe com o canto no nó (todas as casas que ocupa têm o par do chão)?
static func _cabe(s: Superficies, no: Vector3i, tamanho: int) -> bool:
	var A := s.chao(no)
	for o in s.grade.casas_ocupadas(Vector2i(no.x, no.y), tamanho):
		if _par(s, o, A) == Superficies.SEM:
			return false
	return true


## O token grande passa do nó a para o b (cada casa que ocupa dá o mesmo passo)?
static func _passo_grande(s: Superficies, a: Vector3i, b: Vector3i, tamanho: int) -> bool:
	var A := s.chao(a)
	var B := s.chao(b)
	var ca := Vector2i(a.x, a.y)
	var cb := Vector2i(b.x, b.y)
	for o in s.grade.casas_ocupadas(Vector2i.ZERO, tamanho):
		var na := _par(s, ca + o, A)
		var nb := _par(s, cb + o, B)
		if na == Superficies.SEM or nb == Superficies.SEM or not s.passa(ca + o, s.chao(na), cb + o, s.chao(nb)):
			return false
	return true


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
		# troca de altura = escada ou pulo; no relevo (casa vizinha, a altura do chão muda um pouco) é passo
		if i > 0 and absf(float(ct[i]) - float(ct[i - 1])) > 0.01 and (_pulo(cs[i - 1], cs[i]) > 1 or absf(float(ct[i]) - float(ct[i - 1])) > 1.2):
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
