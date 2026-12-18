class_name EdicaoAndares
extends RefCounted
## Edição dos andares de uma construção, em dados puros: andar novo, trocar de andar, cômodo vazio e pilar.
## Entrada: a receita e o caminho do andar ativo (["construcoes", c, "andares", a]).
## Saída: {ops, nome, andar} para o Histórico, igual à EdicaoParedes (nada é mudado na receita recebida).
##
## Andar de cima: o piso sai dos cômodos dele. Cômodo com "vazio": true não tem piso (mezanino,
## pé-direito duplo, buraco de escada). Parede de perfil "guarda_corpo" é baixa e só barra o movimento.

const PE_DIREITO := 3.0
const PILAR := {"tam_m": 0.4, "forma": "quadrado", "material": "parede"}
const FORMAS_PILAR := ["quadrado", "redondo"]
const PERFIS_BAIXOS := {"guarda_corpo": 1.0, "ameia": 1.0, "meia": 1.2, "balaustrada": 1.0}  ## perfil -> altura padrão (m)


# ------------------------------------------------------------------ consulta
## Os andares da construção do caminho, do mais baixo para o mais alto: [{id, cota_m, ...}].
static func andares(dados: Dictionary, cam: Array) -> Array:
	if cam.size() < 2:
		return []
	var c = Receita.resolver(dados, cam.slice(0, 2))
	if typeof(c) != TYPE_DICTIONARY:
		return []
	var lista: Array = c.get("andares", []).duplicate()
	lista.sort_custom(func(p, q): return float(p.get("cota_m", 0)) < float(q.get("cota_m", 0)))
	return lista


## Caminho do andar "passo" acima (1) ou abaixo (-1) do atual, ou [] se não houver.
static func vizinho(dados: Dictionary, cam: Array, passo: int) -> Array:
	var lista := andares(dados, cam)
	for i in lista.size():
		if String(lista[i].id) == String(cam[3]):
			var j := i + passo
			if j >= 0 and j < lista.size():
				return cam.slice(0, 3) + [String(lista[j].id)]
	return []


## Posição do andar na construção (1 = térreo) e o total: [n, total].
static func numero(dados: Dictionary, cam: Array) -> Array:
	var lista := andares(dados, cam)
	for i in lista.size():
		if cam.size() >= 4 and String(lista[i].id) == String(cam[3]):
			return [i + 1, lista.size()]
	return [0, lista.size()]


## O andar logo abaixo do caminho (dicionário), ou {}.
static func de_baixo(dados: Dictionary, cam: Array) -> Dictionary:
	var v := vizinho(dados, cam, -1)
	if v.is_empty():
		return {}
	var a = Receita.resolver(dados, v)
	return a if typeof(a) == TYPE_DICTIONARY else {}


## Altura da parede: a do trecho, senão a do perfil baixo, senão o pé-direito do andar.
static func altura_trecho(t: Dictionary, pe_direito: float) -> float:
	if t.has("altura_m"):
		return float(t.altura_m)
	return float(PERFIS_BAIXOS.get(String(t.get("perfil", "cheia")), pe_direito))


## Trechos de fora do andar: os que só um cômodo usa (do outro lado não há cômodo).
static func trechos_de_fora(andar_d: Dictionary) -> Array:
	var nos := Planta.pontos(andar_d)
	var uso := {}
	for f in Planta.faces_do_andar(andar_d, nos):
		var ids: Array = f.nos
		for i in ids.size():
			var k := _chave(String(ids[i]), String(ids[(i + 1) % ids.size()]))
			uso[k] = int(uso.get(k, 0)) + 1
	var saida: Array = []
	for t in andar_d.get("trechos", []):
		if int(uso.get(_chave(String(t.de), String(t.para)), 0)) == 1:
			saida.append(t)
	return saida


static func _chave(u: String, v: String) -> String:
	return u + "|" + v if u < v else v + "|" + u


# ------------------------------------------------------------------ andares
## Andar novo em cima do mais alto da construção. copiar = traz as paredes de fora do andar de baixo
## (com a mesma espessura e material, sem portas nem janelas). O andar novo vira o ativo.
static func novo(dados: Dictionary, cam: Array, copiar := true) -> Dictionary:
	var lista := andares(dados, cam)
	if lista.is_empty():
		return _vazio()
	var topo: Dictionary = lista[-1]
	var pe := float(topo.get("pe_direito_m", PE_DIREITO))
	var livres := _Ids.new(dados)
	var a := {
		"id": livres.novo("a"), "cota_m": snappedf(float(topo.get("cota_m", 0)) + pe, 0.0001), "pe_direito_m": pe,
		"nos": [], "trechos": [], "aberturas": [], "comodos": [], "escadas": [], "pilares": [],
	}
	if copiar:
		var pontos := Planta.pontos(topo)
		var novo_no := {}
		for t in trechos_de_fora(topo):
			for lado in ["de", "para"]:
				var id_velho := String(t[lado])
				if not novo_no.has(id_velho):
					var p: Vector2 = pontos[id_velho]
					novo_no[id_velho] = livres.novo("n")
					a.nos.append({"id": novo_no[id_velho], "p": [p.x, p.y]})
			var t2: Dictionary = t.duplicate(true)
			t2.id = livres.novo("t")
			t2.de = novo_no[String(t.de)]
			t2.para = novo_no[String(t.para)]
			t2.erase("altura_m")
			a.trechos.append(t2)
	var lista_cam: Array = cam.slice(0, 2) + ["andares"]
	return {"ops": [Operacoes.cria(lista_cam, a)], "nome": "Andar novo", "andar": lista_cam + [a.id]}


