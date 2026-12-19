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
	return _torto(_reamostra(P, PASSO), minf(raio * 0.35, 0.8) * clampf(irregular, 0.0, 1.0), semente)


## Andar (caminho na receita) da caverna que o contorno toca na cota local "cota" (m); [] se nenhuma.
static func andar_tocado(dados: Dictionary, P: PackedVector2Array, cota := 0.0) -> Array:
	for c in dados.get("construcoes", []):
		if not e_caverna(c):
			continue
		var inv := Construcoes.xf(c).affine_inverse()
		var Q := inv * P
		for A in c.get("andares", []):
			if absf(float(A.get("cota_m", 0.0)) - cota) > 0.01:
				continue
			for F in Planta.faces_do_andar(A):
				if not Geometry2D.intersect_polygons(F.pontos, Q).is_empty():
					return ["construcoes", String(c.id), "andares", String(A.id)]
	return []


## Salão: soma (ou tira, operacao = "tirar") o contorno P (mundo) no andar da caverna. andar = [] escolhe sozinho
## o andar da caverna tocada na cota 0 ou cria uma caverna nova.
static func salao(dados: Dictionary, andar: Array, P: PackedVector2Array, operacao := "somar", cota := 0.0) -> Dictionary:
	if P.size() < 3:
		return _vazio()
	if andar.is_empty():
		andar = andar_tocado(dados, P, cota)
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
	var r := EdicaoParedes.sala_combinada(dados, andar, {"tipo": "poligono", "pontos": Q}, operacao, opc)
	if not r.get("ops", []).is_empty():
		r.nome = "Tirar da caverna" if operacao == "tirar" else "Salão de caverna"
	return r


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
