class_name EdicaoCavernas
extends RefCounted
## Cavernas: construções com tipo "caverna" e paredes de rocha. Um salão é um cômodo comum, com o contorno
## tirado do traço do pincel (ou da linha do túnel) e deixado irregular; somar junta com os salões que toca,
## tirar corta deles. O chão pode ter relevo (Relevo, no andar) e cada salão a altura do teto (teto_m).
## Entrada: a receita e o que o mestre fez (no mundo, x e z). Saída: {ops, nome, andar} para o Histórico.

const TIPO := "caverna"
const ROCHA := {"espessura_m": 0.5, "perfil": "rocha", "material_a": "rocha", "material_b": "rocha"}
const PASSO := 1.0  ## m entre pontos do contorno (o ruído fino fica só na malha)
const TETO := 3.0  ## m acima do chão, padrão
const IRREGULAR := 0.5  ## 0 = liso, 1 = bem torto


static func e_caverna(c: Dictionary) -> bool:
	return String(c.get("tipo", "")) == TIPO


static func nome_novo(dados: Dictionary) -> String:
	var usados := {}
	for c in dados.get("construcoes", []):
		usados[String(c.get("nome", ""))] = true
	var n := 1
	while usados.has("Caverna %d" % n):
		n += 1
	return "Caverna %d" % n


## Contorno (mundo) que o traço de pontos cobre com o raio dado (um ponto só: círculo), com a borda torta.
## semente deixa o mesmo traço sempre igual (desfazer/refazer, rede).
static func contorno(pontos: Array, raio: float, irregular := IRREGULAR, semente := 0) -> PackedVector2Array:
	if pontos.is_empty() or raio < 0.3:
		return PackedVector2Array()
	var linha := PackedVector2Array()
	for p in pontos:
		if linha.is_empty() or (p as Vector2).distance_to(linha[linha.size() - 1]) > 0.05:
			linha.append(p)
	var bruto: Array
	if linha.size() == 1:
		var C := PackedVector2Array()
		for i in 32:
			C.append(linha[0] + Vector2.from_angle(TAU * i / 32.0) * raio)
		bruto = [C]
	else:
		bruto = Geometry2D.offset_polyline(linha, raio, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)
	var P := PackedVector2Array()
	for q: PackedVector2Array in bruto:
		if absf(Vetor2D.area(q)) > absf(Vetor2D.area(P)):
			P = q
	if P.size() < 3:
		return P
	return _sem_colados(_torto(_reamostra(P, PASSO), minf(raio * 0.35, 0.8) * clampf(irregular, 0.0, 1.0), semente), PASSO * 0.2)


## Andar (caminho na receita) da caverna que o contorno toca na cota local "cota" (m); [] se nenhuma.
static func andar_tocado(dados: Dictionary, P: PackedVector2Array, cota := 0.0) -> Array:
	var todos := andares_tocados(dados, P, cota)
	return todos[0] if not todos.is_empty() else []


## Todos os andares (um por caverna) que o contorno P (mundo) toca na cota local "cota".
static func andares_tocados(dados: Dictionary, P: PackedVector2Array, cota := 0.0) -> Array:
	var saida: Array = []
	for c in dados.get("construcoes", []):
		if not e_caverna(c):
			continue
		var inv := Construcoes.xf(c).affine_inverse()
		var Q := inv * P
		var cq := Vetor2D.caixa(Q)
		for A in c.get("andares", []):
			if absf(float(A.get("cota_m", 0.0)) - cota) > 0.01:
				continue
			if not _caixa_dos_nos(A).grow(0.5).intersects(cq):
				continue
			for F in Planta.faces_do_andar(A):
				if not Geometry2D.intersect_polygons(F.pontos, Q).is_empty():
					saida.append(["construcoes", String(c.id), "andares", String(A.id)])
					break
	return saida


static func _caixa_dos_nos(A: Dictionary) -> Rect2:
	var r := Rect2()
	var primeiro := true
	for n in A.get("nos", []):
		var v := Vector2(float(n.p[0]), float(n.p[1]))
		if primeiro:
			r = Rect2(v, Vector2.ZERO)
			primeiro = false
		else:
			r = r.expand(v)
	return r


