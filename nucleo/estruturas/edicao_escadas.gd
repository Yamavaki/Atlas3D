class_name EdicaoEscadas
extends RefCounted
## Escadas: ligam um andar ao de cima. Ficam na lista "escadas" do andar de baixo.
## Entrada: a receita e o caminho do andar de baixo. Saída: {ops, nome, andar} (igual às outras edições)
## e consultas de forma (linha, contorno, degraus) para a malha, os bloqueios e o caminho.
##
## Dois tipos cobrem os casos do plano:
##   "linha"   : uma linha de 2 pontos (reta), 3 (em L), 4 (em U) ou mais; sobe por igual ao longo
##               do comprimento e cada curva vira um patamar. Escada externa e de mão são linhas também
##               (de mão = largura pequena e "mao": true, mais íngreme).
##   "caracol" : centro, raio, ângulo de começo e quanto gira (graus; negativo = horário).
## A escada chega no andar "ate" (id). Sem "ate": o andar logo acima. No andar de cima, o contorno
## da escada vira um buraco no piso (a malha corta; o caminho não pisa ali).

const LARGURA := 1.0
const ESPELHO := 0.18  ## altura máxima de um degrau (m)
const ESPELHO_MAO := 0.3
const RAIO_CARACOL := 1.0
const GIRO_CARACOL := 360.0
const TIPOS := ["linha", "caracol"]


# ------------------------------------------------------------------ edição
## Escada em linha pelos pontos (espaço da construção), do pé até a chegada. opc: largura_m, mao, material.
static func por_linha(dados: Dictionary, cam: Array, pontos: Array, opc := {}) -> Dictionary:
	var lp: Array = []
	for p in pontos:
		var v: Vector2 = p
		if lp.is_empty() or v.distance_to(_v(lp[-1])) > 0.05:
			lp.append([snappedf(v.x, 0.0001), snappedf(v.y, 0.0001)])
	if lp.size() < 2:
		return _vazio()
	var esc := {"id": "", "tipo": "linha", "pontos": lp, "largura_m": float(opc.get("largura_m", LARGURA))}
	for k in ["mao", "material", "ate"]:
		if opc.has(k):
			esc[k] = opc[k]
	return _cria(dados, cam, esc, "Pôr escada")


## Escada caracol com centro c (espaço da construção). opc: raio_m, inicio_graus, giro_graus, material.
static func por_caracol(dados: Dictionary, cam: Array, c: Vector2, opc := {}) -> Dictionary:
	var esc := {
		"id": "", "tipo": "caracol", "centro": [snappedf(c.x, 0.0001), snappedf(c.y, 0.0001)],
		"raio_m": float(opc.get("raio_m", RAIO_CARACOL)), "inicio_graus": float(opc.get("inicio_graus", 0.0)),
		"giro_graus": float(opc.get("giro_graus", GIRO_CARACOL)),
	}
	for k in ["material", "ate"]:
		if opc.has(k):
			esc[k] = opc[k]
	return _cria(dados, cam, esc, "Pôr escada caracol")


static func _cria(dados: Dictionary, cam: Array, esc: Dictionary, nome: String) -> Dictionary:
	var A = Receita.resolver(dados, cam)
	if typeof(A) != TYPE_DICTIONARY:
		return _vazio()
	if destino(dados, cam, esc).is_empty():
		return _vazio()  # sem andar em cima não há para onde subir
	esc.id = Receita.novo_id(dados, "e")
	var ops: Array = []
	if not A.has("escadas"):
		ops.append(Operacoes.muda(dados, cam, {"escadas": []}))
	ops.append(Operacoes.cria(cam + ["escadas"], esc))
	return {"ops": ops, "nome": nome, "andar": cam}


static func apagar(dados: Dictionary, cam: Array, id: String) -> Dictionary:
	var op := Operacoes.apaga(dados, cam + ["escadas"], id)
	return {"ops": [op] if not op.is_empty() else [], "nome": "Apagar escada", "andar": cam}


static func mudar(dados: Dictionary, cam: Array, id: String, campos: Dictionary) -> Dictionary:
	var op := Operacoes.muda(dados, cam + ["escadas", id], campos)
	return {"ops": [op] if not op.is_empty() else [], "nome": "Mudar escada", "andar": cam, "junta": "escada:%s:%s" % [id, ",".join(campos.keys())]}


