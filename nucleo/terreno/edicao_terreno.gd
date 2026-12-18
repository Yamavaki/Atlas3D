class_name EdicaoTerreno
extends RefCounted
## Edições do terreno em dados puros: pincéis de altura, pintura em camadas, aplanar, geradores e água.
## Entrada: a receita e a pincelada (mundo, x e z). Saída: {ops, nome} para o Histórico.
## Cada pincelada só grava os blocos que tocou (Terreno.ops_para), então desfazer é barato.

const PINCEIS := ["subir", "descer", "alisar", "nivelar"]
const RIO_PASSO := 1.0  ## m entre pontos da linha do rio (o nível da água desce ponto a ponto)
const RIO_BEIRA := 0.15  ## m: na beira do rio o chão fica isto acima da água
const RIO_MARGEM_MAX := 12.0  ## m: a margem cresce com a altura do corte (encosta de ~45°) até isto


## Pincel de altura num círculo (centro c, raio r, m). forca: m por pincelada no centro (subir/descer) ou
## 0..1 (alisar, nivelar). nivelar leva a altura até "alvo". A borda é suave (smoothstep).

static func pincel(dados: Dictionary, tipo: String, c: Vector2, r: float, forca: float, alvo := 0.0) -> Dictionary:
	if r <= 0.0 or tipo not in PINCEIS:
		return _vazio()
	var t := Terreno.de(dados)
	var pts := t.pontos_no_circulo(c, r)
	var antes := {}
	for par in pts:
		var q: Vector2i = par[0]
		antes[q] = t.ponto(q.x, q.y)
	for par in pts:
		var q: Vector2i = par[0]
		var w := _suave(1.0 - float(par[1]) / r)
		var h: float = antes[q]
		match tipo:
			"subir":
				h += forca * w
			"descer":
				h -= forca * w
			"alisar":
				var soma := 0.0
				for dj in range(-1, 2):
					for di in range(-1, 2):
						var v := q + Vector2i(di, dj)
						soma += antes[v] if antes.has(v) else t.ponto(v.x, v.y)
				h = lerpf(h, soma / 9.0, clampf(forca, 0.0, 1.0) * w)
			"nivelar":
				h = lerpf(h, alvo, clampf(forca, 0.0, 1.0) * w)
		if absf(h - float(antes[q])) >= 0.005:
			t.por_ponto(q.x, q.y, h)
	return _resultado(dados, t, {"subir": "Subir terreno", "descer": "Descer terreno", "alisar": "Alisar terreno", "nivelar": "Nivelar terreno"}[tipo])


## Pinta a camada id_camada num círculo (forca 0..1 por pincelada; apagar = tira a camada dali).
static func pintar(dados: Dictionary, id_camada: String, c: Vector2, r: float, forca := 1.0, apagar := false) -> Dictionary:
	var t := Terreno.de(dados)
	if r <= 0.0 or t.camadas.is_empty() or String(t.camadas[0].get("id", "")) == id_camada:
		return _vazio()  # o fundo não tem máscara: pinta-se por cima dele
	if not t.camadas.any(func(cm): return String(cm.get("id", "")) == id_camada):
		return _vazio()
	for par in t.pontos_no_circulo(c, r):
		var q: Vector2i = par[0]
		var w := _suave(1.0 - float(par[1]) / r) * clampf(forca, 0.0, 1.0)
		var m := t.mascara(id_camada, q.x, q.y)
		var novo := maxf(0.0, m - w) if apagar else minf(1.0, m + w)
		if absf(novo - m) >= 1.0 / 255.0:
			t.por_mascara(id_camada, q.x, q.y, novo)
	return _resultado(dados, t, "Apagar pintura" if apagar else "Pintar terreno")


