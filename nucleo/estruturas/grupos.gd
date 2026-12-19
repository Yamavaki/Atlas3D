class_name Grupos
extends RefCounted
## Grupos: a camada de organização por cima das peças, como as camadas do Photoshop ou do Atlas.
## Um grupo guarda ids de peças da raiz da receita (construções, objetos, luzes) e de outros grupos.
## Não tem geometria nem posição: mover o grupo é mover cada peça dele em volta do meio da caixa.
##
##   "grupos": [{id, nome, pai, membros: [ids], travado?, visivel?}]
##
## Regras: uma peça fica em um grupo só; grupo dentro de grupo sem limite, mas nunca em ciclo; um id que
## não existe mais (peça apagada por outro comando) é ignorado. Entrada: a receita. Saída: {ops, nome}
## para o Histórico (um passo, um Ctrl+Z), ou dados de leitura (membros, caixa).

const LISTAS := ["construcoes", "objetos", "luzes", "formas"]  ## onde moram as peças que entram em grupo
const LISTA := "grupos"
const VAZIO := {"ops": [], "nome": ""}


# ------------------------------------------------------------------ leitura
static func lista(dados: Dictionary) -> Array:
	return dados.get(LISTA, [])


## O grupo de id gid, ou {}.
static func de(dados: Dictionary, gid: String) -> Dictionary:
	for g in lista(dados):
		if String(g.get("id", "")) == gid:
			return g
	return {}


## O id do grupo que guarda o membro (peça ou grupo), ou "".
static func pai_de(dados: Dictionary, membro: String) -> String:
	for g in lista(dados):
		if membro in g.get("membros", []):
			return String(g.id)
	return ""


## Lista da raiz onde mora a peça ("construcoes", "objetos", "luzes"), "grupos" para grupo, ou "".
static func lista_da_peca(dados: Dictionary, id: String) -> String:
	for nome in LISTAS + [LISTA]:
		if Receita.indice_do_id(dados.get(nome, []), id) >= 0:
			return nome
	return ""


## As peças do grupo, descendo nos grupos de dentro (só ids que existem).
static func pecas(dados: Dictionary, gid: String) -> Array:
	var saida: Array = []
	_pecas(dados, gid, saida, {})
	return saida


static func _pecas(dados: Dictionary, gid: String, saida: Array, visto: Dictionary) -> void:
	if visto.has(gid):
		return  # ciclo num arquivo estragado: para aqui
	visto[gid] = true
	for m in de(dados, gid).get("membros", []):
		var onde := lista_da_peca(dados, String(m))
		if onde == LISTA:
			_pecas(dados, String(m), saida, visto)
		elif onde != "":
			saida.append(String(m))


## O grupo de mais alto nível que contém a peça (o que um clique escolhe), ou "" se a peça está solta.
static func raiz_de(dados: Dictionary, id: String) -> String:
	var atual := pai_de(dados, id)
	var visto := {}
	while atual != "" and not visto.has(atual):
		visto[atual] = true
		var acima := pai_de(dados, atual)
		if acima == "":
			return atual
		atual = acima
	return atual


## true se a fica dentro de b (b é a ou um ancestral de a).
static func dentro_de(dados: Dictionary, a: String, b: String) -> bool:
	var atual := a
	var visto := {}
	while atual != "" and not visto.has(atual):
		if atual == b:
			return true
		visto[atual] = true
		atual = pai_de(dados, atual)
	return false


## Caixa (mundo, x e z) das peças, ou Rect2 com posição INF se não houver nada.
static func caixa(dados: Dictionary, ids: Array) -> Rect2:
	var r := Rect2(Vector2(INF, INF), Vector2.ZERO)
	for id in _expandir(dados, ids):
		var onde := lista_da_peca(dados, id)
		var item = Receita.resolver(dados, [onde, id])
		var ri := Rect2(Vector2(INF, INF), Vector2.ZERO)
		if onde == "construcoes":
			ri = Construcoes.caixa(item, 0.0)
		elif typeof(item) == TYPE_DICTIONARY and item.has("pos"):
			var p: Array = item.pos
			ri = Rect2(Vector2(float(p[0]), float(p[2] if p.size() > 2 else 0.0)), Vector2.ZERO)
		if ri.position.x == INF:
			continue
		r = ri if r.position.x == INF else r.merge(ri)
	return r


