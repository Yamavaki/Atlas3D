class_name OcupacaoFormas
extends RefCounted
## Onde a forma modelada (Etapa 8B, B5) barra o token e onde dá para subir nela, sem a malha assada:
## amostra a forma por pontos (dentro/fora de cada primitiva, somar/subtrair/cruzar na ordem) em colunas
## de CEL m e passos de altura. Funciona em qualquer thread e não depende do CSG.
## Entrada: a forma da receita. Saída (no "quadro" da forma: origem no pos, giro só em y): bordas que barram
## e tampos onde se pisa. Bloqueios passa para o mundo (girar + mover não refaz a conta: cache por hash).
##
## barra da forma: "auto" (padrão: baixo e com cabeça livre vira chão; o resto barra), "barra" (tudo barra),
## "sobe" (o que encosta no chão vira chão, alto também: plataforma com escada) e "nada".

const CEL := 0.25  ## m: lado da coluna amostrada
const MAX_LADO := 96  ## colunas por lado (forma grande ganha coluna maior)
const DY := 0.1  ## m: passo da altura
const MAX_PASSOS := 80
const RENTE := 0.15  ## m: a peça que começa até aqui acima da base encosta no chão
const CABECA := 1.7  ## m: altura livre para o token passar ou ficar em pé
const AUTO_SOBE := 1.0  ## m: no "auto", mais alto que isto barra em vez de virar chão
const MODOS := ["auto", "barra", "sobe", "nada"]

static var _cache := {}
static var _trava := Mutex.new()


static func modo(f: Dictionary) -> String:
	var m := String(f.get("barra", "auto"))
	return m if m in MODOS else "auto"


## {bordas: [{a, b: Vector2, y0, y1}], topos: [{centro: Vector2, meia: Vector2, y}], base} no quadro da forma
## (u = x girado, v = z girado; alturas a partir do pos.y da forma). Vazio se a forma não barra.
static func da_forma(f: Dictionary) -> Dictionary:
	var m := modo(f)
	if m == "nada":
		return {}
	var g := Formas._v3(f.get("giro"), Vector3.ZERO)
	var esc := Formas._v3_ou_num(f.get("escala"))
	var chave := "%s|%s|%s|%s|%s" % [Formas.hash_forma(f), g.x, g.z, esc, m]
	_trava.lock()
	var pronto: Variant = _cache.get(chave)
	_trava.unlock()
	if pronto != null:
		return pronto
	var base := Basis.from_euler(Vector3(g.x, 0.0, g.z) * (PI / 180.0)).scaled_local(esc)
	var r := calcular(f.get("pecas", []), Transform3D(base, Vector3.ZERO), m)
	_trava.lock()
	if _cache.size() > 256:
		_cache.clear()
	_cache[chave] = r
	_trava.unlock()
	return r


## A conta (sem cache): peças, transformação delas para o quadro e o modo.
static func calcular(pecas: Array, xf: Transform3D, m: String) -> Dictionary:
	var plano := _compilar(pecas)
	for c: Dictionary in plano:
		var q: AABB = xf * (c.caixa as AABB)
		c["coluna"] = Rect2(q.position.x, q.position.z, q.size.x, q.size.z)
	var cx_local := Formas.caixa(pecas)
	if plano.is_empty() or cx_local.size == Vector3.ZERO:
		return {}
	var cx := xf * cx_local
	var cel := maxf(CEL, maxf(cx.size.x, cx.size.z) / MAX_LADO)
	var dy := maxf(DY, cx.size.y / MAX_PASSOS)
	var nu := ceili(cx.size.x / cel)
	var nv := ceili(cx.size.z / cel)
	var ny := ceili(cx.size.y / dy)
	var inv := xf.affine_inverse()
	var b := cx.position.y
	var barra := {}  ## Vector2i -> Vector2(y0, y1)
	var tops := {}  ## Vector2i -> altura do tampo
	for i in nu:
		for j in nv:
			var u := cx.position.x + (i + 0.5) * cel
			var v := cx.position.z + (j + 0.5) * cel
			var ativos := _na_coluna(plano, Vector2(u, v))
			if ativos.is_empty():
				continue
			var faixas: Array = []  ## [Vector2(começo, fim)]
			var dentro := false
			for k in ny:
				var y := b + (k + 0.5) * dy
				var s := _dentro(ativos, inv * Vector3(u, y, v))
				if s and not dentro:
					faixas.append(Vector2(b + k * dy, b + (k + 1) * dy))
				elif s:
					faixas[-1].y = b + (k + 1) * dy
				dentro = s
			if faixas.is_empty():
				continue
			var c: Variant = _classificar(faixas, b, m)
			if c is float:
				tops[Vector2i(i, j)] = c
			elif c is Vector2:
				barra[Vector2i(i, j)] = c
	var o := Vector2(cx.position.x, cx.position.z)
	return {"bordas": _bordas(barra, o, cel), "topos": _tampos(tops, o, cel), "base": b}


