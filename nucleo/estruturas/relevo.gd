class_name Relevo
extends RefCounted
## Chão irregular de um andar (caverna): alturas numa grade em espaço local da construção, somadas à cota
## do andar. Sem relevo, o chão é plano na cota. Dados puros: ler, consultar, pincelar e gravar.
##
## Receita (no andar): "relevo": {origem: [x, z] (m, local), lado_m (padrão LADO), nx, nz (pontos),
##   alturas: base64 de int16 em cm (nx × nz, linha a linha)}.
## Fora da grade a altura é 0 (a cota do andar). A grade cresce sozinha quando o pincel passa da borda.

const LADO := 0.5
const MAX_CM := 32000
const PINCEIS := ["subir", "descer", "alisar", "nivelar"]

var origem := Vector2.ZERO
var lado := LADO
var nx := 0
var nz := 0
var h := PackedFloat32Array()  ## m, nx × nz


static func de(A: Dictionary) -> Relevo:
	var r := Relevo.new()
	var d = A.get("relevo")
	if typeof(d) != TYPE_DICTIONARY:
		return r
	var o: Array = d.get("origem", [0, 0])
	r.origem = Vector2(float(o[0]), float(o[1])) if o.size() >= 2 else Vector2.ZERO
	r.lado = maxf(0.1, float(d.get("lado_m", LADO)))
	r.nx = int(d.get("nx", 0))
	r.nz = int(d.get("nz", 0))
	var raw := Marshalls.base64_to_raw(String(d.get("alturas", "")))
	if r.nx <= 0 or r.nz <= 0 or raw.size() != r.nx * r.nz * 2:
		r.nx = 0
		r.nz = 0
		return r
	r.h.resize(r.nx * r.nz)
	for i in r.h.size():
		r.h[i] = raw.decode_s16(i * 2) / 100.0
	return r


func vazio() -> bool:
	return nx == 0 or nz == 0


## O dicionário da receita (vazio = {}: sem relevo).
func para_receita() -> Dictionary:
	if vazio():
		return {}
	var tudo_zero := true
	var raw := PackedByteArray()
	raw.resize(h.size() * 2)
	for i in h.size():
		var cm := clampi(roundi(h[i] * 100.0), -MAX_CM, MAX_CM)
		if cm != 0:
			tudo_zero = false
		raw.encode_s16(i * 2, cm)
	if tudo_zero:
		return {}
	var d := {"origem": [snappedf(origem.x, 0.001), snappedf(origem.y, 0.001)], "nx": nx, "nz": nz, "alturas": Marshalls.raw_to_base64(raw)}
	if not is_equal_approx(lado, LADO):
		d["lado_m"] = lado
	return d


func ponto(i: int, j: int) -> float:
	if i < 0 or j < 0 or i >= nx or j >= nz:
		return 0.0
	return h[j * nx + i]


## Altura (m, acima da cota do andar) no ponto local p: bilinear na grade; 0 fora dela.
func altura_em(p: Vector2) -> float:
	if vazio():
		return 0.0
	var q := (p - origem) / lado
	var i := floori(q.x)
	var j := floori(q.y)
	var fx := q.x - i
	var fz := q.y - j
	var a := lerpf(ponto(i, j), ponto(i + 1, j), fx)
	var b := lerpf(ponto(i, j + 1), ponto(i + 1, j + 1), fx)
	return lerpf(a, b, fz)


## Menor e maior altura da grade (0 entra: fora da grade o chão fica na cota).
func faixa() -> Vector2:
	var lo := 0.0
	var hi := 0.0
	for v in h:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	return Vector2(lo, hi)


## Faz a grade cobrir o retângulo (local), guardando as alturas que já existem.
func cobrir(r: Rect2) -> void:
	var i0 := floori((r.position.x - origem.x) / lado) if not vazio() else 0
	var j0 := floori((r.position.y - origem.y) / lado) if not vazio() else 0
	if vazio():
		origem = Vector2(floorf(r.position.x / lado) * lado, floorf(r.position.y / lado) * lado)
		i0 = 0
		j0 = 0
	var i1 := ceili((r.end.x - origem.x) / lado)
	var j1 := ceili((r.end.y - origem.y) / lado)
	var ni0 := mini(0, i0)
	var nj0 := mini(0, j0)
	var ni1 := maxi(nx - 1, i1)
	var nj1 := maxi(nz - 1, j1)
	var novo_nx := ni1 - ni0 + 1
	var novo_nz := nj1 - nj0 + 1
	if novo_nx == nx and novo_nz == nz and ni0 == 0 and nj0 == 0:
		return
	var nh := PackedFloat32Array()
	nh.resize(novo_nx * novo_nz)
	for j in nz:
		for i in nx:
			nh[(j - nj0) * novo_nx + (i - ni0)] = h[j * nx + i]
	origem += Vector2(ni0, nj0) * lado
	nx = novo_nx
	nz = novo_nz
	h = nh


## Pincel no ponto local c, raio r (m). forca em m por toque (subir/descer) ou 0..1 (alisar/nivelar).
## alvo = altura do nivelar. Devolve se mudou algo.
func pincel(tipo: String, c: Vector2, r: float, forca: float, alvo := 0.0) -> bool:
	if not tipo in PINCEIS or r <= 0.0:
		return false
	cobrir(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0))
	var antes := h.duplicate()
	var mudou := false
	var i0 := maxi(0, floori((c.x - r - origem.x) / lado))
	var j0 := maxi(0, floori((c.y - r - origem.y) / lado))
	var i1 := mini(nx - 1, ceili((c.x + r - origem.x) / lado))
	var j1 := mini(nz - 1, ceili((c.y + r - origem.y) / lado))
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var p := origem + Vector2(i, j) * lado
			var d := p.distance_to(c)
			if d > r:
				continue
			var peso := _suave(1.0 - d / r)
			var k := j * nx + i
			var v := antes[k]
			match tipo:
				"subir":
					v += forca * peso
				"descer":
					v -= forca * peso
				"alisar":
					var soma := 0.0
					for dj in [-1, 0, 1]:
						for di in [-1, 0, 1]:
							var ii := clampi(i + di, 0, nx - 1)
							var jj := clampi(j + dj, 0, nz - 1)
							soma += antes[jj * nx + ii]
					v = lerpf(v, soma / 9.0, clampf(forca, 0.0, 1.0) * peso)
				"nivelar":
					v = lerpf(v, alvo, clampf(forca, 0.0, 1.0) * peso)
			v = snappedf(v, 0.01)
			if not is_equal_approx(v, antes[k]):
				h[k] = v
				mudou = true
	return mudou


## Rampa do ponto a (altura ha) ao ponto b (altura hb), com largura (m): o chão na faixa vira o plano entre os dois.
func rampa(a: Vector2, b: Vector2, ha: float, hb: float, largura: float) -> bool:
	var L := a.distance_to(b)
	if L < 0.01:
		return false
	var meia := largura * 0.5
	var caixa := Rect2(a, Vector2.ZERO).expand(b).grow(meia + lado)
	cobrir(caixa)
	var mudou := false
	var u := (b - a) / L
	for j in nz:
		for i in nx:
			var p := origem + Vector2(i, j) * lado
			if not caixa.has_point(p):
				continue
			var s := (p - a).dot(u)
			var lateral := absf((p - a).cross(u))
			if s < -lado or s > L + lado or lateral > meia:
				continue
			var v := snappedf(lerpf(ha, hb, clampf(s / L, 0.0, 1.0)), 0.01)
			var k := j * nx + i
			if not is_equal_approx(v, h[k]):
				h[k] = v
				mudou = true
	return mudou


static func _suave(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
