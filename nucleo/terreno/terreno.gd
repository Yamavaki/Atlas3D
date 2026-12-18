class_name Terreno
extends RefCounted
## O chão do mapa: alturas contínuas num ponto a cada lado_m (mundo, sem giro), pintura de materiais e água.
## Entrada: a receita ("terreno", opcional). Saída: altura/inclinação num ponto e, nas edições, {ops, nome}
## para o Histórico (dados puros, nada é mudado na receita recebida).
##
## Receita:
##   "terreno": {lado_m, camadas: [{id, nome, material, cor, cor2, visivel}], blocos: [{id: "bI_J", alturas,
##               pintura: {id da camada: máscara}}],
##               aguas: [{id, tipo: "lago"|"rio", nivel_m, contorno: [[x, z]...] | linha: [[x, z]...], largura_m,
##                        niveis: [m por ponto da linha] (rio que desce; sem = nivel_m em tudo)}],
##               furos: [{id, contorno, caverna}] (onde o terreno não aparece nem se anda: boca de caverna)}
##   Bloco = BLOCO × BLOCO pontos (o ponto (i, j) fica em (i, j) * lado_m e é do bloco (floor(i/B), floor(j/B))).
##   alturas: base64 de int16 em cm (BLOCO² valores, linha a linha). Pintura em camadas, como no Photoshop:
##   a primeira camada cobre tudo (fundo); cada camada de cima tem uma máscara por bloco (base64, 1 byte
##   por ponto, 0..255) e cobre as de baixo onde a máscara está pintada. Cada camada tem material e cor
##   (cor2 = segunda cor das texturas que têm duas). Máximo MAX_CAMADAS (máscaras na cor e no UV2 dos vértices).
##   Bloco que não existe: plano na altura 0, só com o fundo.
## Mapa sem "terreno" = plano na altura 0.

const BLOCO := 16
const N := BLOCO * BLOCO
const MAX_CAMADAS := 7  ## fundo + 6 máscaras (cor do vértice + UV2 na malha)
const CAMADAS_PADRAO := [
	{"id": "cm1", "nome": "Grama", "material": "grama"},
	{"id": "cm2", "nome": "Terra", "material": "terra"},
	{"id": "cm3", "nome": "Pedra", "material": "pedra"},
]
const MAX_CM := 32000  ## ±320 m

var lado := 1.0
var camadas: Array = CAMADAS_PADRAO.duplicate(true)
var aguas: Array = []
var _aguas_lidas: Array = []  ## cache do agua_em (_aguas)
const BALDE_RIO := 8.0  ## m: lado da casa do índice dos trechos do rio (agua_em)
var area_m: Array = []  ## [x0, z0, x1, z1] da receita (vazio = pelos blocos)
var furos: Array = []  ## [PackedVector2Array]: o terreno some ali (entrada de caverna, etapa própria)
var _alt := {}  ## Vector2i (bloco) -> PackedFloat32Array (m)
var _pin := {}  ## Vector2i (bloco) -> {id da camada: PackedByteArray (1 por ponto)}
var _ids := {}  ## Vector2i (bloco) -> id na receita (os que já existem)
var tocados := {}  ## blocos mexidos por esta cópia (as edições só gravam estes)


## Lê o terreno da receita (cópia de trabalho: mexer nela não muda a receita).
static func de(dados: Dictionary) -> Terreno:
	var t := Terreno.new()
	var r = dados.get("terreno")
	if typeof(r) != TYPE_DICTIONARY:
		return t
	t.lado = maxf(0.1, float(r.get("lado_m", 1.0)))
	if typeof(r.get("camadas")) == TYPE_ARRAY and not r.camadas.is_empty():
		t.camadas = r.camadas.duplicate(true)
	t.aguas = r.get("aguas", []).duplicate(true)
	if typeof(r.get("area_m")) == TYPE_ARRAY and r.area_m.size() == 4:
		t.area_m = r.area_m.map(func(x): return float(x))
	for f in r.get("furos", []):
		var P := _poli(f.get("contorno", []))
		if P.size() >= 3:
			t.furos.append(P)
	for b in r.get("blocos", []):
		var k: Variant = chave_do_id(String(b.get("id", "")))
		if k == null:
			continue
		var kb: Vector2i = k
		t._ids[kb] = String(b.id)
		var h := _alturas_lidas(String(b.get("alturas", "")))
		if not h.is_empty():
			t._alt[kb] = h
		var masc := {}
		var pin = b.get("pintura", {})
		if typeof(pin) == TYPE_DICTIONARY:
			for cid in pin:
				var m := Marshalls.base64_to_raw(String(pin[cid]))
				if m.size() == N:
					masc[String(cid)] = m
		if not masc.is_empty():
			t._pin[kb] = masc
	return t