## Ops que passam o andar de cada caverna em "outros" para dentro do andar "alvo" (nós, paredes, bocas,
## salões com o teto; o relevo é copiado na grade do alvo) e apagam a caverna de onde saíram. Só junta
## caverna de um andar só e sem escadas; as outras ficam como estão. Devolve {ops, dados} (dados = cópia
## com as ops aplicadas, para o passo seguinte enxergar).
static func juntar(dados: Dictionary, alvo: Array, outros: Array) -> Dictionary:
	var d := dados.duplicate()
	d["construcoes"] = dados.get("construcoes", []).duplicate(true)
	var ops: Array = []
	var cons_alvo = Receita.resolver(d, alvo.slice(0, 2))
	var A = Receita.resolver(d, alvo)
	if typeof(cons_alvo) != TYPE_DICTIONARY or typeof(A) != TYPE_DICTIONARY:
		return {"ops": ops, "dados": d}
	var para_alvo := Construcoes.xf(cons_alvo).affine_inverse()
	var y_alvo := Construcoes.base(cons_alvo) + float(A.get("cota_m", 0.0))
	var rel := Relevo.de(A)
	var mexeu_relevo := false
	for cam in outros:
		var c = Receita.resolver(d, cam.slice(0, 2))
		var B = Receita.resolver(d, cam)
		if typeof(c) != TYPE_DICTIONARY or typeof(B) != TYPE_DICTIONARY or (c.andares as Array).size() != 1:
			continue
		if not (B.get("escadas", []) as Array).is_empty():
			continue
		var xf: Transform2D = para_alvo * Construcoes.xf(c)
		for n in B.get("nos", []):
			var p: Vector2 = xf * Vector2(float(n.p[0]), float(n.p[1]))
			var m: Dictionary = n.duplicate(true)
			m.p = [snappedf(p.x, 0.0001), snappedf(p.y, 0.0001)]
			_faz(d, ops, Operacoes.cria(alvo + ["nos"], m))
		for lista in ["trechos", "aberturas"]:
			for t in B.get(lista, []):
				_faz(d, ops, Operacoes.cria(alvo + [lista], t.duplicate(true)))
		for q in B.get("comodos", []):
			var m: Dictionary = q.duplicate(true)
			if m.has("ponto"):
				var p: Vector2 = xf * Vector2(float(m.ponto[0]), float(m.ponto[1]))
				m.ponto = [snappedf(p.x, 0.0001), snappedf(p.y, 0.0001)]
			_faz(d, ops, Operacoes.cria(alvo + ["comodos"], m))
		# relevo: a grade do outro, levada para a do alvo (altura relativa ao chão do alvo)
		var rb := Relevo.de(B)
		var dy := Construcoes.base(c) + float(B.get("cota_m", 0.0)) - y_alvo
		if not rb.vazio() or absf(dy) > 0.005:
			var caixa := Rect2()
			var Bnos: Array = B.get("nos", [])
			for k in Bnos.size():
				var v: Vector2 = xf * Vector2(float(Bnos[k].p[0]), float(Bnos[k].p[1]))
				caixa = Rect2(v, Vector2.ZERO) if k == 0 else caixa.expand(v)
			var faces := Planta.faces_do_andar(B)
			var volta := xf.affine_inverse()
			rel.cobrir(caixa.grow(rel.lado))
			for j in rel.nz:
				for i in rel.nx:
					var pl := rel.origem + Vector2(i, j) * rel.lado
					if not caixa.grow(rel.lado).has_point(pl):
						continue
					var pb := volta * pl
					if faces.any(func(F): return Geometry2D.is_point_in_polygon(pb, F.pontos)):
						rel.h[j * rel.nx + i] = rb.altura_em(pb) + dy
			mexeu_relevo = true
		_faz(d, ops, Operacoes.apaga(d, ["construcoes"], String(c.id)))
	if mexeu_relevo:
		var dr := rel.para_receita()
		var novo: Variant = null
		if not dr.is_empty():
			novo = dr
		var op := Operacoes.muda(d, alvo, {"relevo": novo})
		_faz(d, ops, op)
	return {"ops": ops, "dados": d}


static func _faz(d: Dictionary, ops: Array, op: Dictionary) -> void:
	if not op.is_empty() and Operacoes.aplicar(d, op, 1):
		ops.append(op)


