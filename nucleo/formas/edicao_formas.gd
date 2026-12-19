class_name EdicaoFormas
extends RefCounted
## Edição das formas modeladas (Etapa 8B): criar forma, pôr, mudar, ordenar, agrupar e apagar peças.
## Cada função devolve {ops, nome} para o Historico (nada muda na receita recebida). Ver Formas.

const VAZIO := {"ops": [], "nome": ""}


## Forma nova no lugar pos, com uma peça do tipo. opc: nome, peca (campos da peça).
static func criar(dados: Dictionary, tipo: String, pos: Vector3, opc := {}) -> Dictionary:
	var fid := Receita.novo_id(dados, "f")
	var pid := _id_livre(dados, "p", [fid])
	var f := {"id": fid, "nome": String(opc.get("nome", "Forma")), "pos": _vec(pos),
		"pecas": [Formas.peca_nova(pid, tipo, opc.get("peca", {}))]}
	var ops: Array = []
	if typeof(dados.get("formas")) != TYPE_ARRAY:
		ops.append(Operacoes.muda(dados, [], {"formas": []}))  # receita antiga sem a lista
	ops.append(Operacoes.cria(["formas"], f))
	return {"ops": ops, "nome": "Criar forma", "novos": [fid], "peca": pid}


## Peça nova na forma (no fim da lista, ou dentro do grupo "grupo"). opc: campos da peça (pos, op, tam...).
static func por_peca(dados: Dictionary, forma_id: String, tipo: String, opc := {}, grupo := "") -> Dictionary:
	var f := _forma(dados, forma_id)
	if f.is_empty() or Formas.contar(f.get("pecas", [])) >= Formas.MAX_PECAS:
		return VAZIO
	var lista := Formas.caminho(forma_id, [])
	if grupo != "":
		var g := Formas.achar(f.get("pecas", []), grupo)
		if g.is_empty():
			return VAZIO
		lista = Formas.caminho(forma_id, g)
	lista.append("pecas")
	var pid := _id_livre(dados, "p", [])
	var p := Formas.peca_nova(pid, tipo, opc)
	return {"ops": [Operacoes.cria(lista, p)], "nome": "Pôr peça", "novos": [pid]}


## Muda campos da peça (null tira o campo). junta: passos seguidos viram um (arrastar o gizmo).
static func mudar_peca(dados: Dictionary, forma_id: String, peca_id: String, campos: Dictionary, junta := "") -> Dictionary:
	var c := _caminho_peca(dados, forma_id, peca_id)
	if c.is_empty():
		return VAZIO
	var campos_limpos := {}
	for k in campos:
		campos_limpos[k] = _limpo(campos[k])
	return _r([Operacoes.muda(dados, c, campos_limpos)], "Mudar peça", junta)


## Muda campos da forma (pos, giro, escala, nome, barra).
static func mudar_forma(dados: Dictionary, forma_id: String, campos: Dictionary, junta := "") -> Dictionary:
	if _forma(dados, forma_id).is_empty():
		return VAZIO
	var campos_limpos := {}
	for k in campos:
		campos_limpos[k] = _limpo(campos[k])
	return _r([Operacoes.muda(dados, ["formas", forma_id], campos_limpos)], "Mudar forma", junta)


## Muda a peça de lugar na lista (a ordem decide a booleana). passo -1 sobe para antes, +1 desce.
static func mover_peca(dados: Dictionary, forma_id: String, peca_id: String, para: int) -> Dictionary:
	var c := _caminho_peca(dados, forma_id, peca_id)
	if c.is_empty():
		return VAZIO
	c.pop_back()
	return _r([Operacoes.move(dados, c, peca_id, para)], "Ordenar peça", "")


## Apaga peças (a forma some junto se ficar sem nenhuma).
static func apagar_pecas(dados: Dictionary, forma_id: String, ids: Array) -> Dictionary:
	var f := _forma(dados, forma_id)
	if f.is_empty():
		return VAZIO
	var ops: Array = []
	var restam := Formas.contar(f.get("pecas", []))
	for id in ids:
		var c := _caminho_peca(dados, forma_id, String(id))
		if c.is_empty():
			continue
		var p = Receita.resolver(dados, c)
		restam -= 1 + (Formas.contar(p.get("pecas", [])) if String(p.get("tipo", "")) == "grupo" else 0)
		var lista := c.duplicate()
		lista.pop_back()
		ops.append(Operacoes.apaga(dados, lista, String(id)))
	if ops.is_empty():
		return VAZIO
	if restam <= 0:
		return _r([Operacoes.apaga(dados, ["formas"], forma_id)], "Apagar forma", "")
	return _r(ops, "Apagar peça", "")


## Duplica peças (cópia logo depois de cada uma, deslocada por delta).
static func duplicar_pecas(dados: Dictionary, forma_id: String, ids: Array, delta := Vector3.ZERO) -> Dictionary:
	var ops: Array = []
	var novos: Array = []
	var usados := Receita.ids(dados)
	for id in ids:
		var c := _caminho_peca(dados, forma_id, String(id))
		if c.is_empty():
			continue
		var p: Dictionary = (Receita.resolver(dados, c) as Dictionary).duplicate(true)
		_novos_ids(p, usados)
		p.pos = _vec(Formas._v3(p.get("pos"), Vector3.ZERO) + delta)
		var lista := c.duplicate()
		lista.pop_back()
		var L: Array = Receita.resolver(dados, lista)
		ops.append(Operacoes.cria(lista, p, Receita.indice_do_id(L, String(id)) + 1 + novos.size()))
		novos.append(p.id)
	var r := _r(ops, "Duplicar peça", "")
	if not ops.is_empty():
		r["novos"] = novos
	return r