static func id_do_bloco(k: Vector2i) -> String:
	return "b%d_%d" % [k.x, k.y]


static func chave_do_id(id: String) -> Variant:
	if not id.begins_with("b"):
		return null
	var partes := id.substr(1).split("_")
	if partes.size() != 2 or not partes[0].is_valid_int() or not partes[1].is_valid_int():
		return null
	return Vector2i(int(partes[0]), int(partes[1]))


# ------------------------------------------------------------------ consulta
func vazio() -> bool:
	return _alt.is_empty() and _pin.is_empty() and aguas.is_empty()


## Altura do ponto (i, j) da malha de pontos.
func ponto(i: int, j: int) -> float:
	var k := Vector2i(floori(float(i) / BLOCO), floori(float(j) / BLOCO))
	var h: PackedFloat32Array = _alt.get(k, PackedFloat32Array())
	if h.is_empty():
		return 0.0
	return h[(j - k.y * BLOCO) * BLOCO + (i - k.x * BLOCO)]


func por_ponto(i: int, j: int, h: float) -> void:
	var k := Vector2i(floori(float(i) / BLOCO), floori(float(j) / BLOCO))
	if not _alt.has(k):
		var novo := PackedFloat32Array()
		novo.resize(N)
		novo.fill(0.0)
		_alt[k] = novo
	var arr: PackedFloat32Array = _alt[k]
	arr[(j - k.y * BLOCO) * BLOCO + (i - k.x * BLOCO)] = clampf(snappedf(h, 0.01), -MAX_CM / 100.0, MAX_CM / 100.0)
	_alt[k] = arr
	tocados[k] = true


## Altura (m) no ponto p do mundo (x, z), interpolada entre os 4 pontos em volta.
func altura_em(p: Vector2) -> float:
	if _alt.is_empty():
		return 0.0
	var q := p / lado
	var i := floori(q.x)
	var j := floori(q.y)
	var fx := q.x - i
	var fz := q.y - j
	# dois triângulos por quadrado (igual à malha): a diagonal vai de (i, j) a (i+1, j+1)
	var h00: float
	var h10: float
	var h01: float
	var h11: float
	var bx := floori(float(i) / BLOCO)
	var bz := floori(float(j) / BLOCO)
	var li := i - bx * BLOCO
	var lj := j - bz * BLOCO
	if li < BLOCO - 1 and lj < BLOCO - 1:
		# os 4 pontos no mesmo bloco (quase sempre): uma busca só no dicionário
		var h: PackedFloat32Array = _alt.get(Vector2i(bx, bz), PackedFloat32Array())
		if h.is_empty():
			return 0.0
		var k := lj * BLOCO + li
		h00 = h[k]
		h10 = h[k + 1]
		h01 = h[k + BLOCO]
		h11 = h[k + BLOCO + 1]
	else:
		h00 = ponto(i, j)
		h10 = ponto(i + 1, j)
		h01 = ponto(i, j + 1)
		h11 = ponto(i + 1, j + 1)
	if fx >= fz:
		return h00 + (h10 - h00) * fx + (h11 - h10) * fz
	return h00 + (h01 - h00) * fz + (h11 - h01) * fx


## Normal (para cima) no ponto p do mundo.
func normal_em(p: Vector2) -> Vector3:
	var e := lado * 0.5
	var dx := altura_em(p + Vector2(e, 0)) - altura_em(p - Vector2(e, 0))
	var dz := altura_em(p + Vector2(0, e)) - altura_em(p - Vector2(0, e))
	return Vector3(-dx, 2.0 * e, -dz).normalized()


## Inclinação (graus) no ponto p.
func inclinacao_em(p: Vector2) -> float:
	return rad_to_deg(acos(clampf(normal_em(p).y, -1.0, 1.0)))


