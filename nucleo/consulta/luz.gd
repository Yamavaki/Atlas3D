class_name Luz
extends RefCounted
## Luz lógica: quanto cada fonte ilumina um ponto, respeitando paredes e portas fechadas (máscara LUZ).
## Entrada: Bloqueios e a lista "luzes" da receita. Saída: intensidade 0..1 e polígonos de luz.
## Serve para a regra (o token está no claro?) e para a luz pintada do nível baixo: os dois usam a mesma conta.


## Luzes da receita no formato da consulta: [{id, p: Vector2, cota, alcance, cor: Color, energia}].
## A cota de cada luz é a do andar em que ela está (o piso mais alto abaixo dela).
static func da_receita(dados: Dictionary) -> Array:
	var pisos: Array = [0.0]
	for c in dados.get("construcoes", []):
		for a in c.get("andares", []):
			pisos.append(float(c.get("pos", [0, 0, 0])[1]) + float(a.get("cota_m", 0)))
	var saida: Array = []
	for l in dados.get("luzes", []):
		var pos: Array = l.get("pos", [0, 2, 0])
		var cota := 0.0
		for y in pisos:
			if y <= float(pos[1]) - 0.05 and y > cota:
				cota = y
		saida.append({
			"id": String(l.get("id", "")),
			"p": Vector2(float(pos[0]), float(pos[2])),
			"cota": cota,
			"alcance": float(l.get("alcance_m", 8.0)),
			"cor": Color.from_string(String(l.get("cor", "#ffad5c")), Color.ORANGE),
			"energia": float(l.get("energia", 2.0)),
		})
	return saida


## Queda suave: 1 no centro, 0 no alcance.
static func queda(dist: float, alcance: float) -> float:
	if dist >= alcance:
		return 0.0
	var t := 1.0 - dist / alcance
	return t * t


## Quanto o ponto p está iluminado (0..1, somando as luzes que o alcançam sem parede no meio).
static func em(bl: Bloqueios, luzes: Array, p: Vector2, cota := 0.0) -> float:
	var total := 0.0
	for l in luzes:
		var d: float = p.distance_to(l.p)
		if d >= float(l.alcance) or absf(float(l.cota) - cota) > 0.5:
			continue
		if bl and bl.cruza(l.p, p, Bloqueios.LUZ, cota):
			continue
		total += queda(d, float(l.alcance))
	return minf(total, 1.0)


## Polígono até onde cada luz chega: {id: PackedVector2Array}.
static func poligonos(bl: Bloqueios, luzes: Array) -> Dictionary:
	var saida := {}
	for l in luzes:
		saida[l.id] = Visao.poligono(bl, l.p, float(l.alcance), Bloqueios.LUZ, float(l.cota))
	return saida
