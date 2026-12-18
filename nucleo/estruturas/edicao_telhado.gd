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
	var o := opc.duplicate()
	var area: Array = []
	if opc.has("ponto") and cam.size() >= 4:
		area = predio_em(Receita.resolver(dados, cam), opc.ponto)
		if area.is_empty():
			return _vazio()
		o["area"] = area
	var alas := alas_automaticas(c, o)
	if alas.is_empty():
		return _vazio()
	for a: Dictionary in alas:
		a.id = ids.novo("al")
	var velhos: Array = c.get("telhados", [])
	if not area.is_empty() and not velhos.is_empty():
		# só a casa escolhida: as alas das outras casas (e os detalhes delas) ficam como estão
		var t0: Dictionary = (velhos[0] as Dictionary).duplicate(true)
		var ficam: Array = []
		for a in t0.get("alas", []):
			if not _dentro_da_casa(_poli(a.contorno), area):
				ficam.append(a)
		t0["alas"] = ficam + alas
		var op0 := Operacoes.muda(dados, cc, {"telhados": [t0] + velhos.slice(1)})
		return {"ops": [op0] if not op0.is_empty() else [], "nome": "Telhado automático da casa"}
	var t := {"id": ids.novo("tl"), "material": String(opc.get("material", "telhado")), "alas": alas, "auto": true}
	var op := Operacoes.muda(dados, cc, {"telhados": [t]})
	return {"ops": [op] if not op.is_empty() else [], "nome": "Telhado automático"}


## Planta da casa do ponto p no andar: os cômodos ligados (paredes que se tocam) ao cômodo que tem p.
## [] se p não está em cômodo. Várias casas desenhadas na mesma construção são separadas assim.
static func predio_em(andar_d: Dictionary, p: Vector2) -> Array:
	var pl := Planta.do_andar(andar_d)
	var comodos: Array = pl.comodos
	var inicio := -1
	for i in comodos.size():
		if Geometry2D.is_point_in_polygon(p, comodos[i].contorno):
			inicio = i
	if inicio < 0:
		return []
	var visto := {inicio: true}
	var fila: Array[int] = [inicio]
	while not fila.is_empty():
		var i: int = fila.pop_back()
		var nos_i := {}
		for n in comodos[i].nos:
			nos_i[String(n)] = true
		for j in comodos.size():
			if visto.has(j):
				continue
			for n in comodos[j].nos:
				if nos_i.has(String(n)):
					visto[j] = true
					fila.append(j)
					break
	var saida: Array = []
	for i in visto:
		saida.append(comodos[i].contorno)
	return saida


## O polígono P cai na planta da casa (área)? Encosta não conta.
static func _dentro_da_casa(P: PackedVector2Array, area: Array) -> bool:
	for A: PackedVector2Array in area:
		for parte in Geometry2D.intersect_polygons(P, A):
			if absf(Vetor2D.area(parte)) > 0.05:
				return true
	return false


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


## Muda uma ala à mão: o telhado deixa de ser "automático" (o botão Automático refaz tudo de novo).
static func mudar_ala_a_mao(dados: Dictionary, cam: Array, id_telhado: String, id_ala: String, campos: Dictionary) -> Dictionary:
	var r := mudar_ala(dados, cam, id_telhado, id_ala, campos)
	var op_t := Operacoes.muda(dados, cam.slice(0, 2) + ["telhados", id_telhado], {"auto": null})
	if not r.ops.is_empty() and not op_t.is_empty() and op_t.de.get("auto") != null:
		r.ops.append(op_t)
	return r


## Altura (m, na construção) onde nasce uma ala desenhada no andar A sobre o retângulo lo..hi:
## no topo da parede mais alta deste andar que passa no retângulo; sem parede ali, no chão do andar
## (desenhar no 2º andar vazio põe o telhado em cima do 1º, pedido do Gustavo).
static func base_da_ala(A: Dictionary, lo: Vector2, hi: Vector2) -> float:
	var cota := float(A.get("cota_m", 0.0))
	var pe := float(A.get("pe_direito_m", 3.0))
	var caixa := Rect2(lo, hi - lo).grow(0.3)
	var X := Planta.expandir(A, 4, 1.0)
	var nos := Planta.pontos(X)
	var topo := -INF
	for t in X.get("trechos", []):
		if not nos.has(String(t.de)) or not nos.has(String(t.para)):
			continue
		var a: Vector2 = nos[String(t.de)]
		var b: Vector2 = nos[String(t.para)]
		if _segmento_na_caixa(a, b, caixa):
			topo = maxf(topo, EdicaoAndares.altura_trecho(t, pe))
	return cota + (topo if topo > -INF else 0.0)


