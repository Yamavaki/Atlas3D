class_name EdicaoObjetos
extends RefCounted
## Edição dos objetos da receita (móveis, barris, pedras): colocar, mover, girar, escalar, colorir por parte,
## mudar a hitbox, duplicar e apagar. Cada função devolve {ops, nome} para o Historico (nada é mudado na
## receita recebida). Mover, girar em grupo, duplicar e apagar usam os de Grupos (valem para grupos também).
##
## Objeto na receita:
##   {id, asset, pos: [x, y, z], giro (graus, em volta de y), escala (número ou [x, y, z]),
##    cores: {"0": "#rrggbb"} (parte -> cor; ausente = cor do modelo), hitbox: {tipo, tapa_visao}}

const VAZIO := {"ops": [], "nome": ""}
const ESCALA_MIN := 0.05
const ESCALA_MAX := 20.0


## Objeto novo. opc: giro, escala, cores, hitbox (só o que for diferente do padrão vai para a receita).
static func colocar(dados: Dictionary, asset: String, pos: Vector3, opc := {}) -> Dictionary:
	if asset == "":
		return VAZIO
	var o := {"id": Receita.novo_id(dados, "o"), "asset": asset, "pos": _vec(pos)}
	var giro := fposmod(float(opc.get("giro", 0.0)), 360.0)
	if absf(giro) > 1e-4:
		o["giro"] = snappedf(giro, 0.01)
	var esc = opc.get("escala", 1.0)
	if not _escala_um(esc):
		o["escala"] = _escala_limpa(esc)
	for k in ["cores", "hitbox"]:
		if typeof(opc.get(k)) == TYPE_DICTIONARY and not opc[k].is_empty():
			o[k] = opc[k].duplicate(true)
	if opc.get("curvo", false):
		o["curvo"] = true  # modular: canto vira curva
	return {"ops": [Operacoes.cria(["objetos"], o)], "nome": "Colocar objeto", "novos": [o.id]}


## Põe os objetos no lugar (posição absoluta de cada um: id -> Vector3).
static func por_em(dados: Dictionary, lugares: Dictionary, junta := "") -> Dictionary:
	var ops: Array = []
	for id in lugares:
		if _objeto(dados, String(id)).is_empty():
			continue
		ops.append(Operacoes.muda(dados, ["objetos", String(id)], {"pos": _vec(lugares[id])}))
	return _r(ops, "Mover objeto", junta)


## Gira cada objeto no próprio lugar (graus somados ao giro de cada um).
static func girar(dados: Dictionary, ids: Array, graus: float, junta := "") -> Dictionary:
	var ops: Array = []
	for id in ids:
		var o := _objeto(dados, String(id))
		if o.is_empty():
			continue
		var g := snappedf(fposmod(float(o.get("giro", 0.0)) + graus, 360.0), 0.01)
		ops.append(Operacoes.muda(dados, ["objetos", String(id)], {"giro": _giro_valor(g)}))
	return _r(ops, "Girar objeto", junta)


## Giro exato (graus) em todos.
static func por_giro(dados: Dictionary, ids: Array, graus: float, junta := "") -> Dictionary:
	var ops: Array = []
	var g := snappedf(fposmod(graus, 360.0), 0.01)
	for id in ids:
		if not _objeto(dados, String(id)).is_empty():
			ops.append(Operacoes.muda(dados, ["objetos", String(id)], {"giro": _giro_valor(g)}))
	return _r(ops, "Girar objeto", junta)


## Escala: fator multiplica a de cada um (Vector3 ou número).
static func escalar(dados: Dictionary, ids: Array, fator: Variant, junta := "") -> Dictionary:
	var f := Vector3.ONE * float(fator) if typeof(fator) in [TYPE_FLOAT, TYPE_INT] else (fator as Vector3)
	var ops: Array = []
	for id in ids:
		var o := _objeto(dados, String(id))
		if o.is_empty():
			continue
		ops.append(Operacoes.muda(dados, ["objetos", String(id)], {"escala": _escala_valor(Catalogo.escala_de(o) * f)}))
	return _r(ops, "Escalar objeto", junta)


## Escala exata (número ou Vector3) em todos.
static func por_escala(dados: Dictionary, ids: Array, escala: Variant, junta := "") -> Dictionary:
	var e := Vector3.ONE * float(escala) if typeof(escala) in [TYPE_FLOAT, TYPE_INT] else (escala as Vector3)
	var ops: Array = []
	for id in ids:
		if not _objeto(dados, String(id)).is_empty():
			ops.append(Operacoes.muda(dados, ["objetos", String(id)], {"escala": _escala_valor(e)}))
	return _r(ops, "Escalar objeto", junta)


## Cor da parte (0..3) em todos; cor "" volta à cor do modelo.
static func colorir(dados: Dictionary, ids: Array, parte: int, cor: String, junta := "") -> Dictionary:
	if parte < 0 or parte >= Catalogo.MAX_PARTES:
		return VAZIO
	var ops: Array = []
	for id in ids:
		var o := _objeto(dados, String(id))
		if o.is_empty():
			continue
		var cores: Dictionary = o.get("cores", {}).duplicate() if typeof(o.get("cores")) == TYPE_DICTIONARY else {}
		if cor == "":
			cores.erase(str(parte))
		else:
			cores[str(parte)] = cor
		ops.append(Operacoes.muda(dados, ["objetos", String(id)], {"cores": _ou_nada(cores)}))
	return _r(ops, "Cor do objeto", junta)