## Salão: soma (ou tira, operacao = "tirar") o contorno P (mundo) no andar da caverna. andar = [] escolhe sozinho
## o andar da caverna tocada na cota 0 ou cria uma caverna nova.
static func salao(dados: Dictionary, andar: Array, P: PackedVector2Array, operacao := "somar", cota := 0.0) -> Dictionary:
	if P.size() < 3:
		return _vazio()
	var antes: Array = []
	if andar.is_empty():
		var tocados := andares_tocados(dados, P, cota) if operacao == "somar" else [andar_tocado(dados, P, cota)]
		andar = tocados[0] if not tocados.is_empty() else []
		if tocados.size() > 1:
			# o salão liga cavernas separadas: viram uma só (a primeira recebe as outras)
			var j := juntar(dados, andar, tocados.slice(1))
			antes = j.ops
			dados = j.dados
	var c = Receita.resolver(dados, andar.slice(0, 2)) if not andar.is_empty() else null
	var Q := P
	if typeof(c) == TYPE_DICTIONARY:
		Q = Construcoes.xf(c).affine_inverse() * P
	var opc := ROCHA.duplicate()
	opc["construcao"] = {"tipo": TIPO, "nome": nome_novo(dados), "andar": {"pe_direito_m": TETO, "piso_padrao": "rocha"}}
	if andar.is_empty() and typeof(dados.get("terreno")) == TYPE_DICTIONARY:
		# caverna nova no terreno: o chão começa na altura do terreno no começo do traço (a boca); para
		# descer, o pincel do chão cava dali
		var y := snappedf(Terreno.de(dados).altura_em(P[0]), 0.01)
		opc.construcao["pos"] = [0, y, 0]
	var r: Dictionary
	if andar.is_empty():
		r = EdicaoParedes.sala_combinada(dados, andar, {"tipo": "poligono", "pontos": Q}, operacao, opc)
	else:
		r = _combinar(dados, andar, Q, operacao)
	if not antes.is_empty():
		r.ops = antes + r.get("ops", [])
	if not r.get("ops", []).is_empty():
		r.nome = "Tirar da caverna" if operacao == "tirar" else "Salão de caverna"
	return r