static func _segmento_na_caixa(a: Vector2, b: Vector2, r: Rect2) -> bool:
	if r.has_point(a) or r.has_point(b):
		return true
	var c := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		if Geometry2D.segment_intersects_segment(a, b, c[i], c[(i + 1) % 4]) != null:
			return true
	return false


## Ala nova à mão: retângulo de a até b (espaço da construção) em cima do andar do caminho "cam", apoiada
## no topo das paredes dele (dá telhado num andar do meio, com outro andar subindo ao lado). opc: tipo,
## inclinacao_graus, beiral_m. Entra no primeiro telhado da casa (ou cria um). Devolve também "ala" e "telhado".
static func nova_ala(dados: Dictionary, cam: Array, a: Vector2, b: Vector2, opc := {}) -> Dictionary:
	if cam.size() < 4:
		return _vazio()
	var cc := cam.slice(0, 2)
	var c = Receita.resolver(dados, cc)
	var A = Receita.resolver(dados, cam)
	if typeof(c) != TYPE_DICTIONARY or typeof(A) != TYPE_DICTIONARY:
		return _vazio()
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y))
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y))
	if hi.x - lo.x < 0.5 or hi.y - lo.y < 0.5:
		return _vazio()
	var ids := _Ids.new(dados, c)
	var ala := {"id": ids.novo("al"), "tipo": String(opc.get("tipo", "quatro")),
		"base_m": snappedf(base_da_ala(A, lo, hi), 0.001),
		"contorno": [[lo.x, lo.y], [hi.x, lo.y], [hi.x, hi.y], [lo.x, hi.y]],  # anti-horário (z para baixo)
		"inclinacao_graus": float(opc.get("inclinacao_graus", Telhado.INCLINACAO))}
	if opc.has("beiral_m"):
		ala["beiral_m"] = float(opc.beiral_m)
	if Vetor2D.area(_poli(ala.contorno)) < 0.0:
		ala.contorno.reverse()
	var tels: Array = c.get("telhados", [])
	var ops: Array = []
	var tid := ""
	if tels.is_empty():
		tid = ids.novo("tl")
		ops.append(Operacoes.cria(cc + ["telhados"], {"id": tid, "material": "telhado", "alas": [ala]}))
		if not c.has("telhados"):
			ops.push_front(Operacoes.muda(dados, cc, {"telhados": []}))
	else:
		tid = String(tels[0].get("id", ""))
		ops.append(Operacoes.cria(cc + ["telhados", tid, "alas"], ala))
		var op_t := Operacoes.muda(dados, cc + ["telhados", tid], {"auto": null})
		if op_t.de.get("auto") != null:
			ops.append(op_t)
	return {"ops": ops, "nome": "Ala de telhado", "ala": String(ala.id), "telhado": tid}


## Tira uma ala; a última leva o telhado junto.
static func apagar_ala(dados: Dictionary, cam: Array, id_telhado: String, id_ala: String) -> Dictionary:
	var cc := cam.slice(0, 2)
	var t = Receita.resolver(dados, cc + ["telhados", id_telhado])
	if typeof(t) != TYPE_DICTIONARY:
		return _vazio()
	var op: Dictionary
	if t.get("alas", []).size() <= 1:
		op = Operacoes.apaga(dados, cc + ["telhados"], id_telhado)
	else:
		op = Operacoes.apaga(dados, cc + ["telhados", id_telhado, "alas"], id_ala)
	if op.is_empty():
		return _vazio()
	var ops: Array = [op]
	var op_t := Operacoes.muda(dados, cc + ["telhados", id_telhado], {"auto": null})
	if t.get("alas", []).size() > 1 and op_t.de.get("auto") != null:
		ops.append(op_t)
	return {"ops": ops, "nome": "Tirar ala do telhado"}


