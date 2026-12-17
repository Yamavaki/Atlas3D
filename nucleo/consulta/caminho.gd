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