## float = tampo nesta altura; Vector2(y0, y1) = barra; null = livre.
static func _classificar(faixas: Array, b: float, m: String) -> Variant:
	var chao: Vector2 = faixas[0]
	var no_chao := chao.x <= b + RENTE
	var ate := b + CABECA
	if m != "barra" and no_chao:
		var livre := faixas.size() == 1 or float(faixas[1].x) >= chao.y + CABECA
		if m == "sobe" or (livre and chao.y <= b + AUTO_SOBE):
			if chao.y > b + 0.05:
				return chao.y
			return null
	for fx: Vector2 in faixas:
		if fx.x < ate and fx.y > b + RENTE:
			return Vector2(fx.x, (faixas[-1] as Vector2).y)
	return null


# ------------------------------------------------------------------ dentro/fora
## Peças prontas para perguntar: [{inv (quadro da peça), tipo, op, caixa (no quadro da forma), ...}].
static func _compilar(pecas: Array) -> Array:
	var saida: Array = []
	for p: Dictionary in Formas.visiveis(pecas):
		var c := {"i": saida.size(), "inv": Formas.xf_da_peca(p).affine_inverse(), "tipo": String(p.get("tipo", "caixa")), "op": Formas.op(p),
			"caixa": Formas.caixa_da_peca(p).grow(0.01)}
		match c.tipo:
			"caixa":
				c["meia"] = Formas._v3(Formas.param(p, "tam"), Vector3.ONE) * 0.5
			"cilindro", "cone", "prisma":
				var r := float(Formas.param(p, "raio"))
				var topo := float(Formas.param(p, "raio_topo")) if c.tipo == "cilindro" else r
				if c.tipo == "cone":
					topo = 0.0
				elif c.tipo == "prisma":
					r *= cos(PI / clampi(int(Formas.param(p, "lados")), 3, 64))
					topo = r
				c["r0"] = r
				c["r1"] = topo if topo >= 0.0 else r
				c["h"] = float(Formas.param(p, "altura"))
			"esfera":
				c["r"] = float(Formas.param(p, "raio"))
			"extrusao", "torno", "varredura":
				c["polis"] = Perfil2D.poligonos(Formas.param(p, "perfil"))
				if c.tipo == "extrusao":
					c["d"] = float(Formas.param(p, "profundidade"))
				if c.tipo == "varredura":
					c["caminho"] = Perfil2D.pontos(Formas.param(p, "caminho"))
			"grupo":
				c["dentro"] = _compilar(p.get("pecas", []))
		saida.append(c)
	return saida


## Só as peças cuja caixa passa na coluna (as outras dão "fora" em toda altura). A 1ª soma sempre.
static func _na_coluna(plano: Array, uv: Vector2) -> Array:
	var saida: Array = []
	var algum := false
	for i in plano.size():
		var c: Dictionary = plano[i]
		if (c.coluna as Rect2).has_point(uv):
			saida.append(c)
			if i == 0 or c.op == "somar":
				algum = true
		elif c.op == "cruzar":
			return []  # cruzar com nada = nada
	return saida if algum else []


static func _dentro(plano: Array, q: Vector3) -> bool:
	var tem := false
	for c: Dictionary in plano:
		var o := "somar" if int(c.i) == 0 else String(c.op)
		if o == "somar" and tem:
			continue
		if o != "somar" and not tem:
			continue
		var d := (c.caixa as AABB).has_point(q) and _na_peca(c, c.inv * q)
		match o:
			"somar":
				tem = d
			"subtrair":
				tem = not d
			"cruzar":
				tem = d
	return tem


static func _na_peca(c: Dictionary, q: Vector3) -> bool:
	match String(c.tipo):
		"caixa":
			var m: Vector3 = c.meia
			return absf(q.x) <= m.x and absf(q.y) <= m.y and absf(q.z) <= m.z
		"cilindro", "cone", "prisma":
			var h := float(c.h)
			if absf(q.y) > h * 0.5:
				return false
			var r := lerpf(float(c.r0), float(c.r1), q.y / h + 0.5)
			return q.x * q.x + q.z * q.z <= r * r
		"esfera":
			return q.length_squared() <= float(c.r) * float(c.r)
		"extrusao":
			return absf(q.z) <= float(c.d) * 0.5 and _no_perfil(c.polis, Vector2(q.x, q.y))
		"torno":
			return _no_perfil(c.polis, Vector2(Vector2(q.x, q.z).length(), q.y))
		"varredura":
			var cam: PackedVector2Array = c.caminho
			var p2 := Vector2(q.x, q.z)
			var melhor := INF
			for i in cam.size() - 1:
				melhor = minf(melhor, p2.distance_to(Geometry2D.get_closest_point_to_segment(p2, cam[i], cam[i + 1])))
			return _no_perfil(c.polis, Vector2(melhor, q.y)) or _no_perfil(c.polis, Vector2(-melhor, q.y))
		"grupo":
			return _dentro(c.dentro, q)
	return false