## Máscara (0..1) da camada id_camada no ponto (i, j). O fundo (primeira camada) é 1 em todo lugar.
func mascara(id_camada: String, i: int, j: int) -> float:
	if not camadas.is_empty() and String(camadas[0].get("id", "")) == id_camada:
		return 1.0
	var k := Vector2i(floori(float(i) / BLOCO), floori(float(j) / BLOCO))
	var m: PackedByteArray = _pin.get(k, {}).get(id_camada, PackedByteArray())
	if m.is_empty():
		return 0.0
	return m[(j - k.y * BLOCO) * BLOCO + (i - k.x * BLOCO)] / 255.0


func por_mascara(id_camada: String, i: int, j: int, v: float) -> void:
	var k := Vector2i(floori(float(i) / BLOCO), floori(float(j) / BLOCO))
	if not _pin.has(k):
		_pin[k] = {}
	var d: Dictionary = _pin[k]
	if not d.has(id_camada):
		var novo := PackedByteArray()
		novo.resize(N)
		novo.fill(0)
		d[id_camada] = novo
	var m: PackedByteArray = d[id_camada]
	m[(j - k.y * BLOCO) * BLOCO + (i - k.x * BLOCO)] = clampi(roundi(v * 255.0), 0, 255)
	d[id_camada] = m
	tocados[k] = true


## Máscaras do bloco k: {id da camada: PackedByteArray (1 byte por ponto, BLOCO × BLOCO)}; vazio se não pintado.
## Só leitura (quem monta a textura da pintura usa; para mudar, por_mascara).
func mascaras_do_bloco(k: Vector2i) -> Dictionary:
	return _pin.get(k, {})


## Alturas do bloco k (m, BLOCO × BLOCO); vazio = plano 0. Só leitura.
func alturas_do_bloco(k: Vector2i) -> PackedFloat32Array:
	return _alt.get(k, PackedFloat32Array())


## Camada que aparece por cima no ponto (i, j) (a de cima com máscara >= 0,5; senão o fundo).
func camada_visivel(i: int, j: int) -> String:
	for n in range(camadas.size() - 1, 0, -1):
		if camadas[n].get("visivel", true) and mascara(String(camadas[n].id), i, j) >= 0.5:
			return String(camadas[n].id)
	return String(camadas[0].get("id", "")) if not camadas.is_empty() else ""


## Blocos que têm alguma coisa (para a malha): [Vector2i].
func blocos() -> Array:
	var d := {}
	for k in _alt:
		d[k] = true
	for k in _pin:
		d[k] = true
	return d.keys()


## Área (mundo) que o terreno cobre: "area_m" [x0, z0, x1, z1] da receita, senão os blocos com folga de um
## bloco (Rect2 vazio se não há terreno). Quem monta a malha junta a das construções.
func area() -> Rect2:
	if area_m.size() == 4:
		return Rect2(Vector2(area_m[0], area_m[1]), Vector2(area_m[2] - area_m[0], area_m[3] - area_m[1]))
	var r := Rect2()
	var tem := false
	var tam := BLOCO * lado
	for k in blocos():
		var b := Rect2(Vector2(k) * tam, Vector2(tam, tam))
		r = b if not tem else r.merge(b)
		tem = true
	for a in aguas:
		for p in _poli(a.get("contorno", a.get("linha", []))):
			r = Rect2(p, Vector2.ZERO) if not tem else r.expand(p)
			tem = true
	return r.grow(tam) if tem else Rect2()


## Onde o raio (origem o, direção d, mundo 3D) bate no terreno: o ponto, ou null se não bate até "maximo" m.
## Anda em passos de meio lado e acerta por bisseção (serve para o mouse no relevo).
func raio(o: Vector3, d: Vector3, maximo := 600.0) -> Variant:
	var passo := lado * 0.5
	var t0 := 0.0
	var acima := o.y - altura_em(Vector2(o.x, o.z)) > 0.0
	if not acima:
		return null
	var t := passo
	while t <= maximo:
		var p := o + d * t
		if p.y - altura_em(Vector2(p.x, p.z)) <= 0.0:
			var a := t0
			var b := t
			for k in 12:
				var m := (a + b) * 0.5
				var q := o + d * m
				if q.y - altura_em(Vector2(q.x, q.z)) <= 0.0:
					b = m
				else:
					a = m
			return o + d * b
		t0 = t
		t += passo
	return null


