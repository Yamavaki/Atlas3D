class_name Espalhar
extends RefCounted
## Pincel de espalhar (Etapa 8, A5): grama, flores, pedras e arbustos aos milhares, sem um objeto por item.
## A receita guarda "espalhados" por bloco de 32 m: {id: "e<bx>_<bz>", bloco: [bx, bz], assets: [ids],
## pontos: base64}. Cada ponto tem 8 bytes: x e z em cm dentro do bloco (u16), índice do asset na lista do
## bloco (u8), giro (u8, 256 = volta inteira), escala (u8: 0,25 + b/100) e tom (u8, reservado para variar a
## cor). A altura não é guardada: o ponto fica no chão (terreno) de onde estiver, e segue quando o relevo muda.
## 10 mil plantas = 80 KB antes do base64.
##
## Entrada: a receita, o centro e o raio do pincel e as opções. Saída: lotes de operações (Historico), um por
## toque. As contas são puras (sem árvore de nós): servem ao editor, aos testes e a outro núcleo.

const BLOCO := 32.0  ## m
const BYTES := 8
const MAX_ASSETS := 255
const CACHE_MAX := 512

## Opções padrão do pincel (o painel muda; quem chama passa só o que quer diferente).
const PADRAO := {
	"assets": [],  ## [{id, peso}] ou [id]
	"densidade": 1.5,  ## itens por m²
	"distancia": 0.35,  ## m: distância mínima entre dois itens
	"escala_min": 0.8,
	"escala_max": 1.2,
	"giro": true,  ## giro aleatório (sem: todos para o mesmo lado)
	"semente": 0,
}

static var _cache := {}  ## texto base64 -> PackedByteArray


static func bloco_de(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / BLOCO), floori(p.y / BLOCO))


static func id_do_bloco(k: Vector2i) -> String:
	return "e%d_%d" % [k.x, k.y]


static func bytes_de(item: Dictionary) -> PackedByteArray:
	var s := String(item.get("pontos", ""))
	if s == "":
		return PackedByteArray()
	if _cache.has(s):
		return _cache[s]
	if _cache.size() >= CACHE_MAX:
		_cache.clear()
	var b := Marshalls.base64_to_raw(s)
	b.resize(b.size() - b.size() % BYTES)
	_cache[s] = b
	return b


## Os itens de um bloco da receita, já em metros do mundo: [{pos: Vector2, asset, giro (graus), escala, tom}].
static func itens(item: Dictionary) -> Array:
	var b := bytes_de(item)
	var k := _chave(item)
	var origem := Vector2(k) * BLOCO
	var assets: Array = item.get("assets", [])
	var saida: Array = []
	for i in range(0, b.size(), BYTES):
		var a := b[i + 4]
		saida.append({"pos": origem + Vector2(b.decode_u16(i), b.decode_u16(i + 2)) * 0.01,
			"asset": String(assets[a]) if a < assets.size() else "", "giro": b[i + 5] * 360.0 / 256.0,
			"escala": 0.25 + b[i + 6] * 0.01, "tom": b[i + 7]})
	return saida


## Quantos itens há na receita (para o painel e as medidas).
static func contar(dados: Dictionary) -> int:
	var n := 0
	for e in dados.get("espalhados", []):
		n += floori(bytes_de(e).size() / float(BYTES))
	return n