## Peças escondidas: as de grupos com "visivel": false (ou dentro de um). {id: true}; vazio se nada está
## escondido (o caso comum sai logo). Escondida não é desenhada nem barra nada no jogo (camada desligada).
static func escondidas(dados: Dictionary) -> Dictionary:
	var saida := {}
	for g in lista(dados):
		if g.get("visivel", true) == false:
			for id in pecas(dados, String(g.get("id", ""))):
				saida[id] = true
	return saida


## O grupo está escondido (ele ou um de fora dele)?
static func escondido(dados: Dictionary, gid: String) -> bool:
	var atual := gid
	var visto := {}
	while atual != "" and not visto.has(atual):
		visto[atual] = true
		if de(dados, atual).get("visivel", true) == false:
			return true
		atual = pai_de(dados, atual)
	return false


## Os ids das peças (grupos viram as peças deles), sem repetir.
static func _expandir(dados: Dictionary, ids: Array) -> Array:
	var saida: Array = []
	for id in ids:
		var lst: Array = pecas(dados, String(id)) if lista_da_peca(dados, String(id)) == LISTA else [String(id)]
		for x in lst:
			if not x in saida and lista_da_peca(dados, x) != "":
				saida.append(x)
	return saida


# ------------------------------------------------------------------ organizar
## Grupo novo com os membros (peças ou grupos). Eles saem do grupo onde estavam; o grupo novo entra no
## pai comum deles (se todos tinham o mesmo), senão fica na raiz.
static func criar(dados: Dictionary, membros: Array, nome := "") -> Dictionary:
	var ms: Array = []
	for m in membros:
		if lista_da_peca(dados, String(m)) != "" and not String(m) in ms:
			ms.append(String(m))
	if ms.is_empty():
		return VAZIO
	var pais := {}
	for m in ms:
		pais[pai_de(dados, m)] = true
	var pai := String(pais.keys()[0]) if pais.size() == 1 else ""
	var gid := Receita.novo_id(dados, "g")
	var ops := _garantir_lista(dados)
	ops += _tirar_dos_pais(dados, ms, pai)
	for m in ms:
		if lista_da_peca(dados, m) == LISTA:
			ops.append(Operacoes.muda(dados, [LISTA, m], {"pai": gid}))
	var item := {"id": gid, "nome": nome if nome != "" else nome_novo(dados), "pai": pai, "membros": ms}
	ops.append(Operacoes.cria([LISTA], item))
	if pai != "":
		# o pai troca os membros pelo grupo novo, no lugar do primeiro deles
		var g := de(dados, pai)
		var nova: Array = []
		for m in g.get("membros", []):
			if m in ms:
				if not gid in nova:
					nova.append(gid)
			else:
				nova.append(m)
		ops.append(Operacoes.muda(dados, [LISTA, pai], {"membros": nova}))
	return {"ops": _limpo(ops), "nome": "Agrupar", "grupo": gid}


## Desfaz o grupo: os membros vão para o pai dele (ou ficam soltos); as peças não mudam.
static func desagrupar(dados: Dictionary, gid: String) -> Dictionary:
	var g := de(dados, gid)
	if g.is_empty():
		return VAZIO
	var pai := String(g.get("pai", ""))
	var ms: Array = g.get("membros", [])
	var ops: Array = []
	for m in ms:
		if lista_da_peca(dados, String(m)) == LISTA:
			ops.append(Operacoes.muda(dados, [LISTA, String(m)], {"pai": pai}))
	if pai != "" and not de(dados, pai).is_empty():
		var nova: Array = []
		for m in de(dados, pai).get("membros", []):
			if m == gid:
				nova += ms
			else:
				nova.append(m)
		ops.append(Operacoes.muda(dados, [LISTA, pai], {"membros": nova}))
	ops.append(Operacoes.apaga(dados, [LISTA], gid))
	return {"ops": _limpo(ops), "nome": "Desagrupar"}


## Põe o membro (peça ou grupo) dentro do grupo destino ("" = solto na raiz). Recusa ciclo.
static func por_em(dados: Dictionary, membro: String, destino: String) -> Dictionary:
	if lista_da_peca(dados, membro) == "":
		return VAZIO
	if destino != "" and (de(dados, destino).is_empty() or dentro_de(dados, destino, membro)):
		return VAZIO  # grupo dentro dele mesmo
	if pai_de(dados, membro) == destino:
		return VAZIO
	var ops := _garantir_lista(dados)
	ops += _tirar_dos_pais(dados, [membro], "")
	if destino != "":
		ops.append(Operacoes.muda(dados, [LISTA, destino], {"membros": de(dados, destino).get("membros", []) + [membro]}))
	if lista_da_peca(dados, membro) == LISTA:
		ops.append(Operacoes.muda(dados, [LISTA, membro], {"pai": destino}))
	return {"ops": _limpo(ops), "nome": "Mudar de grupo"}