## Soma (ou tira) o polígono Q (local) da área da caverna com polígonos (Clipper) e refaz as paredes pela
## diferença: parede que continua igual fica (com o id e a boca), a que sobrou sai, a que falta entra.
## Mais firme que cortar parede por parede quando o traço é torto e cheio de pontos.
static func _combinar(dados: Dictionary, andar: Array, Q: PackedVector2Array, operacao: String) -> Dictionary:
	var w := EdicaoParedes.Trabalho.new(dados, andar)
	var A := w.do_andar()
	if A.is_empty():
		return _vazio()
	var faces_antes := Planta.faces_do_andar(A)
	var area := _area_das_faces(faces_antes)
	if operacao == "tirar" and not area.any(func(P): return not Geometry2D.intersect_polygons(P, Q).is_empty()):
		return _vazio()
	var nova := _booleana(area, Q, operacao)
	# nós e paredes que a área nova pede (chave = posição em cm)
	var nos := Planta.pontos(A)
	var id_do_no := {}
	for id in nos:
		var k := _chave(nos[id])
		if not id_do_no.has(k):
			id_do_no[k] = id
	var pos_nova := {}
	var lig_nova := {}
	for P: PackedVector2Array in nova:
		var ks: Array = []
		for p in P:
			var k := _chave(p)
			if ks.is_empty() or ks[ks.size() - 1] != k:
				ks.append(k)
				if not pos_nova.has(k):
					pos_nova[k] = Vector2(snappedf(p.x, 0.01), snappedf(p.y, 0.01))
		while ks.size() > 1 and ks[0] == ks[ks.size() - 1]:
			ks.pop_back()
		if ks.size() < 3:
			continue
		for i in ks.size():
			lig_nova[_par(ks[i], ks[(i + 1) % ks.size()])] = [ks[i], ks[(i + 1) % ks.size()]]
	# paredes de antes: ficam as que a área nova ainda tem
	var chave_do_no := {}
	for id in nos:
		chave_do_no[id] = _chave(nos[id])
	var ficam := {}
	var sai: Array = []
	for t in A.get("trechos", []):
		var par := _par(chave_do_no.get(String(t.de), "?"), chave_do_no.get(String(t.para), "?"))
		if lig_nova.has(par) and not ficam.has(par) and id_do_no.get(chave_do_no[String(t.de)]) == String(t.de) and id_do_no.get(chave_do_no[String(t.para)]) == String(t.para):
			ficam[par] = String(t.id)
		else:
			sai.append(t)
	if sai.is_empty() and ficam.size() == lig_nova.size():
		return _vazio()
	var bocas_soltas: Array = []
	var ids_sai := {}
	for t in sai:
		ids_sai[String(t.id)] = t
	for b in A.get("aberturas", []).duplicate():
		if ids_sai.has(String(b.get("trecho", ""))):
			var t: Dictionary = ids_sai[String(b.trecho)]
			var a: Vector2 = nos[String(t.de)]
			var c: Vector2 = nos[String(t.para)]
			var L := maxf(a.distance_to(c), 0.001)
			bocas_soltas.append([b.duplicate(true), a.lerp(c, clampf(float(b.get("d", 0.0)) / L, 0.0, 1.0))])
			w.faz(Operacoes.apaga(w.dados, andar + ["aberturas"], String(b.id)))
	for t in sai:
		w.faz(Operacoes.apaga(w.dados, andar + ["trechos"], String(t.id)))
	# nós que faltam e paredes novas (com o jeito de rocha de uma parede de antes, se houver)
	var opc := ROCHA.duplicate()
	for t in A.get("trechos", []):
		for k in EdicaoParedes.CAMPOS_PAREDE:
			if t.has(k) and k != "curva_m" and k != "altura_m":
				opc[k] = t[k]
		break
	var usados := {}
	for par in lig_nova:
		for k in lig_nova[par]:
			if not id_do_no.has(k):
				var p: Vector2 = pos_nova[k]
				var id := w.novo_id("n")
				w.faz(Operacoes.cria(andar + ["nos"], {"id": id, "p": [p.x, p.y]}))
				id_do_no[k] = id
			usados[id_do_no[k]] = true
	var novas := {}
	for par in lig_nova:
		if ficam.has(par):
			continue
		var t := {"id": w.novo_id("t"), "de": id_do_no[lig_nova[par][0]], "para": id_do_no[lig_nova[par][1]]}
		for k in opc:
			t[k] = opc[k]
		w.faz(Operacoes.cria(andar + ["trechos"], t))
		novas[t.id] = t
	for id in nos:
		if not usados.has(id):
			w.faz(Operacoes.apaga(w.dados, andar + ["nos"], id))
	# bocas cuja parede mudou: vão para a parede nova mais perto, se couberem
	if not bocas_soltas.is_empty():
		var B := w.do_andar()
		var nb := Planta.pontos(B)
		for par in bocas_soltas:
			var b: Dictionary = par[0]
			var centro: Vector2 = par[1]
			var melhor := ""
			var dist := 0.4
			for t in B.get("trechos", []):
				var dd := Vetor2D.dist_seg(centro, nb[String(t.de)], nb[String(t.para)])
				if dd < dist and (nb[String(t.de)] as Vector2).distance_to(nb[String(t.para)]) >= float(b.get("largura_m", 1.0)) + 0.2:
					dist = dd
					melhor = String(t.id)
			if melhor == "":
				continue
			var tb: Dictionary = EdicaoParedes._trecho(B, melhor)
			var a: Vector2 = nb[String(tb.de)]
			var c: Vector2 = nb[String(tb.para)]
			var L := a.distance_to(c)
			var meia := float(b.get("largura_m", 1.0)) * 0.5
			b.trecho = melhor
			b.d = snappedf(clampf((centro - a).dot((c - a) / L), meia + 0.05, L - meia - 0.05), 0.001)
			w.faz(Operacoes.cria(andar + ["aberturas"], b))
	EdicaoParedes._acerta_comodos(w, faces_antes)
	return w.resultado("Tirar da caverna" if operacao == "tirar" else "Salão de caverna")


