class_name Detalhes
extends RefCounted
## Pincel de detalhes (Etapa 8B, B8): milhares de decals (musgo, rachaduras, folhas, fuligem) em paredes,
## telhados, chão e formas, sem um item da receita por decal. Como o Espalhar: "detalhes" por bloco de 32 m,
## {id: "dt<bx>_<bz>", bloco: [bx, bz], camadas: ["construção/Andar_n"...], pontos: base64}. Cada decal tem
## 12 bytes: x e z em cm dentro do bloco (u16), y em cm (i16), normal (octaedro, 2 × u8), quadro do atlas (u8),
## giro (u8, 256 = volta), tamanho (u8: 0,1 + b × 0,02 m) e camada (u8: 0 = nenhuma, k = camadas[k - 1]).
## 5 mil decals = 60 KB antes do base64.
##
## Entrada: a receita e os pontos da superfície que o pincel achou (quem tem a cena acha: RaioSuperficie).
## Saída: lotes de operações (Historico), um por toque. Contas puras, em qualquer thread.

const BLOCO := 32.0
const BYTES := 12
const CACHE_MAX := 512
const PADRAO := {
	"imagens": ["musgo"],  ## ids de Decals.IMAGENS
	"distancia": 0.3,  ## m entre dois decals
	"tamanho_min": 0.3,
	"tamanho_max": 0.8,
	"semente": 0,
}

static var _cache := {}


static func bloco_de(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / BLOCO), floori(p.z / BLOCO))


static func id_do_bloco(k: Vector2i) -> String:
	return "dt%d_%d" % [k.x, k.y]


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


## Os decals de um bloco: [{pos: Vector3, normal: Vector3, quadro: int, giro (graus), tamanho (m), camada: String}].
static func itens(item: Dictionary) -> Array:
	var b := bytes_de(item)
	var k := _chave(item)
	var camadas: Array = item.get("camadas", [])
	var saida: Array = []
	for i in range(0, b.size(), BYTES):
		saida.append(_ler(b, i, k, camadas))
	return saida


static func contar(dados: Dictionary) -> int:
	var n := 0
	for e in dados.get("detalhes", []):
		n += floori(bytes_de(e).size() / float(BYTES))
	return n


## Põe decals nos pontos achados (pos, normal, camada), pulando os que ficam perto de outro (os de antes
## contam). Devolve {ops, nome, postos} ou {} se nada entrou.
static func pincel(dados: Dictionary, pontos: Array, opc := {}) -> Dictionary:
	var o := PADRAO.duplicate()
	o.merge(opc, true)
	var imagens: Array = o.imagens
	if imagens.is_empty() or pontos.is_empty():
		return {}
	var dist := maxf(0.03, float(o.distancia))
	var caixa := AABB((pontos[0] as Dictionary).pos, Vector3.ZERO)
	for p: Dictionary in pontos:
		caixa = caixa.expand(p.pos)
	var blocos := _blocos_da_caixa(dados, caixa.grow(dist))
	var perto := {}
	for k in blocos:
		var b: PackedByteArray = blocos[k].bytes
		for i in range(0, b.size(), BYTES):
			var q := _pos(b, i, k)
			if caixa.grow(dist).has_point(q):
				_guardar(perto, q, dist)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(o.semente), pontos.size(), snappedf(caixa.position.x, 0.01), snappedf(caixa.position.z, 0.01)])
	var postos := 0
	for p: Dictionary in pontos:
		var pos: Vector3 = p.pos
		if _tem_perto(perto, pos, dist):
			continue
		var k := bloco_de(pos)
		if not blocos.has(k):
			blocos[k] = {"id": id_do_bloco(k), "camadas": [], "bytes": PackedByteArray(), "novo": true}
		var bl: Dictionary = blocos[k]
		var ic := 0
		var camada := String(p.get("camada", ""))
		if camada != "":
			ic = (bl.camadas as Array).find(camada) + 1
			if ic == 0:
				if bl.camadas.size() >= 255:
					continue
				bl.camadas.append(camada)
				ic = bl.camadas.size()
		var tam := rng.randf_range(float(o.tamanho_min), maxf(float(o.tamanho_min), float(o.tamanho_max)))
		var img: String = imagens[rng.randi() % imagens.size()]
		bl.bytes.append_array(_gravar(pos, p.normal, Decals.indice(img), rng.randi_range(0, 255), tam, ic, k))
		bl["mudou"] = true
		_guardar(perto, pos, dist)
		postos += 1
	if postos == 0:
		return {}
	return {"ops": _ops(dados, blocos), "nome": "Pincel de detalhes", "postos": postos}


## Tira os decals a até raio do centro (3D). Devolve {ops, nome} ou {}.
static func apagar(dados: Dictionary, centro: Vector3, raio: float) -> Dictionary:
	var blocos := _blocos_da_caixa(dados, AABB(centro, Vector3.ZERO).grow(raio))
	var tirou := false
	for k in blocos:
		var bl: Dictionary = blocos[k]
		var b: PackedByteArray = bl.bytes
		var novo := PackedByteArray()
		for i in range(0, b.size(), BYTES):
			if _pos(b, i, k).distance_squared_to(centro) <= raio * raio:
				continue
			novo.append_array(b.slice(i, i + BYTES))
		if novo.size() != b.size():
			bl.bytes = novo
			bl["mudou"] = true
			tirou = true
	if not tirou:
		return {}
	return {"ops": _ops(dados, blocos), "nome": "Apagar detalhes"}