## Muda nome, travado ou visivel do grupo.
static func mudar(dados: Dictionary, gid: String, campos: Dictionary) -> Dictionary:
	if de(dados, gid).is_empty():
		return VAZIO
	var novos := {}
	for k in ["nome", "travado", "visivel"]:
		if campos.has(k):
			novos[k] = campos[k]
	if novos.is_empty():
		return VAZIO
	return {"ops": _limpo([Operacoes.muda(dados, [LISTA, gid], novos)]), "nome": "Renomear grupo" if novos.has("nome") else "Mudar grupo"}


## Nome livre: "Grupo 1", "Grupo 2"...
static func nome_novo(dados: Dictionary, base := "Grupo") -> String:
	var usados := {}
	for g in lista(dados):
		usados[String(g.get("nome", ""))] = true
	var n := 1
	while usados.has("%s %d" % [base, n]):
		n += 1
	return "%s %d" % [base, n]


## Cada construção solta ganha um grupo com o nome dela (mapas de antes dos grupos). Ops sem passo.
static func grupo_por_casa(dados: Dictionary) -> Array:
	var ops := _garantir_lista(dados)
	var ids := EdicaoAndares._Ids.new(dados)
	for c in dados.get("construcoes", []):
		var cid := String(c.get("id", ""))
		if pai_de(dados, cid) != "":
			continue
		var nome := String(c.get("nome", ""))
		ops.append(Operacoes.cria([LISTA], {"id": ids.novo("g"), "nome": nome if nome != "" else "Casa", "pai": "", "membros": [cid]}))
	return ops


## Ops a mais para um lote qualquer manter os grupos em dia (o EditorCena chama antes de aplicar):
## construção nova que nenhum grupo recebe ganha um grupo com o nome dela (casa nova = grupo novo); peça
## apagada sai do grupo dela, e o grupo que fica vazio some junto. Calculado na receita de antes do lote.
static func acompanhar(dados: Dictionary, ops: Array) -> Array:
	var extra: Array = []
	var ja_em_grupo := {}  # ids que o próprio lote já põe num grupo
	var grupos_apagados := {}
	for op in ops:
		if op.get("lista", []) == [LISTA]:
			if op.op == "cria":
				for m in op.item.get("membros", []):
					ja_em_grupo[String(m)] = true
			elif op.op == "apaga":
				grupos_apagados[String(op.item.get("id", ""))] = true
		elif op.get("op") == "muda" and op.get("alvo", []).size() == 2 and op.alvo[0] == LISTA:
			for m in op.get("para", {}).get("membros", []):
				ja_em_grupo[String(m)] = true
	var ids: EdicaoAndares._Ids = null  # só quando nasce casa: varrer todos os ids custa ~40 ms na cidade
	var esvaziados := {}  # grupo -> membros que sobram
	for op in ops:
		var L: Array = op.get("lista", [])
		if L.size() != 1 or not String(L[0]) in LISTAS:
			continue
		var pid := String(op.get("item", {}).get("id", ""))
		if op.op == "cria" and L[0] == "construcoes" and not ja_em_grupo.has(pid) and pai_de(dados, pid) == "":
			if extra.is_empty() and not dados.has(LISTA):
				_garantir_lista(dados)
			if ids == null:
				ids = EdicaoAndares._Ids.new(dados)
			var nome := String(op.item.get("nome", ""))
			extra.append(Operacoes.cria([LISTA], {"id": ids.novo("g"), "nome": nome if nome != "" else "Casa", "pai": "", "membros": [pid]}))
		elif op.op == "apaga":
			var p := pai_de(dados, pid)
			if p == "" or grupos_apagados.has(p):
				continue
			var sobram: Array = esvaziados.get(p, de(dados, p).get("membros", []))
			esvaziados[p] = sobram.filter(func(x): return String(x) != pid)
	for p in esvaziados:
		if (esvaziados[p] as Array).is_empty():
			extra.append(Operacoes.apaga(dados, [LISTA], p))
		else:
			extra.append(Operacoes.muda(dados, [LISTA, p], {"membros": esvaziados[p]}))
	return _limpo(extra)