## A área de dentro da caverna: faces de profundidade par (face dentro de face = pilar, dentro dele de novo
## = chão), juntas em polígonos (os buracos vêm no sentido do relógio).
static func _area_das_faces(faces: Array) -> Array:
	var cheias: Array = []
	var buracos: Array = []
	for i in faces.size():
		var F: Dictionary = faces[i]
		var p := Planta.ponto_interno(F.pontos)
		var fundo := 0
		for j in faces.size():
			if j != i and float(faces[j].area) > float(F.area) and Geometry2D.is_point_in_polygon(p, faces[j].pontos):
				fundo += 1
		(cheias if fundo % 2 == 0 else buracos).append(F.pontos)
	var area: Array = []
	for P in cheias:
		area = _booleana(area, P, "somar")
	for P in buracos:
		area = _booleana(area, P, "tirar")
	return area


## area (lista de polígonos, buracos no sentido do relógio) somada com Q ou sem Q.
static func _booleana(area: Array, Q: PackedVector2Array, operacao: String) -> Array:
	var fora: Array = []
	var buracos: Array = []
	for P: PackedVector2Array in area:
		(buracos if Geometry2D.is_polygon_clockwise(P) else fora).append(P)
	var saida: Array = []
	if operacao == "somar":
		var acc := Q.duplicate()
		var acc_buracos: Array = []
		var resto: Array = []
		for P in fora:
			if Geometry2D.intersect_polygons(P, acc).is_empty():
				resto.append(P)
				continue
			var m := Geometry2D.merge_polygons(P, acc)
			acc = PackedVector2Array()
			for R: PackedVector2Array in m:
				if Geometry2D.is_polygon_clockwise(R):
					acc_buracos.append(R)
				elif absf(Vetor2D.area(R)) > absf(Vetor2D.area(acc)):
					acc = R
		saida.append_array(resto)
		saida.append(acc)
		saida.append_array(acc_buracos)
		for H in buracos:
			for R in Geometry2D.clip_polygons(H, Q):
				saida.append(R if Geometry2D.is_polygon_clockwise(R) else _inverte(R))
	else:
		# buracos que o corte toca entram no corte (dois buracos nunca se cruzam)
		var corte := Q.duplicate()
		for H in buracos:
			if Geometry2D.intersect_polygons(H, corte).is_empty():
				saida.append(H)
				continue
			for R: PackedVector2Array in Geometry2D.merge_polygons(_inverte(H), corte):
				if not Geometry2D.is_polygon_clockwise(R) and absf(Vetor2D.area(R)) > absf(Vetor2D.area(corte)):
					corte = R
		for P in fora:
			for R in Geometry2D.clip_polygons(P, corte):
				saida.append(R)
	return saida.filter(func(R): return absf(Vetor2D.area(R)) > 0.05)


static func _inverte(P: PackedVector2Array) -> PackedVector2Array:
	var R := P.duplicate()
	R.reverse()
	return R


static func _chave(p: Vector2) -> String:
	return "%d,%d" % [roundi(p.x * 100.0), roundi(p.y * 100.0)]