## A escada debaixo do ponto p (dentro do contorno), ou {}.
static func escada_em(andar_d: Dictionary, p: Vector2) -> Dictionary:
	for esc in andar_d.get("escadas", []):
		for P in contorno(esc):
			if Geometry2D.is_point_in_polygon(p, P):
				return esc
	return {}


# ------------------------------------------------------------------ forma
## O andar (dicionário) onde a escada chega, ou {}.
static func destino(dados: Dictionary, cam: Array, esc: Dictionary) -> Dictionary:
	var c = Receita.resolver(dados, cam.slice(0, 2))
	var a = Receita.resolver(dados, cam)
	if typeof(c) != TYPE_DICTIONARY or typeof(a) != TYPE_DICTIONARY:
		return {}
	return chegada(c, a, esc)


## O mesmo, direto da construção: o andar "ate" ou o primeiro acima do andar da escada.
static func chegada(construcao: Dictionary, andar_d: Dictionary, esc: Dictionary) -> Dictionary:
	var ate := String(esc.get("ate", ""))
	var cota := float(andar_d.get("cota_m", 0))
	var melhor := {}
	for b in construcao.get("andares", []):
		if ate != "":
			if String(b.get("id", "")) == ate:
				return b
		elif float(b.get("cota_m", 0)) > cota + 0.01 and (melhor.is_empty() or float(b.cota_m) < float(melhor.cota_m)):
			melhor = b
	return melhor


## Altura que a escada sobe (0 se não chega em lugar nenhum).
static func altura(construcao: Dictionary, andar_d: Dictionary, esc: Dictionary) -> float:
	var b := chegada(construcao, andar_d, esc)
	return float(b.cota_m) - float(andar_d.get("cota_m", 0)) if not b.is_empty() else 0.0


## Linha do meio (espaço da construção), do pé até a chegada. Caracol: arco de 24 pontos por volta.
static func linha(esc: Dictionary) -> PackedVector2Array:
	var saida := PackedVector2Array()
	if String(esc.get("tipo", "linha")) == "caracol":
		var c := _v(esc.get("centro", [0, 0]))
		var r := float(esc.get("raio_m", RAIO_CARACOL)) * 0.5
		var a0 := deg_to_rad(float(esc.get("inicio_graus", 0)))
		var giro := deg_to_rad(float(esc.get("giro_graus", GIRO_CARACOL)))
		var n := maxi(4, ceili(absf(giro) / TAU * 24.0))
		for i in n + 1:
			saida.append(c + Vector2.from_angle(a0 + giro * i / n) * r)
		return saida
	for p in esc.get("pontos", []):
		saida.append(_v(p))
	return saida


## Contorno (um ou mais polígonos) que a escada ocupa no chão: é o buraco no piso de cima.
static func contorno(esc: Dictionary) -> Array:
	if String(esc.get("tipo", "linha")) == "caracol":
		var c := _v(esc.get("centro", [0, 0]))
		var r := float(esc.get("raio_m", RAIO_CARACOL))
		var P := PackedVector2Array()
		for i in 16:
			P.append(c + Vector2.from_angle(TAU * i / 16.0) * r)
		return [P]
	var L := linha(esc)
	if L.size() < 2:
		return []
	var meia := float(esc.get("largura_m", LARGURA)) * 0.5
	return Geometry2D.offset_polyline(L, meia, Geometry2D.JOIN_MITER, Geometry2D.END_BUTT)