## Junta peças irmãs num grupo (no lugar da primeira). O grupo assa à parte (mexer dentro refaz só ele).
static func agrupar(dados: Dictionary, forma_id: String, ids: Array) -> Dictionary:
	var f := _forma(dados, forma_id)
	if f.is_empty() or ids.is_empty():
		return VAZIO
	var c0 := _caminho_peca(dados, forma_id, String(ids[0]))
	if c0.is_empty():
		return VAZIO
	var lista := c0.duplicate()
	lista.pop_back()
	var L: Array = Receita.resolver(dados, lista)
	var membros: Array = []
	var primeiro := L.size()
	for p in L:
		if String(p.get("id", "")) in ids.map(func(x): return String(x)):
			membros.append(p.duplicate(true))
			primeiro = mini(primeiro, Receita.indice_do_id(L, String(p.id)))
	if membros.size() != ids.size():
		return VAZIO  # só irmãs (mesma lista)
	var ops: Array = []
	for m in membros:
		ops.append(Operacoes.apaga(dados, lista, String(m.id)))
	var gid := _id_livre(dados, "p", [])
	var g := {"id": gid, "tipo": "grupo", "pecas": membros}
	if Formas.op(membros[0]) != "somar":
		g["op"] = Formas.op(membros[0])
		membros[0].erase("op")
	ops.append(Operacoes.cria(lista, g, primeiro))
	return {"ops": ops, "nome": "Agrupar peças", "novos": [gid]}


## Desfaz o grupo: as peças voltam para a lista de fora, no lugar dele.
static func desagrupar(dados: Dictionary, forma_id: String, grupo_id: String) -> Dictionary:
	var c := _caminho_peca(dados, forma_id, grupo_id)
	if c.is_empty():
		return VAZIO
	var g: Dictionary = Receita.resolver(dados, c)
	if String(g.get("tipo", "")) != "grupo":
		return VAZIO
	var lista := c.duplicate()
	lista.pop_back()
	var i := Receita.indice_do_id(Receita.resolver(dados, lista), grupo_id)
	var ops: Array = [Operacoes.apaga(dados, lista, grupo_id)]
	var membros: Array = g.get("pecas", [])
	for k in membros.size():
		var p: Dictionary = (membros[k] as Dictionary).duplicate(true)
		# a transformação do grupo passa para cada peça
		var xf := Formas.xf_da_peca(g) * Formas.xf_da_peca(p)
		_por_xf(p, xf)
		if k == 0 and Formas.op(g) != "somar":
			p["op"] = Formas.op(g)
		ops.append(Operacoes.cria(lista, p, i + k))
	return {"ops": ops, "nome": "Desagrupar peças", "novos": membros.map(func(p): return p.id)}


## Forma inteira (dados) ou {} se não há.
static func forma(dados: Dictionary, forma_id: String) -> Dictionary:
	return _forma(dados, forma_id)


# ------------------------------------------------------------------ apoio
static func _forma(dados: Dictionary, id: String) -> Dictionary:
	var f = Receita.resolver(dados, ["formas", id])
	return f if typeof(f) == TYPE_DICTIONARY else {}


static func _caminho_peca(dados: Dictionary, forma_id: String, peca_id: String) -> Array:
	var f := _forma(dados, forma_id)
	if f.is_empty():
		return []
	var ids := Formas.achar(f.get("pecas", []), peca_id)
	return Formas.caminho(forma_id, ids) if not ids.is_empty() else []


static func _id_livre(dados: Dictionary, prefixo: String, tambem: Array) -> String:
	var usados := Receita.ids(dados)
	var n := 1
	while usados.has("%s%d" % [prefixo, n]) or "%s%d" % [prefixo, n] in tambem:
		n += 1
	return "%s%d" % [prefixo, n]


static func _novos_ids(p: Dictionary, usados: Dictionary) -> void:
	var n := 1
	while usados.has("p%d" % n):
		n += 1
	p.id = "p%d" % n
	usados[p.id] = true
	for q in p.get("pecas", []):
		_novos_ids(q, usados)


## Põe pos/giro/escala da transformação na peça (campos padrão saem).
static func _por_xf(p: Dictionary, xf: Transform3D) -> void:
	var esc := xf.basis.get_scale()
	var giro := xf.basis.orthonormalized().get_euler() * (180.0 / PI)
	p["pos"] = _vec(xf.origin)
	p.erase("giro")
	p.erase("escala")
	if not giro.is_zero_approx():
		p["giro"] = _vec(giro)
	if not esc.is_equal_approx(Vector3.ONE):
		p["escala"] = _vec(esc)


static func _limpo(v: Variant) -> Variant:
	if typeof(v) == TYPE_VECTOR3:
		return _vec(v)
	if typeof(v) == TYPE_VECTOR2:
		return [snappedf(v.x, 0.001), snappedf(v.y, 0.001)]
	if typeof(v) == TYPE_FLOAT:
		return snappedf(v, 0.0001)
	return v


static func _vec(p: Vector3) -> Array:
	return [snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)]


static func _r(ops: Array, nome: String, junta: String) -> Dictionary:
	ops = ops.filter(func(o): return not o.is_empty())
	return {"ops": ops, "nome": nome, "junta": junta} if not ops.is_empty() else VAZIO