static func _par(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a


## Pincel no chão do andar (centro c no mundo). junta: a pincelada inteira vira um passo.
static func chao(dados: Dictionary, andar: Array, tipo: String, c: Vector2, raio: float, forca: float, alvo := 0.0, junta := "") -> Dictionary:
	var A = Receita.resolver(dados, andar)
	var cons = Receita.resolver(dados, andar.slice(0, 2))
	if typeof(A) != TYPE_DICTIONARY or typeof(cons) != TYPE_DICTIONARY:
		return _vazio()
	var rel := Relevo.de(A)
	if not rel.pincel(tipo, Construcoes.xf(cons).affine_inverse() * c, raio, forca, alvo):
		return _vazio()
	return _gravar(dados, andar, A, rel, "Chão da caverna", junta)


## Rampa de a até b (mundo) com as alturas ha e hb (m acima da cota do andar).
static func rampa(dados: Dictionary, andar: Array, a: Vector2, b: Vector2, ha: float, hb: float, largura := 2.0) -> Dictionary:
	var A = Receita.resolver(dados, andar)
	var cons = Receita.resolver(dados, andar.slice(0, 2))
	if typeof(A) != TYPE_DICTIONARY or typeof(cons) != TYPE_DICTIONARY:
		return _vazio()
	var inv := Construcoes.xf(cons).affine_inverse()
	var rel := Relevo.de(A)
	if not rel.rampa(inv * a, inv * b, ha, hb, largura):
		return _vazio()
	return _gravar(dados, andar, A, rel, "Rampa", "")


## Altura do teto (m acima do chão) do salão que contém p (mundo).
static func teto(dados: Dictionary, andar: Array, p: Vector2, metros: float) -> Dictionary:
	var cons = Receita.resolver(dados, andar.slice(0, 2))
	if typeof(cons) != TYPE_DICTIONARY:
		return _vazio()
	var v: Variant = null
	if not is_equal_approx(metros, TETO):
		v = snappedf(clampf(metros, 1.5, 30.0), 0.05)
	var r := EdicaoAndares.mudar_comodo(dados, andar, Construcoes.xf(cons).affine_inverse() * p, {"teto_m": v})
	if not r.get("ops", []).is_empty():
		r.nome = "Altura do teto"
	return r


## Boca: abre a parede de rocha perto de p (mundo) num vão de "largura" m. As paredes curtas em volta (o
## contorno é feito de pedaços de ~1 m) viram uma só, reta, para o vão caber. Um passo do Histórico.
static func boca(dados: Dictionary, andar: Array, p: Vector2, largura := 2.0, altura := 2.6) -> Dictionary:
	var A = Receita.resolver(dados, andar)
	var cons = Receita.resolver(dados, andar.slice(0, 2))
	if typeof(A) != TYPE_DICTIONARY or typeof(cons) != TYPE_DICTIONARY:
		return _vazio()
	var q: Vector2 = Construcoes.xf(cons).affine_inverse() * p
	var perto := EdicaoParedes.trecho_perto(A, q, 2.0)
	if perto.is_empty():
		return _vazio()
	var nos := Planta.pontos(A)
	var trechos := {}
	var por_no := {}
	for t in A.get("trechos", []):
		trechos[String(t.id)] = t
		for k in ["de", "para"]:
			if not por_no.has(String(t[k])):
				por_no[String(t[k])] = []
			por_no[String(t[k])].append(String(t.id))
	# junta pedaços dos dois lados (só por nós de 2 paredes) até a corda caber o vão com folga
	var t0: Dictionary = trechos[String(perto.id)]
	var cadeia: Array = [String(t0.id)]
	var ponta_a := String(t0.de)
	var ponta_b := String(t0.para)
	var lado := 0
	while (nos[ponta_a] as Vector2).distance_to(nos[ponta_b]) < largura + 0.6 and cadeia.size() < 12:
		var ponta := ponta_a if lado % 2 == 0 else ponta_b
		lado += 1
		var lista: Array = por_no.get(ponta, [])
		if lista.size() != 2:
			if lado > 24:
				break
			continue
		var outro := String(lista[0]) if String(lista[1]) in cadeia else String(lista[1])
		if outro in cadeia:
			continue
		cadeia.append(outro)
		var to: Dictionary = trechos[outro]
		var nova := String(to.para) if String(to.de) == ponta else String(to.de)
		if lado % 2 == 1:
			ponta_a = nova
		else:
			ponta_b = nova
	var pa: Vector2 = nos[ponta_a]
	var pb: Vector2 = nos[ponta_b]
	if pa.distance_to(pb) < largura + 0.3:
		return _vazio()
	# um trabalho numa cópia: tirar a cadeia, ligar as pontas com uma parede reta, pôr o vão no meio
	var copia := dados.duplicate(true)
	var h := Historico.new(copia)
	var ops: Array = []
	var fazer := func(lote: Array) -> void:
		var limpos := lote.filter(func(o): return not (o as Dictionary).is_empty())
		if not limpos.is_empty():
			h.exec(limpos, "boca")
			ops.append_array(limpos)
	var tirar: Array = []
	for b in A.get("aberturas", []):
		if String(b.get("trecho", "")) in cadeia:
			tirar.append(Operacoes.apaga(copia, andar + ["aberturas"], String(b.id)))
	fazer.call(tirar)
	fazer.call(cadeia.slice(1).map(func(tid): return Operacoes.apaga(copia, andar + ["trechos"], String(tid))))
	var meio_nos: Array = []
	for tid in cadeia:
		for k in ["de", "para"]:
			var n := String(trechos[tid][k])
			if n != ponta_a and n != ponta_b and not n in meio_nos:
				meio_nos.append(n)
	fazer.call(meio_nos.map(func(n): return Operacoes.apaga(copia, andar + ["nos"], n)))
	fazer.call([Operacoes.muda(copia, andar + ["trechos", String(t0.id)], {"de": ponta_a, "para": ponta_b, "curva_m": null})])
	var r := EdicaoParedes.por_abertura(copia, andar, String(t0.id), pa.distance_to(pb) * 0.5, "vao", {"largura_m": largura, "altura_m": altura})
	if r.get("ops", []).is_empty():
		return _vazio()
	ops.append_array(r.ops)
	return {"ops": ops, "nome": "Boca da caverna", "andar": andar}


## Altura do teto do cômodo q (registro da receita, cômodo da Planta ou {}), em m acima do chão.
static func teto_de(q: Dictionary) -> float:
	var v := float(q.get("teto_m", 0.0)) if q.get("teto_m") != null else 0.0
	return v if v > 0.0 else TETO


static func _gravar(dados: Dictionary, andar: Array, A: Dictionary, rel: Relevo, nome: String, junta: String) -> Dictionary:
	var d := rel.para_receita()
	var novo: Variant = null
	if not d.is_empty():
		novo = d
	var op := Operacoes.muda(dados, andar, {"relevo": novo})
	if op.is_empty() or (A.get("relevo") == null and d.is_empty()):
		return _vazio()
	var r := {"ops": [op], "nome": nome, "andar": andar}
	if junta != "":
		r["junta"] = "acumula:" + junta
	return r


## Pontos a cada passo ao longo do contorno fechado.
static func _reamostra(P: PackedVector2Array, passo: float) -> PackedVector2Array:
	var saida := PackedVector2Array()
	var resto := 0.0
	for i in P.size():
		var a := P[i]
		var b := P[(i + 1) % P.size()]
		var L := a.distance_to(b)
		var s := resto
		while s < L:
			saida.append(a.lerp(b, s / L))
			s += passo
		resto = s - L
	if saida.size() < 3:
		return P
	return saida


## Tira pontos a menos de "dist" m do anterior (e o último colado no primeiro): parede de milímetros
## não fecha o contorno.
static func _sem_colados(P: PackedVector2Array, dist: float) -> PackedVector2Array:
	var saida := PackedVector2Array()
	for p in P:
		if saida.is_empty() or p.distance_to(saida[saida.size() - 1]) >= dist:
			saida.append(p)
	while saida.size() > 3 and saida[saida.size() - 1].distance_to(saida[0]) < dist:
		saida.resize(saida.size() - 1)
	return saida if saida.size() >= 3 else P


## Empurra cada ponto pela normal com ruído (amplitude em m); depois tira o que se cruzou.
static func _torto(P: PackedVector2Array, amp: float, semente: int) -> PackedVector2Array:
	if amp <= 0.001:
		return P
	var ruido := FastNoiseLite.new()
	ruido.seed = semente
	ruido.frequency = 0.35
	var ccw := Vetor2D.area(P) > 0.0
	var Q := PackedVector2Array()
	for i in P.size():
		var a := P[(i - 1 + P.size()) % P.size()]
		var b := P[(i + 1) % P.size()]
		var t := (b - a).normalized()
		var n := Vector2(t.y, -t.x) if ccw else Vector2(-t.y, t.x)  # para fora
		var p := P[i]
		Q.append(p + n * ruido.get_noise_2d(p.x, p.y) * amp)
	# um contorno que se cruzou vira o maior pedaço limpo
	var limpos := Geometry2D.merge_polygons(Q, PackedVector2Array())
	var melhor := Q
	var area := 0.0
	for q: PackedVector2Array in limpos:
		var aq := absf(Vetor2D.area(q))
		if aq > area:
			area = aq
			melhor = q
	var saida := PackedVector2Array()
	for p in melhor:
		saida.append(Vector2(snappedf(p.x, 0.01), snappedf(p.y, 0.01)))
	return saida


static func _vazio() -> Dictionary:
	return {"ops": [], "nome": "", "andar": []}