## Troca um lado da ala entre água (o telhado sobe dele) e oitão (parede em triângulo). Lado = índice no
## contorno já em sentido anti-horário (o de lado_perto, com o contorno de ala_em).
static func alternar_oitao(dados: Dictionary, cam: Array, id_telhado: String, id_ala: String, lado: int) -> Dictionary:
	var a = Receita.resolver(dados, cam.slice(0, 2) + ["telhados", id_telhado, "alas", id_ala])
	if typeof(a) != TYPE_DICTIONARY or String(a.get("tipo", "quatro")) in ["plano", "cone", "cupula"]:
		return _vazio()
	var A := Telhado._ala(a, 1, "")
	if A == null or lado < 0 or lado >= A.P.size():
		return _vazio()
	var oi: Array = []
	for i in A.oitoes:
		oi.append(i)
	if lado in oi:
		oi.erase(lado)
	else:
		oi.append(lado)
	oi.sort()
	if oi.size() >= A.P.size():
		return _vazio()  # sem nenhuma água não há telhado
	var r := mudar_ala_a_mao(dados, cam, id_telhado, id_ala, {"oitoes": oi})
	r.nome = "Oitão" if lado in oi else "Água"
	r.erase("junta")
	return r


## Água-furtada: ala pequena de duas águas saindo do lado "lado" da ala (no ponto t de 0 a 1 ao longo dele),
## com a cumeeira em pé ao lado, oitão na frente e bochechas (saia) da parede. largura ao longo do lado,
## fundo para dentro. A parte que fica dentro do telhado principal some (a ala mais alta vence).
static func agua_furtada(dados: Dictionary, cam: Array, id_telhado: String, id_ala: String, lado: int, t := 0.5, largura := 2.0, fundo := 2.5) -> Dictionary:
	var cc := cam.slice(0, 2)
	var c = Receita.resolver(dados, cc)
	var a = Receita.resolver(dados, cc + ["telhados", id_telhado, "alas", id_ala])
	if typeof(c) != TYPE_DICTIONARY or typeof(a) != TYPE_DICTIONARY:
		return _vazio()
	var A := Telhado._ala(a, 1, "")
	if A == null or lado < 0 or lado >= A.P.size():
		return _vazio()
	var p0 := A.P[lado]
	var p1 := A.P[(lado + 1) % A.P.size()]
	var e := (p1 - p0).normalized()
	var meio := p0.lerp(p1, clampf(t, 0.0, 1.0))
	# cone e cúpula (muitos lados curtinhos): a água-furtada passa por cima de vários lados
	var w := (largura if A.P.size() > 8 else minf(largura, p0.distance_to(p1) - 0.2)) * 0.5
	if w < 0.3:
		return _vazio()
	var dentro := A.n[lado] * fundo
	var P := PackedVector2Array([meio - e * w, meio + e * w, meio + e * w + dentro, meio - e * w + dentro])
	if Vetor2D.area(P) < 0.0:
		P.reverse()
	var oi: Array = []
	for i in P.size():
		if absf((P[(i + 1) % 4] - P[i]).normalized().dot(e)) > 0.99:
			oi.append(i)  # frente e fundo (paralelos à parede) são oitões: a cumeeira fica em pé
	var subida := 0.8  # a frente sobe acima do beiral (onde vai a janela)
	var ids := _Ids.new(dados, c)
	var nova := {"id": ids.novo("al"), "tipo": "duas", "base_m": snappedf(A.base + subida, 0.001),
		"contorno": Array(P).map(func(q: Vector2) -> Array: return [snappedf(q.x, 0.001), snappedf(q.y, 0.001)]),
		"oitoes": oi, "inclinacao_graus": 40.0, "beiral_m": 0.15, "saia_m": subida + 0.3,
		"material": String(a.get("material", "telhado"))}
	# janela na frente (o oitão do lado da parede, o mais perto de "meio")
	var frente := -1
	var perto := INF
	for i: int in oi:
		var dm := ((P[i] + P[(i + 1) % 4]) * 0.5).distance_to(meio)
		if dm < perto:
			perto = dm
			frente = i
	if frente >= 0:
		nova["janela"] = {"lado": frente, "largura_m": snappedf(minf(0.9, w * 2.0 - 0.4), 0.01), "altura_m": 1.0}
	return _nova_na_lista(dados, cc, id_telhado, nova, "Água-furtada")


