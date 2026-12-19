class_name EdicaoParedes
extends RefCounted
## Edição do grafo de paredes de um andar, em dados puros.
## Entrada: a receita, o caminho do andar e o que a pessoa quer (desenhar, sala, apagar, mover ponto).
## Saída: {ops, nome, andar} — um lote de operações para o Histórico (nada é mudado na receita recebida).
##
## Garante o grafo limpo: parede nova parte as que cruza (e é partida por elas), reaproveita nós e trechos
## que já existem, não duplica parede, e ao apagar junta de volta as paredes que ficaram em linha.
## Cômodos novos herdam piso, teto e tipo do cômodo que foi dividido.

const TOL := 0.005  ## 5 mm: abaixo disto dois pontos são o mesmo
const PASSO := 0.0001  ## coordenadas gravadas com 0,1 mm
const PADRAO := {"espessura_m": 0.2, "perfil": "cheia", "material_a": "parede", "material_b": "parede"}
const CAMPOS_PAREDE := ["espessura_m", "perfil", "material_a", "material_b", "altura_m", "curva_m", "acabamentos", "canto"]
## Acabamentos prontos (painel): faixas que correm ao longo da parede, só visuais. lado: "fora" (lado sem
## cômodo; parede solta: os dois), "dentro" (lado com cômodo) ou "ambos". Medidas em m.
const ACABAMENTOS := {
	"cornija": {"tipo": "cornija", "lado": "fora", "altura_m": 0.3, "saliencia_m": 0.15},
	"embasamento": {"tipo": "embasamento", "lado": "fora", "altura_m": 0.6, "saliencia_m": 0.08},
	"rodape": {"tipo": "rodape", "lado": "dentro", "altura_m": 0.12, "saliencia_m": 0.02},
	"friso": {"tipo": "friso", "lado": "fora", "altura_m": 0.15, "saliencia_m": 0.05, "y_m": 2.8},
}


# ------------------------------------------------------------------ entrada
## O andar em que se desenha: o primeiro andar da primeira construção, ou [] se não houver.
static func andar_ativo(dados: Dictionary) -> Array:
	for c in dados.get("construcoes", []):
		for a in c.get("andares", []):
			return ["construcoes", String(c.id), "andares", String(a.id)]
	return []


## Parede de a até b (no espaço da construção). andar = [] cria a construção no mesmo lote.
## opc: espessura_m, perfil, material_a, material_b, altura_m (opcional).
static func desenhar(dados: Dictionary, andar: Array, a: Vector2, b: Vector2, opc := {}) -> Dictionary:
	return _linha(dados, andar, [a, b], false, opc, "Desenhar parede")


## Várias paredes seguidas (fechar = liga o último ponto ao primeiro).
static func desenhar_linha(dados: Dictionary, andar: Array, pontos: Array, fechar := false, opc := {}) -> Dictionary:
	return _linha(dados, andar, pontos, fechar, opc, "Desenhar paredes")


## Sala retangular com cantos opostos a e b.
static func sala(dados: Dictionary, andar: Array, a: Vector2, b: Vector2, opc := {}) -> Dictionary:
	if absf(a.x - b.x) < TOL * 2 or absf(a.y - b.y) < TOL * 2:
		return _vazio()
	var P := [a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]
	return _linha(dados, andar, P, true, opc, "Desenhar sala")


## Sala redonda: círculo de centro c e raio r em 4 paredes curvas (quartos de círculo) presas em 4 nós.
## Cada uma é parede comum: leva porta, pode ser apagada, e mover um nó deixa a sala oval.
static func sala_redonda(dados: Dictionary, andar: Array, c: Vector2, r: float, opc := {}) -> Dictionary:
	if r < 0.5:
		return _vazio()
	var P: Array = [c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0), c + Vector2(0, -r)]
	var o := opc.duplicate()
	# de um nó ao próximo o centro fica à esquerda (sentido anti-horário): a barriga vai para a direita
	o["curva_m"] = -snappedf(r * (1.0 - sqrt(0.5)), 0.0001)
	return _linha(dados, andar, P, true, o, "Desenhar sala redonda")