# ------------------------------------------------------------------ mover, girar, duplicar, apagar
## Move as peças (e as dos grupos citados) por delta (x, altura, z) e gira giro graus em volta do meio
## da caixa delas, como o giro das casas (Construcoes: positivo = horário visto de cima).
static func mover(dados: Dictionary, ids: Array, delta: Vector3, giro := 0.0, nome := "Mover") -> Dictionary:
	var pecas_ := _expandir(dados, ids)
	if pecas_.is_empty() or (delta.is_zero_approx() and absf(giro) < 1e-4):
		return VAZIO
	var r := caixa(dados, pecas_)
	var pivo := r.get_center() if r.position.x != INF else Vector2.ZERO
	var rot := Transform2D(-deg_to_rad(giro), Vector2.ZERO)
	var ops: Array = []
	for id in pecas_:
		var onde := lista_da_peca(dados, id)
		var item: Dictionary = Receita.resolver(dados, [onde, id])
		var pos: Array = item.get("pos", [0, 0, 0]).duplicate()
		while pos.size() < 3:
			pos.append(0)
		var p := pivo + rot * (Vector2(float(pos[0]), float(pos[2])) - pivo) + Vector2(delta.x, delta.z)
		var novos := {"pos": [snappedf(p.x, 0.001), snappedf(float(pos[1]) + delta.y, 0.001), snappedf(p.y, 0.001)]}
		if absf(giro) > 1e-4 and typeof(item.get("giro")) == TYPE_ARRAY:  # forma: giro [x, y, z]
			var g: Array = (item.giro as Array).duplicate()
			g[1] = snappedf(fposmod(float(g[1]) + giro, 360.0), 0.01)
			novos["giro"] = g
		elif absf(giro) > 1e-4 and (onde == "construcoes" or item.has("giro") or onde == "formas"):
			novos["giro"] = snappedf(fposmod(float(item.get("giro", 0.0)) + giro, 360.0), 0.01)
			if onde == "formas":
				novos["giro"] = [0, novos.giro, 0]
		ops.append(Operacoes.muda(dados, [onde, id], novos))
	return {"ops": _limpo(ops), "nome": nome}


## Cópia das peças e grupos (com tudo de dentro), deslocada por delta. Todos os ids de dentro ganham ids
## novos e as referências entre eles (parede -> nó, porta -> parede, escada -> andar) seguem a cópia.
## A cópia de um grupo fica no mesmo pai dele; a de uma peça solta, solta.
static func duplicar(dados: Dictionary, ids: Array, delta := Vector3(2, 0, 2)) -> Dictionary:
	var raizes: Array = []
	for id in ids:
		if lista_da_peca(dados, String(id)) != "" and not String(id) in raizes:
			raizes.append(String(id))
	if raizes.is_empty():
		return VAZIO
	# tudo o que vai ser copiado: as raízes e o que mora dentro dos grupos delas
	var copiar: Array = []
	for r in raizes:
		_junta_arvore(dados, r, copiar)
	var gerador := EdicaoAndares._Ids.new(dados)
	var troca := {}
	for id in copiar:
		var item: Dictionary = Receita.resolver(dados, [lista_da_peca(dados, id), id])
		for velho in Receita.ids(item).keys() + [id]:
			if not troca.has(velho):
				troca[velho] = gerador.novo(_prefixo(String(velho)))
	var ops := _garantir_lista(dados)
	var novos_raiz: Array = []
	for id in copiar:
		var onde := lista_da_peca(dados, id)
		var item: Dictionary = Receita.resolver(dados, [onde, id])
		var copia: Dictionary = _renomear(item.duplicate(true), troca)
		if onde == LISTA:
			if id in raizes:
				copia["pai"] = String(item.get("pai", ""))
				copia["nome"] = nome_novo(dados, String(item.get("nome", "Grupo")) + " cópia")
		elif onde == "construcoes" and copia.has("nome"):
			copia["nome"] = String(copia.nome) + " (cópia)"
		if onde != LISTA and copia.has("pos"):
			var p: Array = copia.pos
			copia["pos"] = [snappedf(float(p[0]) + delta.x, 0.001), snappedf(float(p[1]) + delta.y, 0.001), snappedf(float(p[2]) + delta.z, 0.001)]
		ops.append(Operacoes.cria([onde], copia))
		if id in raizes:
			novos_raiz.append(troca[id])
	# as cópias das raízes entram no mesmo pai das originais
	var por_pai := {}
	for i in raizes.size():
		var pai := pai_de(dados, raizes[i])
		if pai != "":
			if not por_pai.has(pai):
				por_pai[pai] = []
			por_pai[pai].append(troca[raizes[i]])
	for pai in por_pai:
		ops.append(Operacoes.muda(dados, [LISTA, pai], {"membros": de(dados, pai).get("membros", []) + por_pai[pai]}))
	return {"ops": _limpo(ops), "nome": "Duplicar", "novos": novos_raiz}