## O ponto p (mundo) cai num furo do terreno?
func no_furo(p: Vector2) -> bool:
	for P in furos:
		if Geometry2D.is_point_in_polygon(p, P):
			return true
	return false


## Altura da água no ponto p (mundo), ou NAN se não há água ali.
func agua_em(p: Vector2) -> float:
	for a in _aguas():
		if not (a.caixa as Rect2).has_point(p):
			continue
		if a.tipo == "lago":
			if Geometry2D.is_point_in_polygon(p, a.poli):
				return float(a.nivel)
		elif a.tipo == "rio":
			var perto: Array = a.baldes.get(Vector2i(floori(p.x / BALDE_RIO), floori(p.y / BALDE_RIO)), [])
			if perto.is_empty():
				continue
			var r := _no_rio_linha(a.poli, a.niveis, float(a.nivel), p, perto)
			if r[0] <= float(a.meia):
				return r[1]
	return NAN


## As águas já lidas (polígono, caixa), para o agua_em não converter a linha a cada pergunta. Refaz quando
## a lista muda (outro tamanho ou outra água no lugar); quem muda uma água por dentro chama esquecer_aguas().
func _aguas() -> Array:
	var ok := _aguas_lidas.size() == aguas.size()
	for i in aguas.size():
		ok = ok and is_same(_aguas_lidas[i].fonte, aguas[i])
	if ok:
		return _aguas_lidas
	_aguas_lidas = []
	for a in aguas:
		var tipo := String(a.get("tipo", ""))
		var P := _poli(a.get("contorno" if tipo == "lago" else "linha", []))
		var meia := float(a.get("largura_m", 3.0)) * 0.5
		var caixa := Rect2(P[0], Vector2.ZERO) if P.size() > 0 else Rect2()
		for q in P:
			caixa = caixa.expand(q)
		var baldes := {}  # rio: casa de BALDE_RIO m -> trechos da linha que passam a menos de meia largura dela
		if tipo == "rio":
			for i in P.size() - 1:
				var cx := Rect2(P[i], Vector2.ZERO).expand(P[i + 1]).grow(meia)
				for x in range(floori(cx.position.x / BALDE_RIO), floori(cx.end.x / BALDE_RIO) + 1):
					for z in range(floori(cx.position.y / BALDE_RIO), floori(cx.end.y / BALDE_RIO) + 1):
						var k := Vector2i(x, z)
						if not baldes.has(k):
							baldes[k] = []
						baldes[k].append(i)
		_aguas_lidas.append({"fonte": a, "tipo": tipo, "poli": P, "caixa": caixa.grow(meia if tipo == "rio" else 0.0),
			"meia": meia, "nivel": float(a.get("nivel_m", 0.0)), "niveis": a.get("niveis", []), "baldes": baldes})
	return _aguas_lidas


func esquecer_aguas() -> void:
	_aguas_lidas = []


## Distância de p (mundo) até a linha do rio e o nível da água no ponto mais perto: [d, nivel].
## Rio com "niveis" desce ao longo da linha (interpolado); sem, nivel_m.
static func no_rio(a: Dictionary, p: Vector2) -> Array:
	return _no_rio_linha(_poli(a.get("linha", [])), a.get("niveis", []), float(a.get("nivel_m", 0.0)), p)


## trechos: índices dos trechos da linha a olhar (vazio = todos).
static func _no_rio_linha(L: PackedVector2Array, N_: Array, fixo: float, p: Vector2, trechos: Array = []) -> Array:
	var melhor := [INF, fixo]
	for i in (trechos if not trechos.is_empty() else range(L.size() - 1)):
		var q := Geometry2D.get_closest_point_to_segment(p, L[i], L[i + 1])
		var d := q.distance_to(p)
		if d < melhor[0]:
			var nv := fixo
			if N_.size() == L.size():
				var seg := L[i].distance_to(L[i + 1])
				var u := L[i].distance_to(q) / seg if seg > 1e-6 else 0.0
				nv = lerpf(float(N_[i]), float(N_[i + 1]), u)
			melhor = [d, nv]
	return melhor