# ------------------------------------------------------------------ bytes
static func _gravar(pos: Vector3, n: Vector3, quadro: int, giro: int, tam: float, camada: int, k: Vector2i) -> PackedByteArray:
	var r := PackedByteArray()
	r.resize(BYTES)
	var local := (Vector2(pos.x, pos.z) - Vector2(k) * BLOCO) * 100.0
	r.encode_u16(0, clampi(roundi(local.x), 0, 65535))
	r.encode_u16(2, clampi(roundi(local.y), 0, 65535))
	r.encode_s16(4, clampi(roundi(pos.y * 100.0), -32768, 32767))
	var oc := _octa(n)
	r[6] = clampi(roundi((oc.x * 0.5 + 0.5) * 255.0), 0, 255)
	r[7] = clampi(roundi((oc.y * 0.5 + 0.5) * 255.0), 0, 255)
	r[8] = clampi(quadro, 0, 255)
	r[9] = giro
	r[10] = clampi(roundi((tam - 0.1) / 0.02), 0, 255)
	r[11] = camada
	return r


static func _pos(b: PackedByteArray, i: int, k: Vector2i) -> Vector3:
	var x := k.x * BLOCO + b.decode_u16(i) * 0.01
	var z := k.y * BLOCO + b.decode_u16(i + 2) * 0.01
	return Vector3(x, b.decode_s16(i + 4) * 0.01, z)


static func _ler(b: PackedByteArray, i: int, k: Vector2i, camadas: Array) -> Dictionary:
	var c := b[i + 11]
	return {"pos": _pos(b, i, k), "normal": _de_octa(Vector2(b[i + 6] / 255.0 * 2.0 - 1.0, b[i + 7] / 255.0 * 2.0 - 1.0)),
		"quadro": b[i + 8], "giro": b[i + 9] * 360.0 / 256.0, "tamanho": 0.1 + b[i + 10] * 0.02,
		"camada": String(camadas[c - 1]) if c > 0 and c <= camadas.size() else ""}


## Normal em 2 números (octaedro): erro de ~1° com 8 bits cada.
static func _octa(n: Vector3) -> Vector2:
	var v := n / maxf(1e-6, absf(n.x) + absf(n.y) + absf(n.z))
	var p := Vector2(v.x, v.z)
	if v.y < 0.0:
		p = Vector2((1.0 - absf(v.z)) * signf(v.x), (1.0 - absf(v.x)) * signf(v.z))
		if v.x == 0.0:
			p.x = 1.0 - absf(v.z)
		if v.z == 0.0:
			p.y = 1.0 - absf(v.x)
	return p


static func _de_octa(e: Vector2) -> Vector3:
	var v := Vector3(e.x, 1.0 - absf(e.x) - absf(e.y), e.y)
	if v.y < 0.0:
		var x := v.x
		v.x = (1.0 - absf(v.z)) * (1.0 if x >= 0.0 else -1.0)
		v.z = (1.0 - absf(x)) * (1.0 if v.z >= 0.0 else -1.0)
	return v.normalized()


# ------------------------------------------------------------------ partes
static func _chave(item: Dictionary) -> Vector2i:
	var b: Array = item.get("bloco", [0, 0])
	return Vector2i(int(b[0]), int(b[1])) if b.size() >= 2 else Vector2i.ZERO


static func _blocos_da_caixa(dados: Dictionary, cx: AABB) -> Dictionary:
	var a := bloco_de(cx.position)
	var z := bloco_de(cx.end)
	var saida := {}
	for e in dados.get("detalhes", []):
		var k := _chave(e)
		if k.x < a.x or k.x > z.x or k.y < a.y or k.y > z.y:
			continue
		saida[k] = {"id": String(e.get("id", id_do_bloco(k))), "camadas": (e.get("camadas", []) as Array).duplicate(),
			"bytes": bytes_de(e).duplicate()}
	return saida


static func _ops(dados: Dictionary, blocos: Dictionary) -> Array:
	var ops: Array = []
	if typeof(dados.get("detalhes")) != TYPE_ARRAY:
		ops.append(Operacoes.muda(dados, [], {"detalhes": []}))
	for k: Vector2i in blocos:
		var bl: Dictionary = blocos[k]
		if not bl.get("mudou", false):
			continue
		var texto := Marshalls.raw_to_base64(bl.bytes) if not bl.bytes.is_empty() else ""
		if bl.get("novo", false):
			if not bl.bytes.is_empty():
				ops.append(Operacoes.cria(["detalhes"], {"id": bl.id, "bloco": [k.x, k.y], "camadas": bl.camadas, "pontos": texto}))
		elif bl.bytes.is_empty():
			ops.append(Operacoes.apaga(dados, ["detalhes"], bl.id))
		else:
			ops.append(Operacoes.muda(dados, ["detalhes", bl.id], {"camadas": bl.camadas, "pontos": texto}))
	return ops.filter(func(x): return not x.is_empty())


static func _guardar(perto: Dictionary, p: Vector3, dist: float) -> void:
	var c := Vector3i(floori(p.x / dist), floori(p.y / dist), floori(p.z / dist))
	if not perto.has(c):
		perto[c] = []
	perto[c].append(p)


static func _tem_perto(perto: Dictionary, p: Vector3, dist: float) -> bool:
	var c := Vector3i(floori(p.x / dist), floori(p.y / dist), floori(p.z / dist))
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			for dz in range(-1, 2):
				for q: Vector3 in perto.get(c + Vector3i(dx, dy, dz), []):
					if q.distance_squared_to(p) < dist * dist:
						return true
	return false