## Apaga grupos e peças. com_pecas false: só o (primeiro) grupo some e as peças dele vão para o pai dele.
static func apagar(dados: Dictionary, ids: Array, com_pecas := true) -> Dictionary:
	var ops: Array = []
	if not com_pecas:
		# um grupo por passo: o segundo leria a receita de antes do primeiro
		for id in ids:
			if lista_da_peca(dados, String(id)) == LISTA:
				var r := desagrupar(dados, String(id))
				return {"ops": r.ops, "nome": "Apagar grupo"}
		return VAZIO
	var tudo: Array = []
	for id in ids:
		if lista_da_peca(dados, String(id)) != "":
			_junta_arvore(dados, String(id), tudo)
	if tudo.is_empty():
		return VAZIO
	# quem guardava algo que some perde esses membros (grupos de fora da seleção)
	var tira := {}
	for id in tudo:
		tira[id] = true
	for g in lista(dados):
		if tira.has(String(g.id)):
			continue
		var ms: Array = g.get("membros", [])
		var nova := ms.filter(func(m): return not tira.has(String(m)))
		if nova.size() != ms.size():
			ops.append(Operacoes.muda(dados, [LISTA, String(g.id)], {"membros": nova}))
	for id in tudo:
		ops.append(Operacoes.apaga(dados, [lista_da_peca(dados, id)], id))
	return {"ops": _limpo(ops), "nome": "Apagar"}


# ------------------------------------------------------------------ ajudantes
static func _garantir_lista(dados: Dictionary) -> Array:
	# a lista "grupos" nasce vazia para os caminhos das operações existirem; criar a chave muda a raiz
	if not dados.has(LISTA):
		dados[LISTA] = []
	return []


## Tira os membros dos grupos onde estão (menos do grupo "fica"). Ops.
static func _tirar_dos_pais(dados: Dictionary, ms: Array, fica: String) -> Array:
	var ops: Array = []
	var por_pai := {}
	for m in ms:
		var p := pai_de(dados, m)
		if p != "" and p != fica:
			if not por_pai.has(p):
				por_pai[p] = []
			por_pai[p].append(m)
	for p in por_pai:
		var nova: Array = de(dados, p).get("membros", []).filter(func(x): return not x in por_pai[p])
		ops.append(Operacoes.muda(dados, [LISTA, p], {"membros": nova}))
	return ops


## O id e, se for grupo, tudo o que mora dentro (grupos antes das peças deles não importa: ids próprios).
static func _junta_arvore(dados: Dictionary, id: String, saida: Array) -> void:
	if id in saida:
		return
	var onde := lista_da_peca(dados, id)
	if onde == "":
		return
	saida.append(id)
	if onde == LISTA:
		for m in de(dados, id).get("membros", []):
			_junta_arvore(dados, String(m), saida)


## Troca todo texto que é um id velho pelo novo (campos e listas, em qualquer profundidade).
static func _renomear(v: Variant, troca: Dictionary) -> Variant:
	match typeof(v):
		TYPE_DICTIONARY:
			for k in v.keys():
				v[k] = _renomear(v[k], troca)
			return v
		TYPE_ARRAY:
			for i in v.size():
				v[i] = _renomear(v[i], troca)
			return v
		TYPE_STRING, TYPE_STRING_NAME:
			return troca.get(String(v), v)
	return v


## "tr12" -> "tr"; "a0" -> "a" (as letras do começo do id).
static func _prefixo(id: String) -> String:
	var i := 0
	while i < id.length() and not id[i].is_valid_int():
		i += 1
	return id.substr(0, i) if i > 0 else "x"


static func _limpo(ops: Array) -> Array:
	return ops.filter(func(o): return not o.is_empty())
