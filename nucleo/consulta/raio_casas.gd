class_name RaioCasas
extends RefCounted
## Que casa um raio (o do mouse) acerta primeiro, em 3D: pela pegada da casa e pela altura dela (do pé ao
## telhado). Com o mouse na parede de cima de um sobrado, o plano do chão cai atrás dele (outra casa ou a
## rua); o raio acha o sobrado. Também diz que casas o raio cruza (para achar a porta sob o mouse).
## Entrada: a receita (e os Bloqueios, para a altura do telhado). Só dados: a cena não entra.
## Refaça (RaioCasas.de) quando a receita mudar.

const PASSO := 0.25  ## m entre as amostras do raio dentro da caixa de cada casa
const FOLGA_PE := 0.3  ## m abaixo da base que ainda conta (fundação)

var _casas: Array = []  ## [{c, caixa: AABB, alto: float (mundo), pegada: Array (só quando pedida)}]
var _bl: Bloqueios


static func de(dados: Dictionary, bl: Bloqueios = null) -> RaioCasas:
	var r := RaioCasas.new()
	r._bl = bl
	for c in dados.get("construcoes", []):
		var caixa := Construcoes.caixa(c, 0.3)
		if caixa.position.x == INF:
			continue
		var base := Construcoes.base(c)
		var alto := 0.0
		for A in c.get("andares", []):
			alto = maxf(alto, float(A.get("cota_m", 0.0)) + float(A.get("pe_direito_m", 3.0)))
		var teto := alto + (8.0 if not c.get("telhados", []).is_empty() else 0.5)  # telhado: até 8 m acima
		r._casas.append({"c": c, "alto": base + alto,
			"caixa": AABB(Vector3(caixa.position.x, base - FOLGA_PE, caixa.position.y), Vector3(caixa.size.x, teto + FOLGA_PE, caixa.size.y))})
	return r


## As casas (receita) cuja caixa o raio o + d·t cruza.
func cruzadas(o: Vector3, d: Vector3) -> Array:
	var saida: Array = []
	for e in _casas:
		if (e.caixa as AABB).intersects_ray(o, d):
			saida.append(e.c)
	return saida


## A primeira casa que o raio acerta: {id, t} ou {}.
func casa(o: Vector3, d: Vector3) -> Dictionary:
	var melhor := {}
	var t_min := INF
	for e in _casas:
		var caixa: AABB = e.caixa
		var entra = caixa.intersects_ray(o, d)
		if entra == null:
			continue
		var t0 := maxf(0.0, (entra as Vector3).distance_to(o))
		if t0 >= t_min:
			continue
		var t1 := t0 + caixa.size.length()
		if not e.has("pegada"):
			e["pegada"] = Construcoes.pegada(e.c)
		var base := caixa.position.y + FOLGA_PE
		var t := t0
		while t <= minf(t1, t_min):
			var q := o + d * t
			if q.y < base - FOLGA_PE:
				break  # desceu abaixo da casa (o raio vem de cima)
			var p := Vector2(q.x, q.z)
			if q.y <= _topo(e, p) and _na_pegada(e.pegada, p):
				t_min = t
				melhor = {"id": String(e.c.get("id", "")), "t": t}
				break
			t += PASSO
	return melhor


## Só as casas cuja caixa toca a área (x, z): perguntas repetidas num lugar (pincel) não olham o mapa todo.
func so_em(area: Rect2) -> RaioCasas:
	var r := RaioCasas.new()
	r._bl = _bl
	for e in _casas:
		var c: AABB = e.caixa
		if Rect2(c.position.x, c.position.z, c.size.x, c.size.z).intersects(area):
			r._casas.append(e)
	return r


## A casa (id) cuja pegada cobre o ponto p (x, z do mundo), ou "" (para o pincel de espalhar não pôr grama
## dentro de casa).
func dentro(p: Vector2) -> String:
	for e in _casas:
		var caixa: AABB = e.caixa
		if p.x < caixa.position.x or p.x > caixa.end.x or p.y < caixa.position.z or p.y > caixa.end.z:
			continue
		if not e.has("pegada"):
			e["pegada"] = Construcoes.pegada(e.c)
		if _na_pegada(e.pegada, p):
			return String(e.c.get("id", ""))
	return ""


## Altura de cima da casa em p: o telhado ali (se há) ou o teto do último andar.
func _topo(e: Dictionary, p: Vector2) -> float:
	var h: float = e.alto
	if _bl != null and not (e.c as Dictionary).get("telhados", []).is_empty():
		var t := _bl.telhado_em(p)
		if not is_nan(t):
			h = maxf(h, t)
	return h


static func _na_pegada(pegada: Array, p: Vector2) -> bool:
	for poli in pegada:
		if Geometry2D.is_point_in_polygon(p, poli):
			return true
	return false
