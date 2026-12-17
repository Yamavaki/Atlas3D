class_name Emendas
extends RefCounted
## Emendas das paredes de um grafo (L, T, cruz, ângulo qualquer), em planta.
## Entrada: pontos dos nós e trechos com espessura. Saída: o polígono de cada trecho, com as pontas
## cortadas no encontro com os vizinhos, e o "miolo" de cada nó onde três ou mais paredes se encontram.
## Os polígonos não se sobrepõem nem deixam fresta: a soma das áreas é a área ocupada pelas paredes.
##
## Lados: andando de "de" para "para", o lado A fica na normal (-dz, dx) e o lado B no oposto.
## material_a pinta o lado A; material_b pinta o lado B.

## Acima deste múltiplo da espessura o canto em ponta vira chanfro (ângulos muito fechados).
const LIMITE_PONTA := 8.0


## nos: {id: Vector2}; trechos: [{id, de, para, espessura_m}].
## Devolve {
##   trechos: {id: {poli: [B ini, B fim, A fim, A ini], a: [ini, fim], b: [ini, fim], dir: Vector2,
##                  comp: float, ponta_de: bool, ponta_para: bool}},
##   miolos: {id_no: {poli: PackedVector2Array, trechos: [ids]}},
##   grau: {id_no: int}
## }
## ponta_de / ponta_para: a ponta está solta (nó com uma parede só) e precisa de tampa.
static func calcular(nos: Dictionary, trechos: Array) -> Dictionary:
	# chegadas em cada nó: {t, u (direção saindo do nó), h (meia espessura), ponta ("de"/"para")}
	var chegadas := {}
	var validos := {}
	var pares := {}
	for t in trechos:
		var de := String(t.get("de", ""))
		var para := String(t.get("para", ""))
		if de == para or not nos.has(de) or not nos.has(para):
			continue
		var p0: Vector2 = nos[de]
		var p1: Vector2 = nos[para]
		var comp := p0.distance_to(p1)
		if comp < 1e-6:
			continue
		var par := de + "|" + para if de < para else para + "|" + de
		if pares.has(par):
			continue  # trecho repetido entre os mesmos nós: fica o primeiro
		pares[par] = true
		var id := String(t.get("id", ""))
		var d := (p1 - p0) / comp
		var h := float(t.get("espessura_m", 0.3)) * 0.5
		validos[id] = {"de": de, "para": para, "dir": d, "comp": comp, "h": h}
		_junta(chegadas, de, {"t": id, "u": d, "h": h, "ponta": "de"})
		_junta(chegadas, para, {"t": id, "u": -d, "h": h, "ponta": "para"})

	# cantos em cada nó: para cada chegada, o ponto do lado + (normal à esquerda de u) e do lado -
	var cantos := {}  # "t|ponta" -> {mais, menos}
	var miolos := {}
	var grau := {}
	for id_no in chegadas:
		var N: Vector2 = nos[id_no]
		var L: Array = chegadas[id_no]
		L.sort_custom(func(p, q): return p.u.angle() < q.u.angle())
		var k := L.size()
		grau[id_no] = k
		for e in L:
			cantos[e.t + "|" + e.ponta] = {"mais": N + _esq(e.u) * e.h, "menos": N - _esq(e.u) * e.h}
		if k == 1:
			continue
		for i in k:
			var e: Dictionary = L[i]
			var f: Dictionary = L[(i + 1) % k]
			# vão entre e (lado +) e f (lado -)
			var P1: Vector2 = N + _esq(e.u) * e.h
			var P2: Vector2 = N - _esq(f.u) * f.h
			var den: float = e.u.cross(f.u)
			if absf(den) < 1e-9:
				continue  # paralelas (parede que segue reta, ou que volta): cada uma termina no nó
			var s: float = (P2 - P1).cross(f.u) / den
			var r: float = (P2 - P1).cross(e.u) / den
			var lim := LIMITE_PONTA * maxf(e.h, f.h)
			if absf(s) > lim or absf(r) > lim:
				continue  # ponta longa demais: chanfra (o miolo fecha o buraco)
			var X: Vector2 = P1 + e.u * s
			cantos[e.t + "|" + e.ponta].mais = X
			cantos[f.t + "|" + f.ponta].menos = X
		# miolo: os cantos em volta do nó, na ordem dos ângulos
		var M := PackedVector2Array()
		var ids: Array = []
		for e in L:
			var c: Dictionary = cantos[e.t + "|" + e.ponta]
			_poe(M, c.menos)
			_poe(M, c.mais)
			ids.append(e.t)
		if M.size() > 2 and M[0].distance_to(M[M.size() - 1]) < 1e-6:
			M.remove_at(M.size() - 1)
		if M.size() >= 3 and absf(Vetor2D.area(M)) > 1e-7:
			miolos[id_no] = {"poli": M, "trechos": ids}

	var saida := {}
	for id in validos:
		var v: Dictionary = validos[id]
		var ci: Dictionary = cantos[id + "|de"]
		var cf: Dictionary = cantos[id + "|para"]
		# no nó "de", u = dir: lado + é o lado A. No nó "para", u = -dir: lado + é o lado B.
		var a_ini: Vector2 = ci.mais
		var b_ini: Vector2 = ci.menos
		var a_fim: Vector2 = cf.menos
		var b_fim: Vector2 = cf.mais
		saida[id] = {
			"poli": PackedVector2Array([b_ini, b_fim, a_fim, a_ini]),
			"a": [a_ini, a_fim],
			"b": [b_ini, b_fim],
			"dir": v.dir,
			"comp": v.comp,
			"ponta_de": int(grau.get(v.de, 0)) == 1,
			"ponta_para": int(grau.get(v.para, 0)) == 1,
		}
	return {"trechos": saida, "miolos": miolos, "grau": grau}


## Normal à esquerda (giro de +90° no sentido de Vector2.angle()).
static func _esq(u: Vector2) -> Vector2:
	return Vector2(-u.y, u.x)


static func _junta(d: Dictionary, chave: String, v: Dictionary) -> void:
	if not d.has(chave):
		d[chave] = []
	d[chave].append(v)


static func _poe(P: PackedVector2Array, p: Vector2) -> void:
	if P.is_empty() or P[P.size() - 1].distance_to(p) > 1e-6:
		P.append(p)
