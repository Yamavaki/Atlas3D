class_name Planta
extends RefCounted
## A planta lógica de um andar, calculada da receita (nada disto é gravado).
## Entrada: o dicionário do andar. Saída: pontos dos nós, emendas das paredes e os cômodos achados sozinhos.
##
## Cômodo = face fechada do grafo de paredes. Na receita, "comodos" guarda só o que o mestre mudou
## (piso, teto, tipo, nome), preso ao cômodo por um ponto de dentro ("ponto"). Cômodo sem registro
## usa o padrão do andar (piso_padrao, teto_padrao).

const PISO_PADRAO := "piso"
const TETO_PADRAO := "teto"


## Devolve {nos: {id: Vector2}, trechos: {id: dicionário}, emendas: (ver Emendas), faces: [...],
##          comodos: [{id, registro, piso, teto, contorno, furos, nos, area}]}.
## id do cômodo: o id do registro, ou "f<n>" quando ainda não tem registro.
static func do_andar(andar: Dictionary) -> Dictionary:
	var nos := pontos(andar)
	var trechos := {}
	for t in andar.get("trechos", []):
		trechos[String(t.get("id", ""))] = t
	var faces := faces_do_andar(andar, nos)
	var dono := registros_por_face(andar, faces)
	var comodos: Array = []
	for i in faces.size():
		var f: Dictionary = faces[i]
		var reg: Dictionary = dono.get(i, {})
		comodos.append({
			"id": String(reg.get("id", "f%d" % i)),
			"registro": not reg.is_empty(),
			"piso": String(reg.get("piso", andar.get("piso_padrao", PISO_PADRAO))),
			"teto": String(reg.get("teto", andar.get("teto_padrao", TETO_PADRAO))),
			"vazio": bool(reg.get("vazio", false)),
			"descoberto": bool(reg.get("descoberto", false)),
			"contorno": f.pontos,
			"furos": _furos(faces, i),
			"nos": f.nos,
			"area": f.area,
		})
	return {
		"nos": nos,
		"trechos": trechos,
		"emendas": Emendas.calcular(nos, andar.get("trechos", [])),
		"faces": faces,
		"comodos": comodos,
	}


static func pontos(andar: Dictionary) -> Dictionary:
	var nos := {}
	for n in andar.get("nos", []):
		var p: Array = n.get("p", [0, 0])
		nos[String(n.get("id", ""))] = Vector2(float(p[0]), float(p[1]))
	return nos


## Faces fechadas (maior primeiro), com o contorno limpo de pontas de paredes soltas.
static func faces_do_andar(andar: Dictionary, nos := {}) -> Array:
	if nos.is_empty():
		nos = pontos(andar)
	var ligacoes: Array = []
	for t in andar.get("trechos", []):
		ligacoes.append([String(t.get("de", "")), String(t.get("para", ""))])
	var saida: Array = []
	for f in GrafoPlanar.faces(nos, ligacoes):
		var limpo := limpa_contorno(f.pontos, f.nos)
		if limpo.pontos.size() >= 3 and Vetor2D.area(limpo.pontos) > 1e-6:
			saida.append({"nos": limpo.nos, "pontos": limpo.pontos, "area": Vetor2D.area(limpo.pontos)})
	saida.sort_custom(func(p, q): return p.area > q.area)
	return saida


## Índice da menor face que contém o ponto, ou -1.
static func indice_da_face(faces: Array, p: Vector2) -> int:
	var melhor := -1
	for i in faces.size():
		if Vetor2D.dentro(faces[i].pontos, p) and (melhor < 0 or faces[i].area < faces[melhor].area):
			melhor = i
	return melhor


## {índice da face: registro}. Se dois registros caem na mesma face, vale o primeiro da lista.
static func registros_por_face(andar: Dictionary, faces: Array) -> Dictionary:
	var dono := {}
	for q in andar.get("comodos", []):
		var pt: Array = q.get("ponto", [0, 0])
		var i := indice_da_face(faces, Vector2(float(pt[0]), float(pt[1])))
		if i >= 0 and not dono.has(i):
			dono[i] = q
	return dono


## Um ponto bem dentro do polígono (centro do maior triângulo).
static func ponto_interno(P: PackedVector2Array) -> Vector2:
	var tri := Geometry2D.triangulate_polygon(P)
	var melhor := Vector2.ZERO
	var maior := -1.0
	for i in range(0, tri.size(), 3):
		var a := P[tri[i]]
		var b := P[tri[i + 1]]
		var c := P[tri[i + 2]]
		var ar := absf((b - a).cross(c - a))
		if ar > maior:
			maior = ar
			melhor = (a + b + c) / 3.0
	if maior < 0.0 and not P.is_empty():
		for p in P:
			melhor += p
		melhor /= P.size()
	return melhor


## Tira as idas e voltas de paredes soltas (A, B, A) e pontos repetidos do contorno.
static func limpa_contorno(P: PackedVector2Array, ids: Array) -> Dictionary:
	var pts: Array = Array(P)
	var nos: Array = ids.duplicate()
	var mudou := true
	while mudou and pts.size() >= 3:
		mudou = false
		var n := pts.size()
		for i in n:
			var ant: Vector2 = pts[(i - 1 + n) % n]
			var prox: Vector2 = pts[(i + 1) % n]
			if pts[i].distance_to(prox) < 1e-6:
				pts.remove_at(i)
				nos.remove_at(i)
				mudou = true
				break
			if ant.distance_to(prox) < 1e-6:
				# ponta: tira o ponto e um dos repetidos
				var j := (i + 1) % n
				var maior := maxi(i, j)
				var menor := mini(i, j)
				pts.remove_at(maior)
				nos.remove_at(maior)
				pts.remove_at(menor)
				nos.remove_at(menor)
				mudou = true
				break
	return {"pontos": PackedVector2Array(pts), "nos": nos}


## Faces de outros grupos de paredes que ficam dentro desta (ilhas): o piso tem de ter furo ali.
static func _furos(faces: Array, i: int) -> Array:
	var f: Dictionary = faces[i]
	var meus := {}
	for id in f.nos:
		meus[id] = true
	var saida: Array = []
	for j in faces.size():
		if j == i or faces[j].area >= f.area:
			continue
		var g: Dictionary = faces[j]
		var vizinha := false
		for id in g.nos:
			if meus.has(id):
				vizinha = true
				break
		if vizinha:
			continue
		if Vetor2D.dentro(f.pontos, ponto_interno(g.pontos)):
			saida.append(g.pontos)
	return saida