## Aplana o terreno na área (polígono, mundo) na altura h, com uma rampa de "borda" m em volta.
static func aplanar(dados: Dictionary, poli: PackedVector2Array, h: float, borda := 2.0) -> Dictionary:
	if poli.size() < 3:
		return _vazio()
	var t := Terreno.de(dados)
	for par in t.pontos_perto(poli, borda):
		var q: Vector2i = par[0]
		var d := float(par[1])
		var atual := t.ponto(q.x, q.y)
		var w := 1.0 if d <= 0.0 else _suave(1.0 - d / maxf(borda, 1e-3))
		var novo := lerpf(atual, h, w)
		if absf(novo - atual) >= 0.005:
			t.por_ponto(q.x, q.y, novo)
	return _resultado(dados, t, "Aplanar terreno")


## Gerador. tipo "plano": zera a área; "acidentado": ruído (opc: semente, amplitude_m, escala_m).
## area: retângulo do mundo (x, z). Um passo do histórico.
static func gerar(dados: Dictionary, tipo: String, area: Rect2, opc := {}) -> Dictionary:
	var t := Terreno.de(dados)
	var ruido := FastNoiseLite.new()
	ruido.seed = int(opc.get("semente", 1))
	ruido.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ruido.fractal_octaves = 4
	ruido.frequency = 1.0 / maxf(1.0, float(opc.get("escala_m", 40.0)))
	var amp := float(opc.get("amplitude_m", 4.0))
	var i0 := floori(area.position.x / t.lado)
	var j0 := floori(area.position.y / t.lado)
	var i1 := ceili(area.end.x / t.lado)
	var j1 := ceili(area.end.y / t.lado)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var h := 0.0
			if tipo == "acidentado":
				h = ruido.get_noise_2d(i * t.lado, j * t.lado) * amp
			elif tipo != "plano":
				return _vazio()
			if absf(h - t.ponto(i, j)) >= 0.005 or t.ponto(i, j) != 0.0:
				t.por_ponto(i, j, h)
	return _resultado(dados, t, "Terreno plano" if tipo == "plano" else "Terreno acidentado")


## Lago: cava a área (contorno, mundo) até "profundidade" m abaixo da borda mais baixa e põe água no nível
## da borda menos "folga". Um passo do histórico.
static func lago(dados: Dictionary, contorno: PackedVector2Array, profundidade := 1.5, opc := {}) -> Dictionary:
	if contorno.size() < 3:
		return _vazio()
	var t := Terreno.de(dados)
	var borda := INF
	for p in contorno:
		borda = minf(borda, t.altura_em(p))
	var nivel := borda - float(opc.get("folga_m", 0.2))
	var fundo := nivel - profundidade
	var margem := float(opc.get("margem_m", 3.0))
	var barranco := float(opc.get("barranco_m", 4.0))  ## beira inclinada do lado de fora (sem paredão)
	for par in t.pontos_perto(contorno, barranco):
		var q: Vector2i = par[0]
		var p := Vector2(q.x, q.y) * t.lado
		var fora := float(par[1])
		var alvo: float
		if fora > 0.0:
			alvo = lerpf(nivel + 0.15, t.ponto(q.x, q.y), _suave(fora / barranco))
		else:
			alvo = lerpf(nivel - 0.3, fundo, _suave(clampf(_dist_borda(p, contorno) / margem, 0.0, 1.0)))
		if t.ponto(q.x, q.y) > alvo:
			t.por_ponto(q.x, q.y, alvo)
	var ops := t.ops_para(dados)
	var agua := {"id": _novo_id(dados, "ag"), "tipo": "lago", "nivel_m": snappedf(nivel, 0.01), "contorno": _arr(contorno)}
	ops.append(Operacoes.cria(["terreno", "aguas"], agua))
	return {"ops": ops, "nome": "Lago"}


