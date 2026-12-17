class_name Bloqueios
extends RefCounted
## O que barra movimento, visão e luz, como segmentos 2D no mundo (plano X-Z), por andar.
## Entrada: a receita e o estado do jogo (portas abertas). Saída: perguntas "este caminho cruza algo?".
## Todas as regras de colisão passam por aqui; ninguém mais calcula por conta própria.
##
## O segmento é a linha do meio da parede; uma abertura parte a parede e vira um segmento próprio:
##   parede, pilar e porta fechada barram tudo; janela e guarda-corpo barram só o movimento;
##   porta aberta e vão não barram.

const MOV := 1
const VISAO := 2
const LUZ := 4
const TUDO := MOV | VISAO | LUZ
const POR_TIPO := {"parede": TUDO, "porta_fechada": TUDO, "janela": MOV, "porta_aberta": 0, "vao": 0, "guarda_corpo": MOV, "pilar": TUDO}
## Perfis de parede baixa: barram o movimento, não a visão nem a luz.
const PERFIL_BAIXO := {"guarda_corpo": "guarda_corpo", "ameia": "guarda_corpo"}
const SOBRA := 0.002  ## a parede passa 2 mm do nó: fecha os cantos contra erro de arredondamento
const CELULA := 4.0  ## tamanho do balde do índice espacial (m)

## [{a: Vector2, b: Vector2, tipo, id (trecho ou abertura), bloqueia: int, cota: float}]
var segmentos: Array = []
var _baldes := {}


## Monta tudo a partir da receita. portas_abertas: {id_abertura: bool} (estado do jogo); sem ela vale
## o estado_inicial de cada porta.
static func da_receita(dados: Dictionary, portas_abertas := {}) -> Bloqueios:
	var bl := Bloqueios.new()
	for c in dados.get("construcoes", []):
		var pos: Array = c.get("pos", [0, 0, 0])
		var xf := Transform2D(-deg_to_rad(float(c.get("giro", 0))), Vector2(float(pos[0]), float(pos[2])))
		for a in c.get("andares", []):
			bl._andar(a, xf, float(pos[1]) + float(a.get("cota_m", 0)), portas_abertas)
	return bl


func _andar(a: Dictionary, xf: Transform2D, cota: float, portas_abertas: Dictionary) -> void:
	var nos := Planta.pontos(a)
	var por_trecho := {}
	for ab in a.get("aberturas", []):
		var tid := String(ab.get("trecho", ""))
		if not por_trecho.has(tid):
			por_trecho[tid] = []
		por_trecho[tid].append(ab)
	for t in a.get("trechos", []):
		var de := String(t.get("de", ""))
		var para := String(t.get("para", ""))
		if not nos.has(de) or not nos.has(para):
			continue
		var p0: Vector2 = xf * nos[de]
		var p1: Vector2 = xf * nos[para]
		var comp := p0.distance_to(p1)
		if comp < 1e-6:
			continue
		var u := (p1 - p0) / comp
		var id := String(t.get("id", ""))
		var tipo_parede := String(PERFIL_BAIXO.get(String(t.get("perfil", "cheia")), "parede"))
		var furos: Array = por_trecho.get(id, []).duplicate()
		furos.sort_custom(func(x, y): return float(x.get("d", 0)) < float(y.get("d", 0)))
		var cursor := -SOBRA
		for ab in furos:
			var meia := float(ab.get("largura_m", 1.0)) * 0.5
			var s0 := float(ab.get("d", 0)) - meia
			var s1 := float(ab.get("d", 0)) + meia
			if s0 < 0.0 or s1 > comp or s0 < cursor:
				continue
			_poe(p0 + u * cursor, p0 + u * (s0 + SOBRA), tipo_parede, id, cota)
			var tipo := String(ab.get("tipo", "porta"))
			if tipo == "porta":
				var aberta: bool = portas_abertas.get(String(ab.id), String(ab.get("estado_inicial", "fechada")) == "aberta")
				tipo = "porta_aberta" if aberta else "porta_fechada"
			_poe(p0 + u * s0, p0 + u * s1, tipo, String(ab.get("id", "")), cota)
			cursor = s1 - SOBRA
		_poe(p0 + u * cursor, p0 + u * (comp + SOBRA), tipo_parede, id, cota)
	for pil in a.get("pilares", []):
		var P := EdicaoAndares.contorno_pilar(pil)
		for i in P.size():
			_poe(xf * P[i], xf * P[(i + 1) % P.size()], "pilar", String(pil.get("id", "")), cota)


func _poe(a: Vector2, b: Vector2, tipo: String, id: String, cota: float) -> void:
	var s := {"a": a, "b": b, "tipo": tipo, "id": id, "bloqueia": int(POR_TIPO.get(tipo, TUDO)), "cota": cota}
	var i := segmentos.size()
	segmentos.append(s)
	for k in _baldes_de(a, b):
		if not _baldes.has(k):
			_baldes[k] = []
		_baldes[k].append(i)


func _baldes_de(a: Vector2, b: Vector2) -> Array:
	var x0 := floori(minf(a.x, b.x) / CELULA)
	var x1 := floori(maxf(a.x, b.x) / CELULA)
	var z0 := floori(minf(a.y, b.y) / CELULA)
	var z1 := floori(maxf(a.y, b.y) / CELULA)
	var saida: Array = []
	for x in range(x0, x1 + 1):
		for z in range(z0, z1 + 1):
			saida.append(Vector2i(x, z))
	return saida


## O primeiro segmento que o caminho de a até b cruza e que barra "mascara", ou {}.
func o_que_barra(a: Vector2, b: Vector2, mascara := MOV, cota := 0.0) -> Dictionary:
	var vistos := {}
	for k in _baldes_de(a, b):
		for i in _baldes.get(k, []):
			if vistos.has(i):
				continue
			vistos[i] = true
			var s: Dictionary = segmentos[i]
			if (s.bloqueia & mascara) == 0 or absf(s.cota - cota) > 0.5:
				continue
			if Geometry2D.segment_intersects_segment(a, b, s.a, s.b) != null:
				return s
	return {}


func cruza(a: Vector2, b: Vector2, mascara := MOV, cota := 0.0) -> bool:
	return not o_que_barra(a, b, mascara, cota).is_empty()


## Segmentos que barram "mascara" no andar "cota" e tocam o retângulo (sem repetir).
func perto(caixa: Rect2, mascara := VISAO, cota := 0.0) -> Array:
	var saida: Array = []
	var vistos := {}
	for k in _baldes_de(caixa.position, caixa.end):
		for i in _baldes.get(k, []):
			if vistos.has(i):
				continue
			vistos[i] = true
			var s: Dictionary = segmentos[i]
			if (s.bloqueia & mascara) != 0 and absf(s.cota - cota) <= 0.5:
				saida.append(s)
	return saida