## Degraus para subir "subida" m: [{a, b, c, d (cantos no chão), y0, y1}] do pé para cima.
## Linha: degraus retos; cada curva vira um patamar quadrado. Caracol: fatias em volta do centro.
static func degraus(esc: Dictionary, subida: float) -> Array:
	var saida: Array = []
	if subida <= 0.01:
		return saida
	var espelho := ESPELHO_MAO if bool(esc.get("mao", false)) else ESPELHO
	var n := maxi(1, ceili(subida / espelho - 1e-6))
	var h := subida / n
	if String(esc.get("tipo", "linha")) == "caracol":
		var c := _v(esc.get("centro", [0, 0]))
		var r := float(esc.get("raio_m", RAIO_CARACOL))
		var a0 := deg_to_rad(float(esc.get("inicio_graus", 0)))
		var giro := deg_to_rad(float(esc.get("giro_graus", GIRO_CARACOL)))
		var miolo := minf(0.12, r * 0.2)
		for i in n:
			var t0 := a0 + giro * i / n
			var t1 := a0 + giro * (i + 1) / n
			var u0 := Vector2.from_angle(t0)
			var u1 := Vector2.from_angle(t1)
			saida.append({"a": c + u0 * miolo, "b": c + u0 * r, "c": c + u1 * r, "d": c + u1 * miolo, "y0": h * i, "y1": h * (i + 1)})
		return saida
	var L := linha(esc)
	var meia := float(esc.get("largura_m", LARGURA)) * 0.5
	# comprimento útil: cada trecho perde meia largura em cada curva (o patamar fica com ela)
	var partes: Array = []
	var total := 0.0
	for i in L.size() - 1:
		var p := L[i]
		var q := L[i + 1]
		var u := (q - p).normalized()
		var s0 := meia if i > 0 else 0.0
		var s1 := p.distance_to(q) - (meia if i < L.size() - 2 else 0.0)
		if s1 > s0:
			partes.append({"p": p + u * s0, "u": u, "comp": s1 - s0})
			total += s1 - s0
	if total < 0.01:
		return saida
	# degraus distribuídos pelo comprimento; o patamar da curva fica na altura em que o lance chegou
	var feitos := 0
	var andado := 0.0
	for k in partes.size():
		var pt: Dictionary = partes[k]
		var u: Vector2 = pt.u
		var nE := Vector2(-u.y, u.x) * meia
		var nk := n - feitos if k == partes.size() - 1 else roundi(n * (andado + pt.comp) / total) - feitos
		nk = maxi(nk, 0)
		for j in nk:
			var s0: float = pt.comp * j / nk
			var s1: float = pt.comp * (j + 1) / nk
			var p0: Vector2 = pt.p + u * s0
			var p1: Vector2 = pt.p + u * s1
			saida.append({"a": p0 - nE, "b": p0 + nE, "c": p1 + nE, "d": p1 - nE, "y0": h * feitos, "y1": h * (feitos + 1)})
			feitos += 1
		andado += pt.comp
		if k < partes.size() - 1:
			var canto := L[k + 1]
			var u2: Vector2 = partes[k + 1].u
			var nE2 := Vector2(-u2.y, u2.x) * meia
			var patamar := PackedVector2Array([canto - u * meia - nE, canto - u * meia + nE, canto + u * meia + nE, canto + u * meia - nE])
			var outro := PackedVector2Array([canto - u2 * meia - nE2, canto - u2 * meia + nE2, canto + u2 * meia + nE2, canto + u2 * meia - nE2])
			var juntos := Geometry2D.intersect_polygons(patamar, outro)
			var quad: PackedVector2Array = juntos[0] if not juntos.is_empty() else patamar
			saida.append({"poligono": quad, "y0": 0.0, "y1": h * feitos})
	return saida


## Ponto de entrada (no pé, um pouco antes do primeiro degrau) e de saída (depois do último),
## no espaço da construção, e o comprimento andado: {pe, topo, comp}.
static func pontas(esc: Dictionary, folga := 0.5) -> Dictionary:
	var L := linha(esc)
	if L.size() < 2:
		return {}
	var u0 := (L[1] - L[0]).normalized()
	var u1 := (L[-1] - L[-2]).normalized()
	if String(esc.get("tipo", "linha")) == "caracol":
		# no caracol se entra e sai pela borda, na direção do primeiro e do último degrau
		var c := _v(esc.get("centro", [0, 0]))
		var r := float(esc.get("raio_m", RAIO_CARACOL))
		var a0 := deg_to_rad(float(esc.get("inicio_graus", 0)))
		var a1 := a0 + deg_to_rad(float(esc.get("giro_graus", GIRO_CARACOL)))
		return {"pe": c + Vector2.from_angle(a0) * (r + folga), "topo": c + Vector2.from_angle(a1) * (r + folga), "comp": Vetor2D.comprimento(L)}
	return {"pe": L[0] - u0 * folga, "topo": L[-1] + u1 * folga, "comp": Vetor2D.comprimento(L)}


static func _v(p: Variant) -> Vector2:
	return Vector2(float(p[0]), float(p[1]))


static func _vazio() -> Dictionary:
	return {"ops": [], "nome": "", "andar": []}