## Rio: cava ao longo da linha (mundo) com "largura" m e põe água. O nível desce junto com o terreno
## (fica no ponto mais baixo das margens).
static func rio(dados: Dictionary, linha: PackedVector2Array, largura := 4.0, profundidade := 1.2) -> Dictionary:
	if linha.size() < 2:
		return _vazio()
	var t := Terreno.de(dados)
	var meia := largura * 0.5
	# a água desce: linha a cada metro, nível = o chão mais baixo até ali (da ponta mais alta para a mais
	# baixa), nunca sobe; o leito é cavado embaixo dela. Não flutua sobre um vale entre dois cliques.
	var L := _densa(linha, RIO_PASSO)
	# chão mais baixo na largura toda (e um pouco além): numa encosta a margem de baixo manda
	var hs: Array[float] = []
	for n in L.size():
		var d := (L[mini(n + 1, L.size() - 1)] - L[maxi(n - 1, 0)]).normalized()
		var lado := Vector2(-d.y, d.x)
		var menor := INF
		var k := -(meia + 1.0)
		while k <= meia + 1.0:
			menor = minf(menor, t.altura_em(L[n] + lado * k))
			k += 0.5
		hs.append(menor)
	var ordem := range(L.size())
	if hs[-1] > hs[0]:
		ordem.reverse()
	var niveis: Array = []
	niveis.resize(L.size())
	var menor := INF
	for n in ordem:
		menor = minf(menor, hs[n])
		niveis[n] = snappedf(menor - 0.3, 0.01)
	var agua := {"id": _novo_id(dados, "ag"), "tipo": "rio", "largura_m": largura, "linha": _arr(L), "niveis": niveis}
	agua["nivel_m"] = niveis.min()
	# margem: onde o rio corta um morro, a encosta fica com uns 45° (não vira paredão)
	var faixa := _faixa(L, meia + RIO_MARGEM_MAX)
	for par in t.pontos_perto(faixa, 0.0):
		var q: Vector2i = par[0]
		var p := Vector2(q.x, q.y) * t.lado
		var r := Terreno.no_rio(agua, p)
		var d: float = r[0]
		var nivel: float = r[1]
		var fundo := nivel - profundidade
		var chao := t.ponto(q.x, q.y)
		var margem := clampf(chao - nivel, 2.0, RIO_MARGEM_MAX)
		var alvo: float
		# leito abaixo da água; na beira o chão sai da água (a borda da malha da água fica enterrada)
		if d <= meia:
			alvo = lerpf(fundo, nivel + RIO_BEIRA, _suave(d / meia))
		elif d <= meia + margem:
			alvo = lerpf(nivel + RIO_BEIRA, chao, (d - meia) / margem)
		else:
			continue
		if t.ponto(q.x, q.y) > alvo:
			t.por_ponto(q.x, q.y, alvo)
	var ops := t.ops_para(dados)
	ops.append(Operacoes.cria(["terreno", "aguas"], agua))
	return {"ops": ops, "nome": "Rio"}


## A linha com pontos a cada "passo" m no máximo (mantém os cliques).
static func _densa(linha: PackedVector2Array, passo: float) -> PackedVector2Array:
	var S := PackedVector2Array([linha[0]])
	for i in linha.size() - 1:
		var n := maxi(1, ceili(linha[i].distance_to(linha[i + 1]) / passo))
		for k in range(1, n + 1):
			S.append(linha[i].lerp(linha[i + 1], float(k) / n))
	return S


static func apagar_agua(dados: Dictionary, id: String) -> Dictionary:
	return {"ops": [Operacoes.apaga(dados, ["terreno", "aguas"], id)].filter(func(o): return not o.is_empty()), "nome": "Apagar água"}


# ------------------------------------------------------------------ camadas
## Camada nova no topo (material; cor "" = a do material). Máximo Terreno.MAX_CAMADAS.
static func nova_camada(dados: Dictionary, nome: String, material: String, cor := "") -> Dictionary:
	var t := Terreno.de(dados)
	if t.camadas.size() >= Terreno.MAX_CAMADAS:
		return _vazio()
	var ops: Array = []
	if typeof(dados.get("terreno")) != TYPE_DICTIONARY:
		ops.append(Operacoes.muda(dados, [], {"terreno": {"lado_m": t.lado, "camadas": t.camadas.duplicate(true), "blocos": [], "aguas": []}}))
	var cm := {"id": _novo_id(dados, "cm"), "nome": nome, "material": material}
	if cor != "":
		cm["cor"] = cor
	ops.append(Operacoes.cria(["terreno", "camadas"], cm))
	return {"ops": ops, "nome": "Camada nova"}