# ------------------------------------------------------------------ pincel
## Espalha no círculo até a densidade pedida (o que já há conta: passar de novo não amontoa).
## evitar(p: Vector2) -> bool tira lugares (dentro de casa, na água). Devolve {ops, nome} ou {}.
static func pincel(dados: Dictionary, centro: Vector2, raio: float, opc := {}, evitar := Callable()) -> Dictionary:
	var o := PADRAO.duplicate()
	o.merge(opc, true)
	var pesos := _pesos(o.assets)
	if pesos.is_empty() or raio <= 0.0:
		return {}
	var dist := maxf(0.05, float(o.distancia))
	var blocos := _blocos_do_circulo(dados, centro, raio)
	# o que já há perto (distância mínima vale também contra os itens de antes)
	var perto := {}  ## célula (dist) -> [Vector2]
	var dentro := 0
	for k in blocos:
		var origem := Vector2(k) * BLOCO
		var b: PackedByteArray = blocos[k].bytes
		for i in range(0, b.size(), BYTES):
			var p := origem + Vector2(b.decode_u16(i), b.decode_u16(i + 2)) * 0.01
			if p.distance_squared_to(centro) <= (raio + dist) * (raio + dist):
				_guardar(perto, p, dist)
				if p.distance_squared_to(centro) <= raio * raio:
					dentro += 1
	var alvo := int(round(PI * raio * raio * float(o.densidade))) - dentro
	if alvo <= 0:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(o.semente), snappedf(centro.x, 0.01), snappedf(centro.y, 0.01), dentro])
	var postos := 0
	for _t in alvo * 8:
		if postos >= alvo:
			break
		var p := centro + Vector2.from_angle(rng.randf() * TAU) * raio * sqrt(rng.randf())
		if _tem_perto(perto, p, dist) or (evitar.is_valid() and evitar.call(p)):
			continue
		var k := bloco_de(p)
		if not blocos.has(k):
			blocos[k] = _bloco_novo(k)
		var bl: Dictionary = blocos[k]
		var asset := _sortear(pesos, rng)
		var ia: int = bl.assets.find(asset)
		if ia < 0:
			if bl.assets.size() >= MAX_ASSETS:
				continue
			ia = bl.assets.size()
			bl.assets.append(asset)
		var local := (p - Vector2(k) * BLOCO) * 100.0
		var rec := PackedByteArray()
		rec.resize(BYTES)
		rec.encode_u16(0, clampi(roundi(local.x), 0, 65535))
		rec.encode_u16(2, clampi(roundi(local.y), 0, 65535))
		rec[4] = ia
		rec[5] = rng.randi_range(0, 255) if bool(o.giro) else 0
		rec[6] = clampi(roundi((rng.randf_range(float(o.escala_min), float(o.escala_max)) - 0.25) * 100.0), 0, 255)
		rec[7] = rng.randi_range(0, 255)
		bl.bytes.append_array(rec)
		bl["mudou"] = true
		_guardar(perto, p, dist)
		postos += 1
	if postos == 0:
		return {}
	return {"ops": _ops(dados, blocos), "nome": "Espalhar"}


## Tira os itens do círculo (só dos assets da lista, se houver). Devolve {ops, nome} ou {}.
static func apagar(dados: Dictionary, centro: Vector2, raio: float, so_assets := []) -> Dictionary:
	var blocos := _blocos_do_circulo(dados, centro, raio)
	var tirou := false
	for k in blocos:
		var bl: Dictionary = blocos[k]
		var origem := Vector2(k) * BLOCO
		var b: PackedByteArray = bl.bytes
		var novo := PackedByteArray()
		for i in range(0, b.size(), BYTES):
			var p := origem + Vector2(b.decode_u16(i), b.decode_u16(i + 2)) * 0.01
			var a := b[i + 4]
			var asset := String(bl.assets[a]) if a < bl.assets.size() else ""
			if p.distance_squared_to(centro) <= raio * raio and (so_assets.is_empty() or asset in so_assets):
				continue
			novo.append_array(b.slice(i, i + BYTES))
		if novo.size() != b.size():
			bl.bytes = novo
			bl["mudou"] = true
			tirou = true
	if not tirou:
		return {}
	return {"ops": _ops(dados, blocos), "nome": "Apagar espalhados"}


# ------------------------------------------------------------------ partes
static func _chave(item: Dictionary) -> Vector2i:
	var b: Array = item.get("bloco", [0, 0])
	return Vector2i(int(b[0]), int(b[1])) if b.size() >= 2 else Vector2i.ZERO