## Apaga o andar (se não for o único). O ativo passa para o de baixo (ou o de cima).
static func apagar(dados: Dictionary, cam: Array) -> Dictionary:
	var lista := andares(dados, cam)
	if lista.size() < 2 or cam.size() < 4:
		return _vazio()
	var outro := vizinho(dados, cam, -1)
	if outro.is_empty():
		outro = vizinho(dados, cam, 1)
	var ops: Array = [Operacoes.apaga(dados, cam.slice(0, 3), String(cam[3]))]
	# tokens que estavam neste andar descem (ou sobem) para o andar que fica: não somem no ar
	var A = Receita.resolver(dados, cam)
	var B = Receita.resolver(dados, outro)
	var c = Receita.resolver(dados, cam.slice(0, 2))
	if typeof(A) == TYPE_DICTIONARY and typeof(B) == TYPE_DICTIONARY and typeof(c) == TYPE_DICTIONARY:
		var y := float(c.get("pos", [0, 0, 0])[1])
		var ya := y + float(A.get("cota_m", 0))
		var yb := y + float(B.get("cota_m", 0))
		var topo := ya + float(A.get("pe_direito_m", PE_DIREITO))
		var g := Grade.de_receita(dados)
		for t in dados.get("tokens_iniciais", []):
			var cota := float(t.get("cota_m", 0))
			if cota < ya - 0.05 or cota >= topo - 0.05:
				continue
			var casa: Array = t.get("casa", [0, 0])
			var outra := construcao_em(dados, g.centro(Vector2i(int(casa[0]), int(casa[1])), int(t.get("tamanho", 1))))
			if outra != "" and outra != String(cam[1]):
				continue  # está em outra construção
			var o := Operacoes.muda(dados, ["tokens_iniciais", String(t.id)], {"cota_m": snappedf(yb, 0.01)})
			if not o.is_empty():
				ops.append(o)
	return {"ops": ops, "nome": "Apagar andar", "andar": outro}




## Muda campos do andar (pe_direito_m, cota_m). Mudar o pé-direito sobe ou desce os andares de cima
## junto (cada um continua apoiado no de baixo).
static func mudar(dados: Dictionary, cam: Array, campos: Dictionary) -> Dictionary:
	var A = Receita.resolver(dados, cam)
	if typeof(A) != TYPE_DICTIONARY:
		return _vazio()
	var op := Operacoes.muda(dados, cam, campos)
	if op.is_empty():
		return _vazio()
	var ops: Array = [op]
	if campos.has("pe_direito_m"):
		var delta := float(campos.pe_direito_m) - float(A.get("pe_direito_m", PE_DIREITO))
		var cota := float(A.get("cota_m", 0))
		for b in andares(dados, cam):
			if float(b.get("cota_m", 0)) > cota + 0.01:
				var o := Operacoes.muda(dados, cam.slice(0, 3) + [String(b.id)], {"cota_m": snappedf(float(b.cota_m) + delta, 0.0001)})
				if not o.is_empty():
					ops.append(o)
	return {"ops": ops, "nome": "Mudar andar", "andar": cam, "junta": "andar:%s:%s" % [cam[-1], ",".join(campos.keys())]}


# ------------------------------------------------------------------ cômodos
## O cômodo (da Planta) que contém p, ou {}.
static func comodo_em(andar_d: Dictionary, p: Vector2) -> Dictionary:
	var pl := Planta.do_andar(andar_d)
	var i := Planta.indice_da_face(pl.faces, p)
	return pl.comodos[i] if i >= 0 else {}


## Muda campos do cômodo que contém p (vazio, piso, nome). Cria o registro se ele ainda não tiver.
static func mudar_comodo(dados: Dictionary, cam: Array, p: Vector2, campos: Dictionary) -> Dictionary:
	var A = Receita.resolver(dados, cam)
	if typeof(A) != TYPE_DICTIONARY:
		return _vazio()
	var q := comodo_em(A, p)
	if q.is_empty():
		return _vazio()
	if q.registro:
		var op := Operacoes.muda(dados, cam + ["comodos", q.id], campos)
		return {"ops": [op] if not op.is_empty() else [], "nome": "Mudar cômodo", "andar": cam}
	var pi := Planta.ponto_interno(q.contorno)
	var reg := {"id": Receita.novo_id(dados, "q"), "ponto": [snappedf(pi.x, 0.0001), snappedf(pi.y, 0.0001)]}
	reg.merge(campos, true)
	return {"ops": [Operacoes.cria(cam + ["comodos"], reg)], "nome": "Mudar cômodo", "andar": cam}