## Muda campos da camada (nome, material, cor, cor2, visivel). cor/cor2 null = volta à cor do material.
static func mudar_camada(dados: Dictionary, id: String, campos: Dictionary) -> Dictionary:
	var ops: Array = []
	if typeof(dados.get("terreno")) != TYPE_DICTIONARY:
		var t := Terreno.de(dados)
		var cam := t.camadas.duplicate(true)
		for cm in cam:
			if String(cm.get("id", "")) == id:
				cm.merge(campos, true)
		ops.append(Operacoes.muda(dados, [], {"terreno": {"lado_m": t.lado, "camadas": cam, "blocos": [], "aguas": []}}))
	else:
		ops.append(Operacoes.muda(dados, ["terreno", "camadas", id], campos))
	return {"ops": ops.filter(func(o): return not o.is_empty()), "nome": "Mudar camada"}


## Sobe (+1) ou desce (-1) a camada na pilha. O fundo (primeira) continua sendo o fundo.
static func mover_camada(dados: Dictionary, id: String, passo: int) -> Dictionary:
	var lista: Array = dados.get("terreno", {}).get("camadas", []) if typeof(dados.get("terreno")) == TYPE_DICTIONARY else []
	var i := Receita.indice_do_id(lista, id)
	var j := i + passo
	if i <= 0 or j <= 0 or j >= lista.size():
		return _vazio()
	return {"ops": [Operacoes.move(dados, ["terreno", "camadas"], id, j)], "nome": "Ordem das camadas"}


## Apaga a camada e as máscaras dela em todos os blocos (o fundo não sai).
static func apagar_camada(dados: Dictionary, id: String) -> Dictionary:
	var r = dados.get("terreno")
	if typeof(r) != TYPE_DICTIONARY:
		return _vazio()
	var lista: Array = r.get("camadas", [])
	if Receita.indice_do_id(lista, id) <= 0:
		return _vazio()
	var ops: Array = []
	for b in r.get("blocos", []):
		var pin = b.get("pintura", {})
		if typeof(pin) == TYPE_DICTIONARY and pin.has(id):
			var novo: Dictionary = pin.duplicate()
			novo.erase(id)
			var valor: Variant = null
			if not novo.is_empty():
				valor = novo
			ops.append(Operacoes.muda(dados, ["terreno", "blocos", String(b.id)], {"pintura": valor}))
	ops.append(Operacoes.apaga(dados, ["terreno", "camadas"], id))
	return {"ops": ops, "nome": "Apagar camada"}


# ------------------------------------------------------------------ miolo
static func _resultado(dados: Dictionary, t: Terreno, nome: String) -> Dictionary:
	if t.tocados.is_empty():
		return _vazio()
	return {"ops": t.ops_para(dados), "nome": nome}


static func _vazio() -> Dictionary:
	return {"ops": [], "nome": ""}


static func _suave(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


static func _dist_borda(p: Vector2, P: PackedVector2Array) -> float:
	var d := INF
	for n in P.size():
		d = minf(d, Geometry2D.get_closest_point_to_segment(p, P[n], P[(n + 1) % P.size()]).distance_to(p))
	return d


## Polígono que cobre a linha com uma faixa de meia-largura m (caixa grossa, para achar os pontos).
static func _faixa(linha: PackedVector2Array, m: float) -> PackedVector2Array:
	var cx := Rect2(linha[0], Vector2.ZERO)
	for p in linha:
		cx = cx.expand(p)
	cx = cx.grow(m)
	return PackedVector2Array([cx.position, Vector2(cx.end.x, cx.position.y), cx.end, Vector2(cx.position.x, cx.end.y)])


static func _arr(P: PackedVector2Array) -> Array:
	var a: Array = []
	for p in P:
		a.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01)])
	return a


static func _novo_id(dados: Dictionary, prefixo: String) -> String:
	return Receita.novo_id(dados, prefixo)