# ------------------------------------------------------------------ pontos de uma área
## Pontos (i, j) dentro do círculo (mundo) e a distância de cada um ao centro: [[Vector2i, d], ...].
func pontos_no_circulo(c: Vector2, r: float) -> Array:
	var saida: Array = []
	var i0 := floori((c.x - r) / lado)
	var i1 := ceili((c.x + r) / lado)
	var j0 := floori((c.y - r) / lado)
	var j1 := ceili((c.y + r) / lado)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var d := Vector2(i * lado, j * lado).distance_to(c)
			if d <= r:
				saida.append([Vector2i(i, j), d])
	return saida


## Pontos (i, j) cuja distância à área (polígono, mundo) é até "borda" m: [[Vector2i, dist], ...]
## (dist 0 = dentro).
func pontos_perto(poli: PackedVector2Array, borda: float) -> Array:
	var caixa := Rect2(poli[0], Vector2.ZERO)
	for p in poli:
		caixa = caixa.expand(p)
	caixa = caixa.grow(borda)
	var saida: Array = []
	for j in range(floori(caixa.position.y / lado), ceili(caixa.end.y / lado) + 1):
		for i in range(floori(caixa.position.x / lado), ceili(caixa.end.x / lado) + 1):
			var p := Vector2(i * lado, j * lado)
			var d := 0.0
			if not Geometry2D.is_point_in_polygon(p, poli):
				d = INF
				for n in poli.size():
					d = minf(d, Geometry2D.get_closest_point_to_segment(p, poli[n], poli[(n + 1) % poli.size()]).distance_to(p))
			if d <= borda:
				saida.append([Vector2i(i, j), d])
	return saida


# ------------------------------------------------------------------ para a receita
## Operações que levam os blocos tocados desta cópia para a receita (cria o "terreno" se não houver).
func ops_para(dados: Dictionary) -> Array:
	var ops: Array = []
	if typeof(dados.get("terreno")) != TYPE_DICTIONARY:
		ops.append(Operacoes.muda(dados, [], {"terreno": {"lado_m": lado, "camadas": camadas.duplicate(true), "blocos": [], "aguas": []}}))
	for k in tocados:
		var item := {"id": id_do_bloco(k)}
		if _alt.has(k):
			item["alturas"] = _codifica_alturas(_alt[k])
		if _pin.has(k):
			var pin := {}
			for cid in _pin[k]:
				pin[cid] = Marshalls.raw_to_base64(_pin[k][cid])
			item["pintura"] = pin
		if _ids.has(k):
			var campos := {"alturas": item.get("alturas"), "pintura": item.get("pintura")}
			ops.append(Operacoes.muda(dados, ["terreno", "blocos", String(_ids[k])], campos))
		else:
			ops.append(Operacoes.cria(["terreno", "blocos"], item))
	return ops.filter(func(o): return not o.is_empty())


static func _codifica_alturas(h: PackedFloat32Array) -> String:
	var b := PackedByteArray()
	b.resize(N * 2)
	for n in N:
		b.encode_s16(n * 2, clampi(roundi(h[n] * 100.0), -MAX_CM, MAX_CM))
	return Marshalls.raw_to_base64(b)


## Cópias já decodificadas (texto base64 -> alturas): ler a receita de novo a cada pincelada só decodifica
## os blocos que mudaram. Devolve uma cópia (quem edita não estraga a guardada).
static var _lidas := {}
static func _alturas_lidas(s: String) -> PackedFloat32Array:
	if s == "":
		return PackedFloat32Array()
	if not _lidas.has(s):
		if _lidas.size() > 20000:
			_lidas.clear()
		_lidas[s] = _decodifica_alturas(s)
	return (_lidas[s] as PackedFloat32Array).duplicate()


static func _decodifica_alturas(s: String) -> PackedFloat32Array:
	var b := Marshalls.base64_to_raw(s) if s != "" else PackedByteArray()
	var h := PackedFloat32Array()
	if b.size() != N * 2:
		return h
	h.resize(N)
	for n in N:
		h[n] = b.decode_s16(n * 2) / 100.0
	return h


static func _poli(a: Array) -> PackedVector2Array:
	var P := PackedVector2Array()
	for p in a:
		P.append(Vector2(float(p[0]), float(p[1])))
	return P