## Hitbox (campos: tipo auto|barra|sobe|passa, tapa_visao). "auto" sem tapa_visao tira o campo.
static func mudar_hitbox(dados: Dictionary, ids: Array, campos: Dictionary) -> Dictionary:
	var ops: Array = []
	for id in ids:
		var o := _objeto(dados, String(id))
		if o.is_empty():
			continue
		var h: Dictionary = o.get("hitbox", {}).duplicate() if typeof(o.get("hitbox")) == TYPE_DICTIONARY else {}
		for k in campos:
			h[k] = campos[k]
		var e := Catalogo.padrao().de(Catalogo.asset_de(o))
		if String(h.get("tipo", "auto")) == "auto":
			h.erase("tipo")
		if h.has("tapa_visao") and bool(h.tapa_visao) == bool(e.hitbox.get("tapa_visao", false)):
			h.erase("tapa_visao")  # igual ao do catálogo
		if h.get("topo") == null or float(h.get("topo", 0.0)) < 0.0:
			h.erase("topo")  # topo negativo ou nulo: volta ao do catálogo
		ops.append(Operacoes.muda(dados, ["objetos", String(id)], {"hitbox": _ou_nada(h)}))
	return _r(ops, "Hitbox do objeto", "")


## Modular: canto vira curva (true) ou volta a canto.
static func curvar(dados: Dictionary, ids: Array, curvo: bool) -> Dictionary:
	var ops: Array = []
	for id in ids:
		if not _objeto(dados, String(id)).is_empty():
			ops.append(Operacoes.muda(dados, ["objetos", String(id)], {"curvo": true} if curvo else {"curvo": null}))
	return _r(ops, "Cantos curvos" if curvo else "Cantos retos", "")


## Troca o asset (mantém lugar, giro e escala; as cores das partes que não existem mais saem).
static func trocar_asset(dados: Dictionary, ids: Array, asset: String) -> Dictionary:
	var ops: Array = []
	for id in ids:
		if not _objeto(dados, String(id)).is_empty():
			ops.append(Operacoes.muda(dados, ["objetos", String(id)], {"asset": asset, "modelo": null, "cores": null}))
	return _r(ops, "Trocar objeto", "")


static func mover(dados: Dictionary, ids: Array, delta: Vector3, junta := "") -> Dictionary:
	var r := Grupos.mover(dados, ids, delta, 0.0, "Mover objeto")
	r["junta"] = junta
	return r


static func duplicar(dados: Dictionary, ids: Array, delta: Vector3) -> Dictionary:
	return Grupos.duplicar(dados, ids, delta)


static func apagar(dados: Dictionary, ids: Array) -> Dictionary:
	var r := Grupos.apagar(dados, ids)
	if not r.get("ops", []).is_empty():
		r["nome"] = "Apagar objeto" if ids.size() == 1 else "Apagar objetos"
	return r


## Objetos (ids) que existem na receita.
static func existentes(dados: Dictionary, ids: Array) -> Array:
	return ids.filter(func(i): return not _objeto(dados, String(i)).is_empty())


static func _objeto(dados: Dictionary, id: String) -> Dictionary:
	var o = Receita.resolver(dados, ["objetos", id])
	return o if typeof(o) == TYPE_DICTIONARY else {}


static func _r(ops: Array, nome: String, junta: String) -> Dictionary:
	ops = ops.filter(func(o): return not o.is_empty())
	return {"ops": ops, "nome": nome, "junta": junta} if not ops.is_empty() else VAZIO


## Dicionário vazio tira o campo (null no Operacoes.muda).
static func _ou_nada(d: Dictionary) -> Variant:
	if d.is_empty():
		return null
	return d


## Giro guardado: 0 (ou 360) tira o campo.
static func _giro_valor(g: float) -> Variant:
	if g < 1e-4 or g > 360.0 - 1e-4:
		return null
	return g


static func _vec(p: Vector3) -> Array:
	return [snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)]


static func _escala_um(e: Variant) -> bool:
	if typeof(e) == TYPE_VECTOR3:
		return (e as Vector3).is_equal_approx(Vector3.ONE)
	return typeof(e) in [TYPE_FLOAT, TYPE_INT] and is_equal_approx(float(e), 1.0)


static func _escala_limpa(e: Variant) -> Variant:
	if typeof(e) == TYPE_VECTOR3:
		return _escala_valor(e)
	return _escala_valor(Vector3.ONE * float(e))


## Escala guardada: número se os 3 eixos são iguais, senão [x, y, z]; 1 = campo fora (null).
static func _escala_valor(v: Vector3) -> Variant:
	v = v.clamp(Vector3.ONE * ESCALA_MIN, Vector3.ONE * ESCALA_MAX)
	v = Vector3(snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001))
	if is_equal_approx(v.x, v.y) and is_equal_approx(v.y, v.z):
		if is_equal_approx(v.x, 1.0):
			return null
		return v.x
	return [v.x, v.y, v.z]