## Lanternim: ala estreita de duas águas, mais alta, ao longo da cumeeira da ala, com saia de vidro embaixo
## (a luz e o ar entram pela faixa em pé).
static func lanternim(dados: Dictionary, cam: Array, id_telhado: String, id_ala: String) -> Dictionary:
	var cc := cam.slice(0, 2)
	var c = Receita.resolver(dados, cc)
	var t = Receita.resolver(dados, cc + ["telhados", id_telhado])
	var a = Receita.resolver(dados, cc + ["telhados", id_telhado, "alas", id_ala])
	if typeof(c) != TYPE_DICTIONARY or typeof(t) != TYPE_DICTIONARY or typeof(a) != TYPE_DICTIONARY:
		return _vazio()
	var A := Telhado._ala(a, 1, "")
	if A == null:
		return _vazio()
	var i0 := Telhado._lado_maior(A.P)
	var e := (A.P[(i0 + 1) % A.P.size()] - A.P[i0]).normalized()
	var n := e.orthogonal()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for q in A.P:
		lo = Vector2(minf(lo.x, q.dot(e)), minf(lo.y, q.dot(n)))
		hi = Vector2(maxf(hi.x, q.dot(e)), maxf(hi.y, q.dot(n)))
	var meio := (lo + hi) * 0.5
	var comp := (hi.x - lo.x) * 0.45
	var larg := maxf(0.8, (hi.y - lo.y) * 0.22)
	var P := PackedVector2Array()
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var x: float = meio.x + s.x * comp * 0.5
		var y: float = meio.y + s.y * larg * 0.5
		P.append(e * x + n * y)
	if Vetor2D.area(P) < 0.0:
		P.reverse()
	var vis := Telhado.pecas(t, 4)
	var centro := e * meio.x + n * meio.y
	var h_topo := Telhado.altura_em(vis, centro)
	var h_borda := INF
	for q in P:
		var h := Telhado.altura_em(vis, q)
		if not is_nan(h):
			h_borda = minf(h_borda, h)
	if is_nan(h_topo) or h_borda == INF:
		return _vazio()
	var base := h_topo + 0.5
	var ids := _Ids.new(dados, c)
	var nova := {"id": ids.novo("al"), "tipo": "duas", "base_m": snappedf(base, 0.001),
		"contorno": Array(P).map(func(q: Vector2) -> Array: return [snappedf(q.x, 0.001), snappedf(q.y, 0.001)]),
		"inclinacao_graus": 25.0, "beiral_m": 0.25, "saia_m": snappedf(base - h_borda + 0.05, 0.001),
		"saia_material": "vidro", "material": String(a.get("material", "telhado"))}
	return _nova_na_lista(dados, cc, id_telhado, nova, "Lanternim")


static func _nova_na_lista(dados: Dictionary, cc: Array, id_telhado: String, nova: Dictionary, nome: String) -> Dictionary:
	var ops: Array = [Operacoes.cria(cc + ["telhados", id_telhado, "alas"], nova)]
	var op_t := Operacoes.muda(dados, cc + ["telhados", id_telhado], {"auto": null})
	if op_t.de.get("auto") != null:
		ops.append(op_t)
	return {"ops": ops, "nome": nome, "ala": String(nova.id), "telhado": id_telhado}


## Chaminé no ponto p (planta da construção) do telhado; tam_m de lado, altura_m acima do telhado.
static func chamine(dados: Dictionary, cam: Array, id_telhado: String, p: Vector2, tam_m := 0.8, altura_m := 1.2) -> Dictionary:
	var cc := cam.slice(0, 2)
	var c = Receita.resolver(dados, cc)
	var t = Receita.resolver(dados, cc + ["telhados", id_telhado])
	if typeof(c) != TYPE_DICTIONARY or typeof(t) != TYPE_DICTIONARY:
		return _vazio()
	var ids := _Ids.new(dados, c)
	for ch in t.get("chamines", []):
		ids.usados[String(ch.get("id", ""))] = true
	var item := {"id": ids.novo("ch"), "p": [snappedf(p.x, 0.01), snappedf(p.y, 0.01)], "tam_m": tam_m, "altura_m": altura_m}
	var ops: Array = []
	if not t.has("chamines"):
		ops.append(Operacoes.muda(dados, cc + ["telhados", id_telhado], {"chamines": []}))
	ops.append(Operacoes.cria(cc + ["telhados", id_telhado, "chamines"], item))
	return {"ops": ops, "nome": "Chaminé", "chamine": String(item.id)}