static func _no_perfil(polis: Array, q: Vector2) -> bool:
	var fora := false
	for pl: Dictionary in polis:
		if Geometry2D.is_point_in_polygon(q, pl.pontos):
			if pl.buraco:
				return false
			fora = true
	return fora


# ------------------------------------------------------------------ saída
## Bordas entre colunas que barram e as livres, juntadas em linhas retas (mesma altura).
static func _bordas(barra: Dictionary, o: Vector2, cel: float) -> Array:
	var saida: Array = []
	var chaves := barra.keys()
	chaves.sort()  # por i e depois j: as bordas de u crescem em j
	for k: Vector2i in chaves:
		var h: Vector2 = barra[k]
		for viz: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
			if barra.has(k + viz):
				continue
			var a: Vector2
			var b: Vector2
			if viz.x != 0:
				var x := o.x + (k.x + maxi(viz.x, 0)) * cel
				a = Vector2(x, o.y + k.y * cel)
				b = Vector2(x, o.y + (k.y + 1) * cel)
			else:
				var y := o.y + (k.y + maxi(viz.y, 0)) * cel
				a = Vector2(o.x + k.x * cel, y)
				b = Vector2(o.x + (k.x + 1) * cel, y)
			saida.append({"a": a, "b": b, "y0": snappedf(h.x, 0.01), "y1": snappedf(h.y, 0.01)})
	return _juntar(saida)


## Junta bordas que continuam na mesma reta e na mesma altura (todas vão do menor para o maior).
static func _juntar(bordas: Array) -> Array:
	var retas := {}  ## "eixo|linha|y0|y1" -> [bordas]
	for e in bordas:
		var em_x := is_equal_approx((e.a as Vector2).y, (e.b as Vector2).y)
		var ch := "%s|%s|%s|%s" % [em_x, snappedf((e.a as Vector2).y if em_x else (e.a as Vector2).x, 0.001), e.y0, e.y1]
		retas.get_or_add(ch, []).append(e)
	var saida: Array = []
	for ch: String in retas:
		var lista: Array = retas[ch]
		var em_x := ch.begins_with("true")
		lista.sort_custom(func(p: Dictionary, q: Dictionary) -> bool:
			return (p.a as Vector2).x < (q.a as Vector2).x if em_x else (p.a as Vector2).y < (q.a as Vector2).y)
		var atual: Dictionary = (lista[0] as Dictionary).duplicate()
		for k in range(1, lista.size()):
			var e: Dictionary = lista[k]
			if (e.a as Vector2).is_equal_approx(atual.b):
				atual.b = e.b
			else:
				saida.append(atual)
				atual = e.duplicate()
		saida.append(atual)
	return saida


## Tampos em retângulos: corridas na mesma linha com a mesma altura, depois linhas iguais seguidas.
static func _tampos(tops: Dictionary, o: Vector2, cel: float) -> Array:
	var corridas := {}  ## j -> [[i0, i1, y]]
	var chaves := tops.keys()
	chaves.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	for k: Vector2i in chaves:
		var y := snappedf(float(tops[k]), 0.05)
		var lista: Array = corridas.get_or_add(k.y, [])
		if not lista.is_empty() and int(lista[-1][1]) == k.x - 1 and is_equal_approx(float(lista[-1][2]), y):
			lista[-1][1] = k.x
		else:
			lista.append([k.x, k.x, y])
	var abertos := {}  ## "i0|i1|y" -> [j0, j1]
	var saida: Array = []
	var linhas := corridas.keys()
	linhas.sort()
	for j: int in linhas:
		for r: Array in corridas[j]:
			var ch := "%s|%s|%s" % r
			var ab: Variant = abertos.get(ch)
			if ab != null and int(ab[1]) == j - 1:
				ab[1] = j
			else:
				if ab != null:
					saida.append(_retangulo(ch, ab, o, cel))
				abertos[ch] = [j, j]
	for ch: String in abertos:
		saida.append(_retangulo(ch, abertos[ch], o, cel))
	return saida


static func _retangulo(ch: String, jj: Array, o: Vector2, cel: float) -> Dictionary:
	var p := ch.split("|")
	var i0 := int(p[0])
	var i1 := int(p[1])
	var a := o + Vector2(i0, int(jj[0])) * cel
	var b := o + Vector2(i1 + 1, int(jj[1]) + 1) * cel
	return {"centro": (a + b) * 0.5, "meia": (b - a) * 0.5, "y": float(p[2])}