## Sala que soma ("somar": vira um cômodo só com os que ela toca, sem parede no meio) ou tira ("tirar": corta
## a forma dos cômodos que ela toca). forma: {"tipo": "retangulo", "a", "b"}, {"tipo": "circulo", "c", "r"} ou
## {"tipo": "poligono", "pontos": [Vector2]} (contorno qualquer: salão de caverna).
## As paredes novas levam opc; as que sobram dos cômodos de antes ficam como estavam. Um passo do histórico.
static func sala_combinada(dados: Dictionary, andar: Array, forma: Dictionary, operacao: String, opc := {}) -> Dictionary:
	var redonda := String(forma.get("tipo", "")) == "circulo"
	var poligono := String(forma.get("tipo", "")) == "poligono"
	if andar.is_empty() or operacao not in ["somar", "tirar"]:
		if operacao == "tirar":
			return _vazio()
		return _sala_simples(dados, andar, forma, opc)
	var w := Trabalho.new(dados, andar)
	var A := w.do_andar()
	if A.is_empty():
		return _vazio()
	var faces_antes := Planta.faces_do_andar(A)
	# a forma: cantos (com a curva de cada lado) e o polígono para saber o que fica dentro
	var cantos: Array = []
	var o := opc.duplicate()
	o.erase("curva_m")
	var S := PackedVector2Array()
	if poligono:
		S = PackedVector2Array(forma.pontos)
		if S.size() < 3 or absf(Vetor2D.area(S)) < 0.25:
			return _vazio()
		cantos = Array(S)
	elif redonda:
		var c: Vector2 = forma.c
		var r := float(forma.r)
		if r < 0.5:
			return _vazio()
		cantos = [c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0), c + Vector2(0, -r)]
		o["curva_m"] = -snappedf(r * (1.0 - sqrt(0.5)), 0.0001)
		for i in 64:
			S.append(c + Vector2.from_angle(TAU * i / 64.0) * r)
	else:
		var a: Vector2 = forma.a
		var b: Vector2 = forma.b
		if absf(a.x - b.x) < TOL * 2 or absf(a.y - b.y) < TOL * 2:
			return _vazio()
		cantos = [a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]
		S = PackedVector2Array(cantos)
	# os cômodos de antes que a forma pega
	var R: Array = []
	for F in faces_antes:
		for parte in Geometry2D.intersect_polygons(F.pontos, S):
			if absf(Vetor2D.area(parte)) > 0.01:
				R.append(F.pontos)
				break
	if R.is_empty():
		if operacao == "tirar":
			return _vazio()
		return _sala_simples(dados, andar, forma, opc)
	for i in cantos.size():
		_segmento(w, cantos[i], cantos[(i + 1) % cantos.size()], o)
	# cada parede vê os dois lados: some a que ficou dentro do resultado (somar) ou dentro do corte (tirar)
	var em_S := func(p: Vector2) -> bool: return Geometry2D.is_point_in_polygon(p, S)
	var em_R := func(p: Vector2) -> bool: return R.any(func(F: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(p, F))
	var B := w.do_andar()
	var nos := Planta.pontos(B)
	var sai: Array = []
	for t in B.get("trechos", []):
		var a: Vector2 = nos[String(t.de)]
		var b: Vector2 = nos[String(t.para)]
		var f := float(t.get("curva_m", 0.0))
		var m := Arco.ponto(a, b, f, 0.5)
		var tg := Arco.tangente(a, b, f, 0.5).normalized()
		var nl := Vector2(-tg.y, tg.x) * 0.05
		var sl: bool = em_S.call(m + nl)
		var sr: bool = em_S.call(m - nl)
		var rl: bool = em_R.call(m + nl)
		var rr: bool = em_R.call(m - nl)
		var tira := false
		if operacao == "somar":
			tira = (sl or sr) and (sl or rl) and (sr or rr)
		else:
			tira = (sl and sr and (rl or rr)) or (sl != sr and not rl and not rr)
		if tira:
			sai.append(t)
	if sai.is_empty() and w.ops.is_empty():
		return _vazio()
	for t in sai:
		for ab in w.do_andar().get("aberturas", []).duplicate():
			if String(ab.get("trecho", "")) == String(t.id):
				w.faz(Operacoes.apaga(w.dados, andar + ["aberturas"], String(ab.id)))
		w.faz(Operacoes.apaga(w.dados, andar + ["trechos"], String(t.id)))
	for t in sai:
		for n in [String(t.de), String(t.para)]:
			if Planta.pontos(w.do_andar()).has(n):
				_arruma_no(w, n)
	_acerta_comodos(w, faces_antes)
	return w.resultado("Somar sala" if operacao == "somar" else "Tirar da sala")


static func _sala_simples(dados: Dictionary, andar: Array, forma: Dictionary, opc: Dictionary) -> Dictionary:
	match String(forma.get("tipo", "")):
		"circulo":
			return sala_redonda(dados, andar, forma.c, forma.r, opc)
		"poligono":
			return _linha(dados, andar, Array(forma.pontos), true, opc, "Desenhar sala")
	return sala(dados, andar, forma.a, forma.b, opc)


static func apagar(dados: Dictionary, andar: Array, id_trecho: String) -> Dictionary:
	var w := Trabalho.new(dados, andar)
	var A := w.do_andar()
	if A.is_empty():
		return _vazio()
	var t := _trecho(A, id_trecho)
	if t.is_empty():
		return _vazio()
	var faces_antes := Planta.faces_do_andar(A)
	for ab in A.get("aberturas", []).duplicate():
		if String(ab.get("trecho", "")) == id_trecho:
			w.faz(Operacoes.apaga(w.dados, andar + ["aberturas"], String(ab.id)))
	w.faz(Operacoes.apaga(w.dados, andar + ["trechos"], id_trecho))
	for n in [String(t.de), String(t.para)]:
		_arruma_no(w, n)
	_acerta_comodos(w, faces_antes)
	return w.resultado("Apagar parede")


## Arredonda ("arco") ou chanfra ("chanfro") o canto do nó id_no onde duas paredes retas se encontram:
## corta "dist" m de cada uma e liga os cortes com uma parede (curva tangente às duas, ou reta).
## A parede nova copia espessura, materiais, perfil e acabamentos da primeira. Um passo do histórico.
static func canto(dados: Dictionary, andar: Array, id_no: String, dist: float, tipo := "arco") -> Dictionary:
	var w := Trabalho.new(dados, andar)
	var A := w.do_andar()
	if A.is_empty():
		return _vazio()
	var nos := Planta.pontos(A)
	if not nos.has(id_no):
		return _vazio()
	var ligados: Array = A.get("trechos", []).filter(func(t): return String(t.de) == id_no or String(t.para) == id_no)
	if ligados.size() != 2:
		return _vazio()
	var N: Vector2 = nos[id_no]
	var dirs: Array[Vector2] = []
	var d := dist
	for t in ligados:
		if absf(float(t.get("curva_m", 0.0))) >= Arco.RETA:
			return _vazio()  # só canto de paredes retas
		var outro: Vector2 = nos[String(t.para) if String(t.de) == id_no else String(t.de)]
		d = minf(d, N.distance_to(outro) - 0.1)
		dirs.append((outro - N).normalized())
	if d < 0.1 or absf(dirs[0].cross(dirs[1])) < 0.02:
		return _vazio()  # curto demais, ou as duas em linha (não é canto)
	var faces_antes := Planta.faces_do_andar(A)
	var marcas: Array[String] = []
	for i in 2:
		marcas.append(_parte_trecho(w, String(ligados[i].id), N + dirs[i] * d))
	# tira os dois pedacinhos do canto (e as aberturas que caírem neles) e o nó do canto
	for m in marcas:
		var tl := _ligacao(w.do_andar(), id_no, m)
		if tl.is_empty():
			continue
		for ab in w.do_andar().get("aberturas", []).duplicate():
			if String(ab.get("trecho", "")) == String(tl.id):
				w.faz(Operacoes.apaga(w.dados, andar + ["aberturas"], String(ab.id)))
		w.faz(Operacoes.apaga(w.dados, andar + ["trechos"], String(tl.id)))
	_arruma_no(w, id_no)
	var opc := {}
	for k in CAMPOS_PAREDE:
		if k != "curva_m" and ligados[0].has(k):
			opc[k] = ligados[0][k]
	opc["canto"] = tipo  # marca: "Tirar canto" acha esta parede depois
	var p1: Vector2 = Planta.pontos(w.do_andar())[marcas[0]]
	var p2: Vector2 = Planta.pontos(w.do_andar())[marcas[1]]
	if tipo == "arco":
		opc["curva_m"] = snappedf(Arco.flecha_pela_tangente(p1, p2, dirs[1]), 0.0001)
	_cria_trecho(w, marcas[0], marcas[1], opc)
	_acerta_comodos(w, faces_antes)
	return w.resultado("Arredondar canto" if tipo == "arco" else "Chanfrar canto")


## Desfaz um canto arredondado ou chanfrado sem Ctrl+Z: apaga a parede id_trecho (marcada com "canto")
## e estica as duas paredes retas vizinhas até se encontrarem de novo.
## Vazio se a parede não está entre exatamente duas paredes retas que se cruzam à frente dela.
static func tirar_canto(dados: Dictionary, andar: Array, id_trecho: String) -> Dictionary:
	var w := Trabalho.new(dados, andar)
	var A := w.do_andar()
	if A.is_empty():
		return _vazio()
	var info := _canto_de(A, id_trecho)
	if info.is_empty():
		return _vazio()
	var faces_antes := Planta.faces_do_andar(A)
	var nos := Planta.pontos(A)
	var m1 := String(info.m1)
	var m2 := String(info.m2)
	var X: Vector2 = _arred(info.x)
	for ab in A.get("aberturas", []).duplicate():
		if String(ab.get("trecho", "")) == id_trecho:
			w.faz(Operacoes.apaga(w.dados, andar + ["aberturas"], String(ab.id)))
	w.faz(Operacoes.apaga(w.dados, andar + ["trechos"], id_trecho))
	# portas das vizinhas medidas a partir da ponta que mexe andam junto
	for par in [[info.u1, m1], [info.u2, m2]]:
		var u: Dictionary = par[0]
		var ponta := String(par[1])
		if String(u.de) != ponta:
			continue
		var outro: Vector2 = nos[String(u.para)]
		var cresce: float = outro.distance_to(X) - outro.distance_to(nos[ponta])
		for ab in A.get("aberturas", []):
			if String(ab.get("trecho", "")) == String(u.id):
				w.faz(Operacoes.muda(w.dados, andar + ["aberturas", String(ab.id)], {"d": snappedf(float(ab.get("d", 0)) + cresce, PASSO)}))
	w.faz(Operacoes.muda(w.dados, andar + ["nos", m1], {"p": [X.x, X.y]}))
	var u2: Dictionary = info.u2
	w.faz(Operacoes.muda(w.dados, andar + ["trechos", String(u2.id)], {"de": m1} if String(u2.de) == m2 else {"para": m1}))
	_arruma_no(w, m2)
	_arruma_no(w, m1)
	_acerta_comodos(w, faces_antes)
	return w.resultado("Tirar canto")


## Diz se a parede é um canto que dá para tirar: {m1, m2, u1, u2, x} ou {}.
static func _canto_de(A: Dictionary, id_trecho: String) -> Dictionary:
	var t := _trecho(A, id_trecho)
	if t.is_empty() or not t.has("canto"):
		return {}
	var nos := Planta.pontos(A)
	var m1 := String(t.de)
	var m2 := String(t.para)
	var viz: Array[Dictionary] = []
	for m in [m1, m2]:
		var outros: Array = A.get("trechos", []).filter(func(o): return String(o.id) != id_trecho and (String(o.de) == m or String(o.para) == m))
		if outros.size() != 1 or absf(float(outros[0].get("curva_m", 0.0))) >= Arco.RETA:
			return {}
		viz.append(outros[0])
	if String(viz[0].id) == String(viz[1].id):
		return {}
	var p1: Vector2 = nos[m1]
	var p2: Vector2 = nos[m2]
	var f1: Vector2 = nos[String(viz[0].para) if String(viz[0].de) == m1 else String(viz[0].de)]
	var f2: Vector2 = nos[String(viz[1].para) if String(viz[1].de) == m2 else String(viz[1].de)]
	var d1 := (p1 - f1).normalized()
	var d2 := (p2 - f2).normalized()
	var den := d1.cross(d2)
	if absf(den) < 0.02:
		return {}  # vizinhas paralelas: não há canto para voltar
	var s := (p2 - p1).cross(d2) / den
	var u := (p2 - p1).cross(d1) / den
	if s <= 0.0 or u <= 0.0 or s > 50.0 or u > 50.0:
		return {}
	return {"m1": m1, "m2": m2, "u1": viz[0], "u2": viz[1], "x": p1 + d1 * s}


## true se a parede pode voltar a ser canto (o painel mostra "Tirar canto").
static func e_canto(A: Dictionary, id_trecho: String) -> bool:
	return not _canto_de(A, id_trecho).is_empty()


## Muda um nó de lugar (as paredes presas a ele vão junto).
static func mover_no(dados: Dictionary, andar: Array, id_no: String, p: Vector2) -> Dictionary:
	var w := Trabalho.new(dados, andar)
	var A := w.do_andar()
	if A.is_empty() or Receita.indice_do_id(A.get("nos", []), id_no) < 0:
		return _vazio()
	var faces_antes := Planta.faces_do_andar(A)
	p = _arred(p)
	w.faz(Operacoes.muda(w.dados, andar + ["nos", id_no], {"p": [p.x, p.y]}))
	_acerta_comodos(w, faces_antes)
	return w.resultado("Mover canto")


## Muda campos de uma parede (espessura, materiais, perfil...).
static func mudar_trecho(dados: Dictionary, andar: Array, id_trecho: String, campos: Dictionary) -> Dictionary:
	var w := Trabalho.new(dados, andar)
	if _trecho(w.do_andar(), id_trecho).is_empty():
		return _vazio()
	w.faz(Operacoes.muda(w.dados, andar + ["trechos", id_trecho], campos))
	return w.resultado("Mudar parede")


# ------------------------------------------------------------------ portas e janelas
## Medidas padrão de cada tipo de abertura (m). O mestre muda depois em cada uma.
const ABERTURAS := {
	"porta": {"largura_m": 1.0, "altura_m": 2.1, "peitoril_m": 0.0, "folhas": 1},
	"janela": {"largura_m": 1.0, "altura_m": 1.1, "peitoril_m": 0.9, "folhas": 1},
	"vao": {"largura_m": 1.2, "altura_m": 2.3, "peitoril_m": 0.0, "folhas": 1},
}
## Modelos prontos de cada tipo (o painel mostra; o mestre ainda ajusta as medidas à mão).
const MODELOS := {
	"porta": [
		["Porta simples", {"largura_m": 1.0, "altura_m": 2.1, "peitoril_m": 0.0, "folhas": 1}],
		["Porta dupla", {"largura_m": 1.8, "altura_m": 2.3, "peitoril_m": 0.0, "folhas": 2}],
		["Portão", {"largura_m": 3.0, "altura_m": 2.8, "peitoril_m": 0.0, "folhas": 2}],
	],
	"janela": [
		["Janela simples", {"largura_m": 1.0, "altura_m": 1.1, "peitoril_m": 0.9, "folhas": 1}],
		["Janela dupla", {"largura_m": 1.8, "altura_m": 1.2, "peitoril_m": 0.9, "folhas": 2}],
		["Janela alta", {"largura_m": 0.6, "altura_m": 0.5, "peitoril_m": 1.8, "folhas": 1}],
	],
	"vao": [
		["Vão de porta", {"largura_m": 1.2, "altura_m": 2.3, "peitoril_m": 0.0, "folhas": 1}],
		["Vão largo", {"largura_m": 2.4, "altura_m": 2.5, "peitoril_m": 0.0, "folhas": 1}],
	],
}
const CAMPOS_ABERTURA := ["largura_m", "altura_m", "peitoril_m", "folhas"]
const FOLGA_PONTA := 0.05  ## distância mínima da abertura até a ponta da parede


## Onde cabe uma abertura de largura "larg" no trecho, perto de d (distância desde o nó "de").
## Devolve o d ajustado para dentro da parede, ou -1 se não cabe (parede curta ou outra abertura no caminho).
static func lugar_da_abertura(andar_d: Dictionary, id_trecho: String, d: float, larg: float, ignorar := "") -> float:
	var t := _trecho(andar_d, id_trecho)
	if t.is_empty():
		return -1.0
	var nos := Planta.pontos(andar_d)
	var comp := Arco.comprimento(nos[String(t.de)], nos[String(t.para)], float(t.get("curva_m", 0.0)))  # na curva, pelo arco
	var meia := larg * 0.5
	var ini := meia + FOLGA_PONTA + float(t.get("espessura_m", 0.2)) * 0.5
	if comp - 2.0 * ini < -1e-6:
		return -1.0
	d = clampf(d, ini, comp - ini)
	for ab in andar_d.get("aberturas", []):
		if String(ab.get("trecho", "")) != id_trecho or String(ab.get("id", "")) == ignorar:
			continue
		var outra_meia := float(ab.get("largura_m", 1.0)) * 0.5
		if absf(float(ab.get("d", 0)) - d) < meia + outra_meia + 0.02:
			return -1.0
	return snappedf(d, PASSO)


## Põe porta, janela ou vão na parede. tipo: "porta", "janela" ou "vao". campos muda as medidas padrão.
static func por_abertura(dados: Dictionary, andar: Array, id_trecho: String, d: float, tipo := "porta", campos := {}) -> Dictionary:
	var w := Trabalho.new(dados, andar)
	var A := w.do_andar()
	if A.is_empty() or not ABERTURAS.has(tipo):
		return _vazio()
	var ab: Dictionary = ABERTURAS[tipo].duplicate()
	ab.merge(campos, true)
	var lugar := lugar_da_abertura(A, id_trecho, d, float(ab.largura_m))
	if lugar < 0.0:
		return _vazio()
	ab["id"] = w.novo_id("b")
	ab["tipo"] = tipo
	ab["trecho"] = id_trecho
	ab["d"] = lugar
	if tipo == "porta" and not ab.has("estado_inicial"):
		ab["estado_inicial"] = "fechada"
	if not A.has("aberturas"):
		return _vazio()
	w.faz(Operacoes.cria(andar + ["aberturas"], ab))
	return w.resultado("Pôr " + ("vão" if tipo == "vao" else tipo))


## Arrasta a abertura ao longo da parede (ou para outra parede).
static func mover_abertura(dados: Dictionary, andar: Array, id_ab: String, id_trecho: String, d: float) -> Dictionary:
	var w := Trabalho.new(dados, andar)
	var A := w.do_andar()
	var i := Receita.indice_do_id(A.get("aberturas", []), id_ab)
	if i < 0:
		return _vazio()
	var ab: Dictionary = A.aberturas[i]
	var lugar := lugar_da_abertura(A, id_trecho, d, float(ab.get("largura_m", 1.0)), id_ab)
	if lugar < 0.0:
		return _vazio()
	w.faz(Operacoes.muda(w.dados, andar + ["aberturas", id_ab], {"trecho": id_trecho, "d": lugar}))
	return w.resultado("Mover abertura")


## Muda medidas de uma abertura (largura_m, altura_m, peitoril_m, folhas). Se a largura nova não cabe
## onde está, ela escorrega pela parede até caber; se não cabe em lugar nenhum, nada muda.
static func mudar_abertura(dados: Dictionary, andar: Array, id_ab: String, campos: Dictionary) -> Dictionary:
	var w := Trabalho.new(dados, andar)
	var A := w.do_andar()
	var i := Receita.indice_do_id(A.get("aberturas", []), id_ab)
	if i < 0:
		return _vazio()
	var ab: Dictionary = A.aberturas[i]
	var novos := {}
	for k in CAMPOS_ABERTURA:
		if campos.has(k):
			if k == "folhas":
				novos[k] = clampi(int(campos[k]), 1, 2)
			else:
				novos[k] = snappedf(maxf(float(campos[k]), 0.0 if k == "peitoril_m" else 0.1), 0.001)
	if novos.has("largura_m"):
		var lugar := lugar_da_abertura(A, String(ab.trecho), float(ab.d), float(novos.largura_m), id_ab)
		if lugar < 0.0:
			lugar = _lugar_livre(A, String(ab.trecho), float(ab.d), float(novos.largura_m), id_ab)
		if lugar < 0.0:
			return _vazio()
		if not is_equal_approx(lugar, float(ab.d)):
			novos["d"] = lugar
	var op := Operacoes.muda(w.dados, andar + ["aberturas", id_ab], novos)
	if op.is_empty():
		return _vazio()
	w.faz(op)
	return w.resultado("Medidas da " + ("porta" if ab.get("tipo") == "porta" else "abertura"))


## Procura, andando pela parede em passos de 5 cm, o lugar livre mais perto de d.
static func _lugar_livre(A: Dictionary, id_trecho: String, d: float, larg: float, ignorar: String) -> float:
	for k in range(1, 200):
		for sinal: float in [1.0, -1.0]:
			var tenta := d + sinal * k * 0.05
			var l := lugar_da_abertura(A, id_trecho, tenta, larg, ignorar)
			if l >= 0.0 and absf(l - tenta) < 1e-4:
				return l
	return -1.0


static func apagar_abertura(dados: Dictionary, andar: Array, id_ab: String) -> Dictionary:
	var w := Trabalho.new(dados, andar)
	if Receita.indice_do_id(w.do_andar().get("aberturas", []), id_ab) < 0:
		return _vazio()
	w.faz(Operacoes.apaga(w.dados, andar + ["aberturas"], id_ab))
	return w.resultado("Apagar abertura")


## Abertura mais perto de p dentro do raio: {id, trecho, d, p} ou {}.
static func abertura_perto(andar_d: Dictionary, p: Vector2, raio: float) -> Dictionary:
	var nos := Planta.pontos(andar_d)
	var melhor := {}
	var dmin := raio
	for ab in andar_d.get("aberturas", []):
		var t := _trecho(andar_d, String(ab.get("trecho", "")))
		if t.is_empty() or not nos.has(String(t.de)) or not nos.has(String(t.para)):
			continue
		var a: Vector2 = nos[String(t.de)]
		var b: Vector2 = nos[String(t.para)]
		var f := float(t.get("curva_m", 0.0))
		var meia := float(ab.get("largura_m", 1.0)) * 0.5
		var d0 := float(ab.get("d", 0))
		var c := Arco.ponto_na_distancia(a, b, f, d0)
		var q := Geometry2D.get_closest_point_to_segment(p, Arco.ponto_na_distancia(a, b, f, d0 - meia), Arco.ponto_na_distancia(a, b, f, d0 + meia))
		var dist := q.distance_to(p)
		if dist <= dmin:
			dmin = dist
			melhor = {"id": String(ab.id), "trecho": String(t.id), "d": float(ab.d), "p": c}
	return melhor


## Abertura de ids (ex.: as portas da partida) que o raio o + d·t atravessa, no espaço do andar (y = 0 no piso):
## {id, trecho, d, t, largura} da mais perto, ou {}. O vão conta da folga ao lado e do peitoril até o alto.
## Raio quase paralelo à parede (porta vista de lado): vale o ponto do piso a até raio_chao da porta.
static func abertura_no_raio(andar_d: Dictionary, o: Vector3, d: Vector3, ids: Dictionary, raio_chao := 0.0) -> Dictionary:
	var nos := Planta.pontos(andar_d)
	var chao := Vector2(INF, INF)
	var t_chao := INF
	if d.y < -1e-6 and o.y > 0.0:
		t_chao = -o.y / d.y
		chao = Vector2(o.x + d.x * t_chao, o.z + d.z * t_chao)
	var melhor := {}
	var t_min := INF
	for ab in andar_d.get("aberturas", []):
		var id := String(ab.get("id", ""))
		if not ids.has(id):
			continue
		var trc := _trecho(andar_d, String(ab.get("trecho", "")))
		if trc.is_empty() or not nos.has(String(trc.de)) or not nos.has(String(trc.para)):
			continue
		var a: Vector2 = nos[String(trc.de)]
		var b: Vector2 = nos[String(trc.para)]
		var f := float(trc.get("curva_m", 0.0))
		var larg := float(ab.get("largura_m", 1.0))
		var d0 := float(ab.get("d", 0))
		var p0 := Arco.ponto_na_distancia(a, b, f, d0 - larg * 0.5)
		var p1 := Arco.ponto_na_distancia(a, b, f, d0 + larg * 0.5)
		var u := p1 - p0
		var comp := u.length()
		if comp < 1e-4:
			continue
		u /= comp
		var n := Vector2(-u.y, u.x)
		var den := n.x * d.x + n.y * d.z
		var t := INF
		if absf(den) > 1e-6:
			t = n.dot(p0 - Vector2(o.x, o.z)) / den
			var q := o + d * t
			var s := u.dot(Vector2(q.x, q.z) - p0)
			var baixo := float(ab.get("peitoril_m", 0.0))
			if t <= 0.0 or s < -0.1 or s > comp + 0.1 or q.y < baixo - 0.1 or q.y > baixo + float(ab.get("altura_m", 2.1)) + 0.1:
				t = INF
		if t == INF and raio_chao > 0.0 and t_chao < INF:
			if Geometry2D.get_closest_point_to_segment(chao, p0, p1).distance_to(chao) <= raio_chao:
				t = t_chao
		if t >= t_min:
			continue
		t_min = t
		melhor = {"id": id, "trecho": String(trc.id), "d": d0, "t": t, "largura": larg,
			"peitoril": float(ab.get("peitoril_m", 0.0)), "altura": float(ab.get("altura_m", 2.1))}
	return melhor


# ------------------------------------------------------------------ consultas para a ferramenta
## Nó mais perto de p dentro do raio: {id, p} ou {}.
static func no_perto(andar_d: Dictionary, p: Vector2, raio: float) -> Dictionary:
	var melhor := {}
	var dmin := raio
	for n in andar_d.get("nos", []):
		var q := Vector2(float(n.p[0]), float(n.p[1]))
		var d := q.distance_to(p)
		if d <= dmin:
			dmin = d
			melhor = {"id": String(n.id), "p": q}
	return melhor


## Trecho mais perto de p dentro do raio: {id, p (ponto mais perto na parede), d (distância),
## s (metros desde o começo da parede, ao longo dela)} ou {}.
static func trecho_perto(andar_d: Dictionary, p: Vector2, raio: float) -> Dictionary:
	var nos := Planta.pontos(andar_d)
	var melhor := {}
	var dmin := raio
	for t in andar_d.get("trechos", []):
		if not nos.has(String(t.de)) or not nos.has(String(t.para)):
			continue
		var a: Vector2 = nos[String(t.de)]
		var b: Vector2 = nos[String(t.para)]
		var pr := Arco.projeta(a, b, float(t.get("curva_m", 0.0)), p)  # parede curva: pelo arco
		var d := float(pr.dist)
		if d <= dmin:
			dmin = d
			melhor = {"id": String(t.id), "p": pr.ponto, "d": d, "s": float(pr.d)}
	return melhor


# ------------------------------------------------------------------ miolo
static func _linha(dados: Dictionary, andar: Array, pontos: Array, fechar: bool, opc: Dictionary, nome: String) -> Dictionary:
	var w := Trabalho.new(dados, andar)
	if andar.is_empty():
		w.cam = _cria_construcao(w, opc.get("construcao", {}))
	var faces_antes := Planta.faces_do_andar(w.do_andar())
	var n := pontos.size()
	var fim := n if fechar else n - 1
	for i in fim:
		_segmento(w, pontos[i], pontos[(i + 1) % n], opc)
	if w.ops.is_empty() or w.ops.size() == (1 if andar.is_empty() else 0):
		return _vazio()  # nada de novo (a parede já existia)
	_acerta_comodos(w, faces_antes)
	return w.resultado(nome)


static func _segmento(w: Trabalho, a: Vector2, b: Vector2, opc: Dictionary) -> void:
	a = _arred(a)
	b = _arred(b)
	if a.distance_to(b) < TOL:
		return
	var na := _no_em(w, a, opc)
	var nb := _no_em(w, b, opc)
	if na == nb:
		return
	var A := w.do_andar()
	var nos := Planta.pontos(A)
	var pa: Vector2 = nos[na]
	var pb: Vector2 = nos[nb]
	var dir := pb - pa
	var L2 := dir.length_squared()
	var paradas: Array = [[0.0, na], [1.0, nb]]
	if absf(float(opc.get("curva_m", 0.0))) >= Arco.RETA:
		_segmento_curvo(w, na, nb, opc)
		return
	# nós que já estão no caminho
	for id in nos:
		if id == na or id == nb:
			continue
		var p: Vector2 = nos[id]
		var s := (p - pa).dot(dir) / L2
		if s > 0.0 and s < 1.0 and Vetor2D.dist_seg(p, pa, pb) < TOL:
			paradas.append([s, id])
	# paredes que cruzam o caminho: parte as duas no cruzamento
	for t in A.get("trechos", []).duplicate():
		var de := String(t.de)
		var para := String(t.para)
		if de in [na, nb] or para in [na, nb] or not nos.has(de) or not nos.has(para):
			continue
		var p0: Vector2 = nos[de]
		var p1: Vector2 = nos[para]
		var cruza := Arco.cruzamentos(p0, p1, float(t.get("curva_m", 0.0)), pa, pb)
		if cruza.is_empty():
			continue
		var x: Vector2 = cruza[0]  # parede curva cruzada duas vezes: parte na primeira (a outra fica)
		if x.distance_to(p0) < TOL or x.distance_to(p1) < TOL or x.distance_to(pa) < TOL or x.distance_to(pb) < TOL:
			continue
		var m := _parte_trecho(w, String(t.id), x)
		var pm: Vector2 = Planta.pontos(w.do_andar())[m]
		paradas.append([(pm - pa).dot(dir) / L2, m])
	paradas.sort_custom(func(p, q): return p[0] < q[0])
	for i in paradas.size() - 1:
		var u := String(paradas[i][1])
		var v := String(paradas[i + 1][1])
		if u != v and _ligacao(w.do_andar(), u, v).is_empty():
			_cria_trecho(w, u, v, opc)


## Parede curva de na até nb: para nos nós que já estão em cima do arco e parte as paredes que o arco
## cruza (retas ou curvas); cada pedaço fica no mesmo círculo. A corda não importa, só o arco.
static func _segmento_curvo(w: Trabalho, na: String, nb: String, opc: Dictionary) -> void:
	var A := w.do_andar()
	var nos := Planta.pontos(A)
	var pa: Vector2 = nos[na]
	var pb: Vector2 = nos[nb]
	var f := Arco.flecha_valida(pa, pb, float(opc.curva_m))
	var paradas: Array = [[0.0, na], [1.0, nb]]
	for id in nos:
		if id == na or id == nb:
			continue
		var pr := Arco.projeta(pa, pb, f, nos[id])
		if float(pr.dist) < TOL and float(pr.t) > 0.0 and float(pr.t) < 1.0:
			paradas.append([float(pr.t), id])
	# cruzamentos com as paredes de antes (o arco em pedacinhos de 0,25 m)
	var P := Arco.pontos_por_metro(pa, pb, f, 0.25)
	var xs: Array[Vector2] = []
	for t in A.get("trechos", []):
		var de := String(t.de)
		var para := String(t.para)
		if de in [na, nb] or para in [na, nb] or not nos.has(de) or not nos.has(para):
			continue
		for i in P.size() - 1:
			for x: Vector2 in Arco.cruzamentos(nos[de], nos[para], float(t.get("curva_m", 0.0)), P[i], P[i + 1]):
				if x.distance_to(pa) > TOL and x.distance_to(pb) > TOL and xs.all(func(y: Vector2) -> bool: return y.distance_to(x) > TOL):
					xs.append(x)
	for x in xs:
		# o cruzamento vem de pedacinhos retos (erro de alguns mm): acha a parede com folga e parte nela
		var m := ""
		var perto := no_perto(w.do_andar(), x, 0.02)
		if not perto.is_empty():
			m = perto.id
		else:
			var tp := trecho_perto(w.do_andar(), x, 0.05)
			m = _parte_trecho(w, tp.id, x) if not tp.is_empty() else _cria_no(w, x)
		var pm: Vector2 = Planta.pontos(w.do_andar())[m]
		var t_m := float(Arco.projeta(pa, pb, f, pm).t)
		if t_m > 0.0 and t_m < 1.0 and not paradas.any(func(q): return String(q[1]) == m):
			paradas.append([t_m, m])
	paradas.sort_custom(func(p, q): return p[0] < q[0])
	for i in paradas.size() - 1:
		var u := String(paradas[i][1])
		var v := String(paradas[i + 1][1])
		if u == v or not _ligacao(w.do_andar(), u, v).is_empty():
			continue
		var o := opc.duplicate()
		o["curva_m"] = snappedf(Arco.flecha_parte(pa, pb, f, float(paradas[i][0]), float(paradas[i + 1][0])), 0.0001)
		_cria_trecho(w, u, v, o)


## Nó no ponto: reaproveita um que já existe, ou parte a parede que passa ali, ou cria um solto.
static func _no_em(w: Trabalho, p: Vector2, _opc: Dictionary) -> String:
	var A := w.do_andar()
	var perto := no_perto(A, p, TOL)
	if not perto.is_empty():
		return perto.id
	var perto_t := trecho_perto(A, p, TOL)
	if not perto_t.is_empty():
		return _parte_trecho(w, perto_t.id, p)
	return _cria_no(w, p)


static func _cria_no(w: Trabalho, p: Vector2) -> String:
	p = _arred(p)
	var id := w.novo_id("n")
	w.faz(Operacoes.cria(w.cam + ["nos"], {"id": id, "p": [p.x, p.y]}))
	return id


static func _cria_trecho(w: Trabalho, de: String, para: String, opc: Dictionary) -> String:
	var t := {"id": w.novo_id("t"), "de": de, "para": para}
	for k in CAMPOS_PAREDE:
		if opc.has(k):
			t[k] = opc[k]
		elif PADRAO.has(k):
			t[k] = PADRAO[k]
	w.faz(Operacoes.cria(w.cam + ["trechos"], t))
	return t.id


## Parte o trecho no ponto p: ele vai até o nó novo e um trecho igual segue dali até o fim.
## Portas e janelas depois do corte passam para o trecho novo.
static func _parte_trecho(w: Trabalho, id_trecho: String, p: Vector2) -> String:
	var m := _cria_no(w, p)
	var A := w.do_andar()
	var lista: Array = A.get("trechos", [])
	var i := Receita.indice_do_id(lista, id_trecho)
	var t: Dictionary = lista[i]
	var nos := Planta.pontos(A)
	var corte: float = nos[String(t.de)].distance_to(nos[m])
	var fim := String(t.para)
	var novo: Dictionary = t.duplicate(true)
	novo.id = w.novo_id("t")
	novo.de = m
	novo.para = fim
	var muda := {"para": m}
	var f := float(t.get("curva_m", 0.0))
	if absf(f) >= Arco.RETA:
		# parede curva: os dois pedaços continuam no mesmo círculo (o nó novo vai para cima do arco)
		var a: Vector2 = nos[String(t.de)]
		var b: Vector2 = nos[fim]
		var pr := Arco.projeta(a, b, f, nos[m])
		var tt := float(pr.t)
		corte = float(pr.d)
		w.faz(Operacoes.muda(w.dados, w.cam + ["nos", m], {"p": [snappedf(pr.ponto.x, 0.0001), snappedf(pr.ponto.y, 0.0001)]}))
		muda["curva_m"] = snappedf(Arco.flecha_parte(a, b, f, 0.0, tt), 0.0001)
		novo["curva_m"] = snappedf(Arco.flecha_parte(a, b, f, tt, 1.0), 0.0001)
	w.faz(Operacoes.muda(w.dados, w.cam + ["trechos", id_trecho], muda))
	w.faz(Operacoes.cria(w.cam + ["trechos"], novo, i + 1))
	for ab in A.get("aberturas", []).duplicate():
		if String(ab.get("trecho", "")) == id_trecho and float(ab.get("d", 0)) > corte:
			w.faz(Operacoes.muda(w.dados, w.cam + ["aberturas", String(ab.id)], {"trecho": novo.id, "d": snappedf(float(ab.d) - corte, PASSO)}))
	return m


## Depois de apagar: nó sem parede some; nó entre duas paredes iguais e em linha é dissolvido.
static func _arruma_no(w: Trabalho, id_no: String) -> void:
	var A := w.do_andar()
	var ligados: Array = []
	for t in A.get("trechos", []):
		if String(t.de) == id_no or String(t.para) == id_no:
			ligados.append(t)
	if ligados.is_empty():
		w.faz(Operacoes.apaga(w.dados, w.cam + ["nos"], id_no))
		return
	if ligados.size() != 2:
		return
	var nos := Planta.pontos(A)
	var t1: Dictionary = ligados[0]
	var t2: Dictionary = ligados[1]
	var X := String(t1.para) if String(t1.de) == id_no else String(t1.de)
	var Y := String(t2.para) if String(t2.de) == id_no else String(t2.de)
	if X == Y:
		return
	if absf(float(t1.get("curva_m", 0.0))) >= Arco.RETA or absf(float(t2.get("curva_m", 0.0))) >= Arco.RETA:
		return  # parede curva: o nó fica
	var pn: Vector2 = nos[id_no]
	var px: Vector2 = nos[X]
	var py: Vector2 = nos[Y]
	var d1 := (pn - px).normalized()
	var d2 := (py - pn).normalized()
	if d1.dot(d2) < 1.0 - 1e-6:
		return  # faz curva: o nó fica
	# lados A e B vistos andando de X para Y
	var lados1 := _lados(t1, String(t1.de) == X)
	var lados2 := _lados(t2, String(t2.de) == id_no)
	if lados1 != lados2:
		return
	for k in ["espessura_m", "perfil", "altura_m"]:
		if t1.get(k) != t2.get(k):
			return
	var L1 := px.distance_to(pn)
	var L2 := pn.distance_to(py)
	# t1 passa a ir até Y (mantém o sentido dele); portas de t2 passam para t1
	var muda_t1 := {"para": Y} if String(t1.de) == X else {"de": Y}
	var desloca_t1 := 0.0 if String(t1.de) == X else L2
	for ab in A.get("aberturas", []).duplicate():
		var do_trecho := String(ab.get("trecho", ""))
		var d := float(ab.get("d", 0))
		if do_trecho == String(t1.id) and desloca_t1 != 0.0:
			w.faz(Operacoes.muda(w.dados, w.cam + ["aberturas", String(ab.id)], {"d": snappedf(d + desloca_t1, PASSO)}))
		elif do_trecho == String(t2.id):
			var de_Y := L2 - d if String(t2.de) == id_no else d  # distância a partir de Y
			var novo_d := (L1 + L2 - de_Y) if String(t1.de) == X else de_Y
			w.faz(Operacoes.muda(w.dados, w.cam + ["aberturas", String(ab.id)], {"trecho": String(t1.id), "d": snappedf(novo_d, PASSO)}))
	w.faz(Operacoes.muda(w.dados, w.cam + ["trechos", String(t1.id)], muda_t1))
	w.faz(Operacoes.apaga(w.dados, w.cam + ["trechos"], String(t2.id)))
	w.faz(Operacoes.apaga(w.dados, w.cam + ["nos"], id_no))


static func _lados(t: Dictionary, no_sentido: bool) -> Array:
	var a = t.get("material_a")
	var b = t.get("material_b")
	return [a, b] if no_sentido else [b, a]


## Mantém os registros de cômodo coerentes com as faces novas:
## - cômodo dividido: a parte nova herda piso, teto e tipo;
## - ponto do registro em cima de parede nova: vai para dentro do cômodo;
## - dois registros no mesmo cômodo (parede apagada): fica o primeiro.
static func _acerta_comodos(w: Trabalho, faces_antes: Array) -> void:
	var A := w.do_andar()
	var depois := Planta.faces_do_andar(A)
	var registros: Array = A.get("comodos", []).duplicate()
	var dono_antes := {}  # índice da face antiga -> registro
	for q in registros:
		var i := Planta.indice_da_face(faces_antes, _pt(q))
		if i >= 0 and not dono_antes.has(i):
			dono_antes[i] = q
	var com_registro := {}
	for q in registros:
		var p := _pt(q)
		var j := Planta.indice_da_face(depois, p)
		var na_borda := j >= 0 and Vetor2D.dist_poli(depois[j].pontos, p, true) < 0.05
		if j < 0 or na_borda:
			# o ponto caiu em cima de parede: escolhe a maior parte do cômodo antigo
			var i := Planta.indice_da_face(faces_antes, p)
			var alvo := -1
			for k in depois.size():
				if i >= 0 and Vetor2D.dentro(faces_antes[i].pontos, Planta.ponto_interno(depois[k].pontos)):
					if alvo < 0 or depois[k].area > depois[alvo].area:
						alvo = k
			if alvo < 0:
				continue
			var np := _arred(Planta.ponto_interno(depois[alvo].pontos))
			w.faz(Operacoes.muda(w.dados, w.cam + ["comodos", String(q.id)], {"ponto": [np.x, np.y]}))
			j = alvo
		if com_registro.has(j):
			w.faz(Operacoes.apaga(w.dados, w.cam + ["comodos"], String(q.id)))
		else:
			com_registro[j] = true
	for k in depois.size():
		if com_registro.has(k):
			continue
		var pi := Planta.ponto_interno(depois[k].pontos)
		var i := Planta.indice_da_face(faces_antes, pi)
		if i < 0 or not dono_antes.has(i):
			continue
		var novo: Dictionary = dono_antes[i].duplicate(true)
		novo.erase("nome")
		novo.id = w.novo_id("q")
		pi = _arred(pi)
		novo.ponto = [pi.x, pi.y]
		w.faz(Operacoes.cria(w.cam + ["comodos"], novo))
		com_registro[k] = true


## extra: campos a mais da construção nova (caverna: {"tipo": "caverna"}); "andar" entra no andar.
static func _cria_construcao(w: Trabalho, extra := {}) -> Array:
	if not w.dados.has("construcoes"):
		w.dados["construcoes"] = []  # (a lista vazia não precisa de operação: a receita nova já tem)
	var c_id := w.novo_id("c")
	var a_id := w.novo_id("a")
	var c := {
		"id": c_id, "nome": Construcoes.nome_novo(w.dados), "pos": [0, 0, 0], "giro": 0, "modo": "completa",
		"andares": [{"id": a_id, "cota_m": 0, "pe_direito_m": 3, "nos": [], "trechos": [], "aberturas": [], "comodos": [], "escadas": []}],
	}
	for k in extra:
		if k == "andar":
			for ka in extra.andar:
				c.andares[0][ka] = extra.andar[ka]
		else:
			c[k] = extra[k]
	w.faz(Operacoes.cria(["construcoes"], c))
	return ["construcoes", c_id, "andares", a_id]


static func _trecho(A: Dictionary, id: String) -> Dictionary:
	for t in A.get("trechos", []):
		if String(t.get("id", "")) == id:
			return t
	return {}


static func _ligacao(A: Dictionary, u: String, v: String) -> Dictionary:
	for t in A.get("trechos", []):
		if (String(t.de) == u and String(t.para) == v) or (String(t.de) == v and String(t.para) == u):
			return t
	return {}


static func _pt(q: Dictionary) -> Vector2:
	var p: Array = q.get("ponto", [0, 0])
	return Vector2(float(p[0]), float(p[1]))


static func _arred(p: Vector2) -> Vector2:
	return Vector2(snappedf(p.x, PASSO), snappedf(p.y, PASSO))


static func _vazio() -> Dictionary:
	return {"ops": [], "nome": "", "andar": []}


## Cópia de trabalho: as operações são aplicadas nela à medida que saem, para o passo seguinte
## enxergar o que o anterior fez. Só a lista de construções é copiada.
class Trabalho:
	var dados: Dictionary
	var cam: Array
	var ops: Array = []
	var _usados := {}
	var _prox := {}
	var _com_ids := false

	func _init(d: Dictionary, andar: Array) -> void:
		dados = d.duplicate()
		dados["construcoes"] = d.get("construcoes", []).duplicate(true)
		cam = andar

	func do_andar() -> Dictionary:
		if cam.is_empty():
			return {}
		var a = Receita.resolver(dados, cam)
		if typeof(a) == TYPE_DICTIONARY:
			return a
		return {}

	## Id novo e único na receita (como Receita.novo_id), sem varrer a receita a cada pedido: os ids são
	## lidos uma vez e os novos daqui ficam marcados.
	func novo_id(prefixo: String) -> String:
		if not _com_ids:
			_usados = Receita.ids(dados)
			_com_ids = true
		var n: int = _prox.get(prefixo, 1)
		while _usados.has("%s%d" % [prefixo, n]):
			n += 1
		var id := "%s%d" % [prefixo, n]
		_usados[id] = true
		_prox[prefixo] = n + 1
		return id

	func faz(op: Dictionary) -> void:
		if op.is_empty():
			return
		if Operacoes.aplicar(dados, op, 1):
			ops.append(op)
		else:
			push_error("EdicaoParedes: operação não aplicou: %s" % op)

	func resultado(nome: String) -> Dictionary:
		return {"ops": ops, "nome": nome if not ops.is_empty() else "", "andar": cam}