static func apagar_chamine(dados: Dictionary, cam: Array, id_telhado: String, id_chamine: String) -> Dictionary:
	var op := Operacoes.apaga(dados, cam.slice(0, 2) + ["telhados", id_telhado, "chamines"], id_chamine)
	return {"ops": [op] if not op.is_empty() else [], "nome": "Tirar chaminé"}


## Furo no telhado (claraboia, telhado quebrado): quadrado de lado tam_m em volta de p (planta da construção).
static func furo(dados: Dictionary, cam: Array, id_telhado: String, p: Vector2, tam_m := 1.0) -> Dictionary:
	var cc := cam.slice(0, 2)
	var c = Receita.resolver(dados, cc)
	var t = Receita.resolver(dados, cc + ["telhados", id_telhado])
	if typeof(c) != TYPE_DICTIONARY or typeof(t) != TYPE_DICTIONARY:
		return _vazio()
	var ids := _Ids.new(dados, c)
	for f in t.get("furos", []):
		ids.usados[String(f.get("id", ""))] = true
	var r := tam_m * 0.5
	var cont: Array = []
	for q in [Vector2(-r, -r), Vector2(r, -r), Vector2(r, r), Vector2(-r, r)]:
		cont.append([snappedf(p.x + q.x, 0.01), snappedf(p.y + q.y, 0.01)])
	var item := {"id": ids.novo("fu"), "contorno": cont}
	var ops: Array = []
	if not t.has("furos"):
		ops.append(Operacoes.muda(dados, cc + ["telhados", id_telhado], {"furos": []}))
	ops.append(Operacoes.cria(cc + ["telhados", id_telhado, "furos"], item))
	return {"ops": ops, "nome": "Furo no telhado", "furo": String(item.id)}


static func apagar_furo(dados: Dictionary, cam: Array, id_telhado: String, id_furo: String) -> Dictionary:
	var op := Operacoes.apaga(dados, cam.slice(0, 2) + ["telhados", id_telhado, "furos"], id_furo)
	return {"ops": [op] if not op.is_empty() else [], "nome": "Tirar furo do telhado"}


# ------------------------------------------------------------------ mover detalhes
## Leva a chaminé para p (planta da construção).
static func mover_chamine(dados: Dictionary, cam: Array, id_telhado: String, id_chamine: String, p: Vector2) -> Dictionary:
	var op := Operacoes.muda(dados, cam.slice(0, 2) + ["telhados", id_telhado, "chamines", id_chamine], {"p": [snappedf(p.x, 0.01), snappedf(p.y, 0.01)]})
	return {"ops": [op] if not op.is_empty() else [], "nome": "Mover chaminé"}


## Arrasta o furo por delta (planta da construção).
static func mover_furo(dados: Dictionary, cam: Array, id_telhado: String, id_furo: String, delta: Vector2) -> Dictionary:
	var f = Receita.resolver(dados, cam.slice(0, 2) + ["telhados", id_telhado, "furos", id_furo])
	if typeof(f) != TYPE_DICTIONARY:
		return _vazio()
	var cont: Array = f.get("contorno", []).map(func(q: Array) -> Array: return [snappedf(float(q[0]) + delta.x, 0.01), snappedf(float(q[1]) + delta.y, 0.01)])
	var op := Operacoes.muda(dados, cam.slice(0, 2) + ["telhados", id_telhado, "furos", id_furo], {"contorno": cont})
	return {"ops": [op] if not op.is_empty() else [], "nome": "Mover furo"}