static func _bloco_novo(k: Vector2i) -> Dictionary:
	return {"id": id_do_bloco(k), "assets": [], "bytes": PackedByteArray(), "novo": true}


## Os blocos da receita que o círculo toca: chave -> {id, assets (cópia), bytes (cópia)}.
static func _blocos_do_circulo(dados: Dictionary, centro: Vector2, raio: float) -> Dictionary:
	var a := bloco_de(centro - Vector2(raio, raio))
	var z := bloco_de(centro + Vector2(raio, raio))
	var saida := {}
	for e in dados.get("espalhados", []):
		var k := _chave(e)
		if k.x < a.x or k.x > z.x or k.y < a.y or k.y > z.y:
			continue
		saida[k] = {"id": String(e.get("id", id_do_bloco(k))), "assets": (e.get("assets", []) as Array).duplicate(),
			"bytes": bytes_de(e).duplicate()}
	return saida


static func _ops(dados: Dictionary, blocos: Dictionary) -> Array:
	var ops: Array = []
	if typeof(dados.get("espalhados")) != TYPE_ARRAY:
		ops.append(Operacoes.muda(dados, [], {"espalhados": []}))
	for k in blocos:
		var bl: Dictionary = blocos[k]
		if not bl.get("mudou", false):
			continue
		_limpar_assets(bl)
		var texto := Marshalls.raw_to_base64(bl.bytes) if not bl.bytes.is_empty() else ""
		if bl.get("novo", false):
			if not bl.bytes.is_empty():
				ops.append(Operacoes.cria(["espalhados"], {"id": bl.id, "bloco": [k.x, k.y], "assets": bl.assets, "pontos": texto}))
		elif bl.bytes.is_empty():
			ops.append(Operacoes.apaga(dados, ["espalhados"], bl.id))
		else:
			ops.append(Operacoes.muda(dados, ["espalhados", bl.id], {"assets": bl.assets, "pontos": texto}))
	return ops.filter(func(x): return not x.is_empty())


## Tira da lista do bloco os assets que nenhum ponto usa mais (e renumera os pontos).
static func _limpar_assets(bl: Dictionary) -> void:
	var b: PackedByteArray = bl.bytes
	var usados := {}
	for i in range(0, b.size(), BYTES):
		usados[b[i + 4]] = true
	if usados.size() == bl.assets.size():
		return
	var novo_de := {}
	var assets: Array = []
	for i in bl.assets.size():
		if usados.has(i):
			novo_de[i] = assets.size()
			assets.append(bl.assets[i])
	for i in range(0, b.size(), BYTES):
		b[i + 4] = novo_de[b[i + 4]]
	bl.assets = assets
	bl.bytes = b


static func _pesos(lista: Array) -> Array:
	var saida: Array = []
	var soma := 0.0
	for a in lista:
		var id := String(a.get("id", "")) if typeof(a) == TYPE_DICTIONARY else String(a)
		var peso := float(a.get("peso", 1.0)) if typeof(a) == TYPE_DICTIONARY else 1.0
		if id == "" or peso <= 0.0:
			continue
		soma += peso
		saida.append([id, soma])
	return saida


static func _sortear(pesos: Array, rng: RandomNumberGenerator) -> String:
	var x := rng.randf() * float(pesos[-1][1])
	for p in pesos:
		if x <= float(p[1]):
			return String(p[0])
	return String(pesos[-1][0])


static func _guardar(perto: Dictionary, p: Vector2, dist: float) -> void:
	var c := Vector2i(floori(p.x / dist), floori(p.y / dist))
	if not perto.has(c):
		perto[c] = []
	perto[c].append(p)


static func _tem_perto(perto: Dictionary, p: Vector2, dist: float) -> bool:
	var c := Vector2i(floori(p.x / dist), floori(p.y / dist))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for q: Vector2 in perto.get(c + Vector2i(dx, dz), []):
				if q.distance_squared_to(p) < dist * dist:
					return true
	return false