## Troca piso por vazio (e de volta) no cômodo que contém p.
static func alternar_vazio(dados: Dictionary, cam: Array, p: Vector2) -> Dictionary:
	var A = Receita.resolver(dados, cam)
	if typeof(A) != TYPE_DICTIONARY:
		return _vazio()
	var q := comodo_em(A, p)
	if q.is_empty():
		return _vazio()
	var r := mudar_comodo(dados, cam, p, {"vazio": not bool(q.get("vazio", false))})
	r.nome = "Tirar o piso" if not bool(q.get("vazio", false)) else "Pôr o piso"
	return r


# ------------------------------------------------------------------ pilares
## Pilar solto no ponto p (espaço da construção). opc: tam_m, forma, material.
static func por_pilar(dados: Dictionary, cam: Array, p: Vector2, opc := {}) -> Dictionary:
	var A = Receita.resolver(dados, cam)
	if typeof(A) != TYPE_DICTIONARY:
		return _vazio()
	var pil := {"id": Receita.novo_id(dados, "p"), "p": [snappedf(p.x, 0.0001), snappedf(p.y, 0.0001)]}
	for k in PILAR:
		pil[k] = opc.get(k, PILAR[k])
	var ops: Array = []
	if not A.has("pilares"):
		ops.append(Operacoes.muda(dados, cam, {"pilares": []}))
	ops.append(Operacoes.cria(cam + ["pilares"], pil))
	return {"ops": ops, "nome": "Pôr pilar", "andar": cam}


static func mover_pilar(dados: Dictionary, cam: Array, id: String, p: Vector2) -> Dictionary:
	var op := Operacoes.muda(dados, cam + ["pilares", id], {"p": [snappedf(p.x, 0.0001), snappedf(p.y, 0.0001)]})
	return {"ops": [op] if not op.is_empty() else [], "nome": "Mover pilar", "andar": cam}


static func apagar_pilar(dados: Dictionary, cam: Array, id: String) -> Dictionary:
	var op := Operacoes.apaga(dados, cam + ["pilares"], id)
	return {"ops": [op] if not op.is_empty() else [], "nome": "Apagar pilar", "andar": cam}


## O pilar mais perto de p (até raio + metade do tamanho), ou {}.
static func pilar_perto(andar_d: Dictionary, p: Vector2, raio: float) -> Dictionary:
	var melhor := {}
	var dm := INF
	for pil in andar_d.get("pilares", []):
		var q := Vector2(float(pil.p[0]), float(pil.p[1]))
		var d := q.distance_to(p)
		if d <= raio + float(pil.get("tam_m", 0.4)) * 0.5 and d < dm:
			dm = d
			melhor = pil
	return melhor


## Contorno do pilar (espaço da construção): quadrado ou 12 lados.
static func contorno_pilar(pil: Dictionary) -> PackedVector2Array:
	var c := Vector2(float(pil.p[0]), float(pil.p[1]))
	var h := float(pil.get("tam_m", 0.4)) * 0.5
	var saida := PackedVector2Array()
	if String(pil.get("forma", "quadrado")) == "redondo":
		for i in 12:
			var ang := TAU * i / 12.0
			saida.append(c + Vector2(cos(ang), sin(ang)) * h)
	else:
		saida = PackedVector2Array([c + Vector2(-h, -h), c + Vector2(h, -h), c + Vector2(h, h), c + Vector2(-h, h)])
	return saida


## Id da construção em cuja planta (algum andar, cômodo com ou sem piso) o ponto p (mundo) está, ou "".
static func construcao_em(dados: Dictionary, p: Vector2) -> String:
	for c in dados.get("construcoes", []):
		if not Construcoes.caixa(c, 0.5).has_point(p):
			continue  # caixa primeiro: com muitas casas só monta a planta das que estão perto
		var pos: Array = c.get("pos", [0, 0, 0])
		var xf := Transform2D(-deg_to_rad(float(c.get("giro", 0))), Vector2(float(pos[0]), float(pos[2])))
		var local := xf.affine_inverse() * p
		for a in c.get("andares", []):
			for q in Planta.do_andar(a).comodos:
				if Geometry2D.is_point_in_polygon(local, q.contorno):
					return String(c.get("id", ""))
	return ""


static func _vazio() -> Dictionary:
	return {"ops": [], "nome": "", "andar": []}


## Ids livres em sequência (vários no mesmo lote sem repetir).
class _Ids:
	var usados: Dictionary

	func _init(dados: Dictionary) -> void:
		usados = Receita.ids(dados)

	func novo(prefixo: String) -> String:
		var n := 1
		while usados.has("%s%d" % [prefixo, n]):
			n += 1
		var id := "%s%d" % [prefixo, n]
		usados[id] = true
		return id