## Direção em que um detalhe de ala (água-furtada, lanternim) anda: a água-furtada corre ao longo da
## parede (o lado da janela, senão o oitão mais comprido); o lanternim ao longo da cumeeira (lado mais
## comprido). Vector2.ZERO = anda livre (ala comum).
static func trilho_da_ala(a: Dictionary) -> Vector2:
	var A := Telhado._ala(a, 1, "")
	if A == null or float(a.get("saia_m", 0.0)) <= 0.01:
		return Vector2.ZERO
	var j: Dictionary = a.get("janela", {})
	var i := -1
	if not j.is_empty():
		i = int(j.get("lado", -1))  # água-furtada: ao longo da frente (a parede)
	elif String(a.get("saia_material", "")) != "vidro" and not A.oitoes.is_empty():
		i = A.oitoes[0]  # água-furtada antiga sem janela: frente e fundo são os oitões
	if i < 0 or i >= A.P.size():
		i = Telhado._lado_maior(A.P)  # lanternim: ao longo da cumeeira
	return (A.P[(i + 1) % A.P.size()] - A.P[i]).normalized()


## Arrasta a ala por delta (planta da construção). Detalhe (água-furtada, lanternim) anda só no trilho dele.
static func mover_ala(dados: Dictionary, cam: Array, id_telhado: String, id_ala: String, delta: Vector2) -> Dictionary:
	var cc := cam.slice(0, 2)
	var a = Receita.resolver(dados, cc + ["telhados", id_telhado, "alas", id_ala])
	if typeof(a) != TYPE_DICTIONARY:
		return _vazio()
	var trilho := trilho_da_ala(a)
	if trilho != Vector2.ZERO:
		delta = trilho * delta.dot(trilho)
	if delta.length() < 0.005:
		return _vazio()
	var cont: Array = a.get("contorno", []).map(func(q: Array) -> Array: return [snappedf(float(q[0]) + delta.x, 0.001), snappedf(float(q[1]) + delta.y, 0.001)])
	var r := mudar_ala_a_mao(dados, cam, id_telhado, id_ala, {"contorno": cont})
	r.nome = "Mover " + ("água-furtada" if a.has("janela") else ("lanternim" if String(a.get("saia_material", "")) == "vidro" else "ala"))
	r.erase("junta")
	return r


## O furo no ponto p (planta da construção): {telhado, furo} ou {}.
static func furo_em(c: Dictionary, p: Vector2) -> Dictionary:
	for t in c.get("telhados", []):
		for f in t.get("furos", []):
			var P := PackedVector2Array()
			for q in f.get("contorno", []):
				P.append(Vector2(float(q[0]), float(q[1])))
			if P.size() >= 3 and Geometry2D.is_point_in_polygon(p, P):
				return {"telhado": String(t.get("id", "")), "furo": String(f.get("id", ""))}
	return {}


## A chaminé no ponto p (planta da construção): {telhado, chamine} ou {}.
static func chamine_em(c: Dictionary, p: Vector2) -> Dictionary:
	for t in c.get("telhados", []):
		for ch in t.get("chamines", []):
			var q: Array = ch.get("p", [0, 0])
			var r := float(ch.get("tam_m", 0.8)) * 0.5 + 0.1
			if absf(p.x - float(q[0])) <= r and absf(p.y - float(q[1])) <= r:
				return {"telhado": String(t.get("id", "")), "chamine": String(ch.get("id", ""))}
	return {}


## A ala do telhado que contém p (espaço da construção): {telhado, ala, contorno (anti-horário)}; a de cima
## vence (a mais alta ali). {} se nenhuma.
static func ala_em(c: Dictionary, p: Vector2) -> Dictionary:
	var melhor := {}
	var h := -INF
	for t in c.get("telhados", []):
		for A: Telhado.Ala in Telhado.alas_de(t, 2):
			if not Geometry2D.is_point_in_polygon(p, A.E):
				continue
			var y: float = A.base
			for pc in A.pecas:
				if Geometry2D.is_point_in_polygon(p, pc.poli):
					y = maxf(y, Telhado.altura_plano(pc.plano, p))
			if y > h:
				h = y
				melhor = {"telhado": String(t.get("id", "")), "ala": A.id, "contorno": A.P, "base": A.base}
	return melhor


## O lado do contorno mais perto de p (até "raio"), ou -1.
static func lado_perto(contorno: PackedVector2Array, p: Vector2, raio: float) -> int:
	var melhor := -1
	var dist := raio
	for i in contorno.size():
		var q := Geometry2D.get_closest_point_to_segment(p, contorno[i], contorno[(i + 1) % contorno.size()])
		if q.distance_to(p) < dist:
			dist = q.distance_to(p)
			melhor = i
	return melhor


# ------------------------------------------------------------------ alas automáticas
const MAX_INCLINACAO := 75.0  ## a ala estreita não passa disto para igualar a cumeeira
const INCLINACAO_TORRE := 60.0  ## cone da torre redonda
const LADOS_REDONDA := 24  ## lados do polígono do cone (24 águas: a 1 m de raio dá menos de 1 cm de erro)


## Centro e raio (x, y, r) se o contorno for um círculo (cômodo de paredes curvas com o mesmo centro); r = 0 se não.
static func circulo_do_contorno(contorno: PackedVector2Array) -> Vector3:
	var n := contorno.size()
	if n < 12:
		return Vector3.ZERO
	var c := Vector2.ZERO
	var area := 0.0
	for i in n:
		var p := contorno[i]
		var q := contorno[(i + 1) % n]
		var x := p.cross(q)
		area += x
		c += (p + q) * x
	if absf(area) < 1e-6:
		return Vector3.ZERO
	c /= 3.0 * area
	var r_min := INF
	var r_max := 0.0
	for p in contorno:
		r_min = minf(r_min, p.distance_to(c))
		r_max = maxf(r_max, p.distance_to(c))
	if r_max - r_min > maxf(0.02 * r_max, 0.01):
		return Vector3.ZERO
	return Vector3(c.x, c.y, (r_min + r_max) * 0.5)


## Polígono regular de LADOS_REDONDA lados que contém o círculo (lados tangentes; anti-horário).
static func _poligono_redondo(c: Vector2, r: float) -> PackedVector2Array:
	var R := r / cos(PI / LADOS_REDONDA)
	var P := PackedVector2Array()
	for i in LADOS_REDONDA:
		P.append(c + Vector2.from_angle(TAU * (i + 0.5) / LADOS_REDONDA) * R)
	return P


static func _ala_nova(tipo: String, base: float, P: PackedVector2Array, extra := {}) -> Dictionary:
	var ala := {
		"id": "", "tipo": tipo, "base_m": snappedf(base, 0.0001),
		"contorno": Array(P).map(func(v: Vector2) -> Array: return [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001)]),
	}
	ala.merge(extra)
	return ala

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
		if opc.has("area"):
			info.comodos = info.comodos.filter(func(q): return _dentro_da_casa(q.contorno, opc.area))
		if info.comodos.is_empty():
			continue
		var cota := float(a.get("cota_m", 0))
		var base := cota + float(a.get("pe_direito_m", 3.0))
		var meia: float = info.espessura * 0.5
		var alas_andar: Array = []
		# torre redonda (cone) e cômodo de muralha com ameias (terraço plano no topo das paredes) saem à parte
		var comuns: Array = []
		for q: Dictionary in info.comodos:
			var topo := float(q.get("topo_m", 0.0))
			var livre := true
			for P: PackedVector2Array in acima:
				if not Geometry2D.intersect_polygons(P, q.contorno).is_empty():
					livre = false
			var circ := circulo_do_contorno(q.contorno)
			if livre and bool(q.get("ameia", false)):
				for C: PackedVector2Array in ([q.contorno] if circ.z > 0.0 else _convexas([q], [])):
					alas_andar.append(_ala_nova("plano", cota + topo - Telhado.PLANO_ALTURA, C, {"beiral_m": 0.0, "terraco": true, "material": String(opc.get("material_terraco", "piso"))}))
			elif livre and circ.z > 0.0:
				var ala := _ala_nova("cone", maxf(base, cota + topo), _poligono_redondo(Vector2(circ.x, circ.y), circ.z + meia),
					{"inclinacao_graus": float(opc.get("inclinacao_torre", INCLINACAO_TORRE)), "redonda": true})
				for k in ["beiral_m", "material"]:
					if opc.has(k):
						ala[k] = opc[k]
				alas_andar.append(ala)
			else:
				comuns.append(q)
		var partes := _retangulos(comuns, acima, info.angulo) if not comuns.is_empty() else []
		if partes.is_empty() and not comuns.is_empty():
			partes = _convexas(comuns, acima)
		var especiais := alas_andar.size()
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
		var normais := alas_andar.slice(especiais)
		normais.sort_custom(func(p, q): return absf(Vetor2D.area(_poli(p.contorno))) > absf(Vetor2D.area(_poli(q.contorno))))
		if bool(opc.get("mesma_cumeeira", true)):
			_mesma_cumeeira(normais, float(opc.get("inclinacao_graus", Telhado.INCLINACAO)))
		saida.append_array(alas_andar.slice(0, especiais))
		saida.append_array(normais)
	# a mais alta primeiro: no empate quem vem antes ganha
	saida.sort_custom(func(p, q): return float(p.base_m) > float(q.base_m) + 0.01)
	return saida


## Cumeeira na mesma altura (pedido do Gustavo, 17/12): no mesmo andar, a ala mais estreita fica mais
## inclinada para a cumeeira dela chegar na altura da mais larga (a mais larga fica com "inclinacao").
## Altura da cumeeira de uma água reta = distância da beirada à cumeeira × tan(inclinação).
## A cumeeira fica no centro da ala. Ala com um lado na mesma linha do lado de ponta de outra ala (parede reta
## que passa pelas duas, L rente): aquele lado da outra ala recebe a mesma inclinação, senão vira degrau.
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
		if dist[i] <= 0.01 or dist[i] >= maior - 0.01:
			continue
		# cumeeira no centro da ala, na altura da maior: os dois lados com a mesma inclinação (mais em pé)
		var t := minf(rad_to_deg(atan(h / dist[i])), MAX_INCLINACAO)
		alas[i]["inclinacao_graus"] = snappedf(t, 0.01)
		# parede reta (L rente): o lado da ala vizinha na mesma linha ganha a mesma inclinação, para aquele
		# lado do telhado ser um plano só. Só em lado de ponta da vizinha (lado comprido tiraria a cumeeira
		# dela do meio); se não der, a ala fica com a inclinação da vizinha (plano único, cumeeira mais baixa).
		for par: Array in _pares_alinhados(linhas, i):
			var j: int = par[1]
			var lj: int = par[2]
			if bool(linhas[j][lj][2]) and dist[j] > 0.01:
				alas[i]["inclinacao_graus"] = snappedf(inclinacao if dist[j] >= maior - 0.01 else float(alas[j].get("inclinacao_graus", inclinacao)), 0.01)
				break
			var incl: Dictionary = alas[j].get("inclinacoes", {})
			incl[str(lj)] = snappedf(t, 0.01)
			alas[j]["inclinacoes"] = incl


## Pares [lado da ala i, ala j, lado de j] de lados compridos da ala i na mesma reta (mesmo sentido) que um
## lado de outra ala.
static func _pares_alinhados(linhas: Array, i: int) -> Array:
	var saida: Array = []
	for li in linhas[i].size():
		var L: Array = linhas[i][li]
		if not bool(L[2]):
			continue
		for j in linhas.size():
			if j == i:
				continue
			for lj in linhas[j].size():
				var M: Array = linhas[j][lj]
				if (L[0] as Vector2).dot(M[0]) > 0.999 and absf(float(L[1]) - float(M[1])) < 0.02:
					saida.append([li, j, lj])
	return saida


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
		var topo := 0.0
		var ameia := false
		for k in ns.size():
			var ch := _chave(String(ns[k]), String(ns[(k + 1) % ns.size()]))
			if int(uso.get(ch, 0)) != 1 or not por_par.has(ch):
				continue
			var t: Dictionary = por_par[ch]
			var h := EdicaoAndares.altura_trecho(t, pe)
			topo = maxf(topo, h)
			if String(t.get("perfil", "")) == "ameia":
				ameia = true
			elif h < pe - 0.01:
				aberto = true
			esp = maxf(esp, float(t.get("espessura_m", 0.2)))
			var p: Vector2 = pl.nos[String(t.de)]
			var r: Vector2 = pl.nos[String(t.para)]
			if p.distance_to(r) > maior:
				maior = p.distance_to(r)
				angulo = fposmod(rad_to_deg((r - p).angle()), 90.0)
		if ameia and topo < pe * 0.5:
			aberto = true  # ameia baixa (parapeito): não é muralha
		if not aberto and not q.descoberto:
			q["topo_m"] = topo
			q["ameia"] = ameia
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
			var no_furo := false
			for F: PackedVector2Array in furos[k]:
				if Geometry2D.is_point_in_polygon(m, F):
					no_furo = true
			if not no_furo:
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
