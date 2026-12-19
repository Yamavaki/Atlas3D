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
const PASSOS_GRAFO := 8  ## pedacinhos por quarto de círculo nas contas do jogo (cômodos, caminho, visão)
const PEDACO_GRAFO_M := 1.0  ## e no máximo 1 m cada (curva grande e aberta)
const FOLGA_ABERTURA := 0.1  ## a corda que leva uma porta/janela numa curva tem a largura dela mais isto


## Parede curva (trecho com curva_m) entra como uma linha de trechos retos (ver expandir): nos e trechos
## trazem os pedacinhos (id "<trecho>~<n>"); o "pai" de cada pedacinho é o trecho da receita.
## Devolve {nos: {id: Vector2}, trechos: {id: dicionário}, emendas: (ver Emendas), faces: [...],
##          comodos: [{id, registro, piso, teto, teto_m, contorno, furos, nos, area}]}.
## id do cômodo: o id do registro, ou "f<n>" quando ainda não tem registro.
static func do_andar(andar_receita: Dictionary, passos_quarto := PASSOS_GRAFO) -> Dictionary:
	var andar := expandir(andar_receita, passos_quarto)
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
			"teto_m": float(reg.get("teto_m", 0.0)) if reg.get("teto_m") != null else 0.0,  ## caverna (0 = padrão)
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
## Paredes curvas entram pelos pedacinhos (o contorno segue a curva); "nos" traz só os nós da receita.
static func faces_do_andar(andar_receita: Dictionary, nos := {}) -> Array:
	var andar := expandir(andar_receita)
	if nos.is_empty() or andar != andar_receita:
		nos = pontos(andar)
	var ligacoes: Array = []
	for t in andar.get("trechos", []):
		ligacoes.append([String(t.get("de", "")), String(t.get("para", ""))])
	var saida: Array = []
	for f in GrafoPlanar.faces(nos, ligacoes):
		var limpo := limpa_contorno(f.pontos, f.nos)
		if limpo.pontos.size() >= 3 and Vetor2D.area(limpo.pontos) > 1e-6:
			var reais: Array = limpo.nos.filter(func(id): return not String(id).contains("~"))
			saida.append({"nos": reais, "pontos": limpo.pontos, "area": Vetor2D.area(limpo.pontos)})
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


# ------------------------------------------------------------------ paredes curvas
## Tem parede curva no andar?
static func tem_curva(andar: Dictionary) -> bool:
	for t in andar.get("trechos", []):
		if absf(float(t.get("curva_m", 0.0))) >= Arco.RETA:
			return true
	return false


## O andar com cada parede curva trocada por trechos retos ao longo do arco (cópia; a receita não muda).
## Os nós do meio têm id "<trecho>~<n>" e os trechos "<trecho>~<n>", com "pai" = id do trecho da receita
## e os mesmos campos dele (espessura, materiais, perfil, altura). passos_quarto = pedacinhos por 90°
## (pedaco_m = comprimento máximo de cada um). Porta ou janela numa curva ganha um trecho reto só dela
## (a corda do vão, FOLGA_ABERTURA maior que ela), com a abertura no meio. Abertura que não cabe sai.
## Sem parede curva devolve o próprio andar.
static func expandir(andar: Dictionary, passos_quarto := PASSOS_GRAFO, pedaco_m := PEDACO_GRAFO_M) -> Dictionary:
	if not tem_curva(andar):
		return andar
	var nos := pontos(andar)
	var por_trecho := {}
	for ab in andar.get("aberturas", []):
		var tid := String(ab.get("trecho", ""))
		if not por_trecho.has(tid):
			por_trecho[tid] = []
		por_trecho[tid].append(ab)
	var nos_l: Array = andar.get("nos", []).duplicate()
	var tr_l: Array = []
	var ab_l: Array = []
	for t in andar.get("trechos", []):
		var tid := String(t.get("id", ""))
		var de := String(t.get("de", ""))
		var para := String(t.get("para", ""))
		var f := float(t.get("curva_m", 0.0))
		if absf(f) < Arco.RETA or not nos.has(de) or not nos.has(para):
			tr_l.append(t)
			ab_l.append_array(por_trecho.get(tid, []))
			continue
		var a: Vector2 = nos[de]
		var b: Vector2 = nos[para]
		var k := Arco.circulo(a, b, f)
		if k.is_empty():
			tr_l.append(t)
			ab_l.append_array(por_trecho.get(tid, []))
			continue
		var L := Arco.comprimento(a, b, f)
		var R := float(k.raio)
		# vãos das aberturas, em fração do comprimento: [t0, t1, abertura]
		var vaos: Array = []
		var lista: Array = por_trecho.get(tid, []).duplicate()
		lista.sort_custom(func(x, y): return float(x.get("d", 0)) < float(y.get("d", 0)))
		var fim := 0.0
		for ab in lista:
			var corda := float(ab.get("largura_m", 1.0)) + FOLGA_ABERTURA
			if corda >= 2.0 * R:
				continue
			var s_arco := 2.0 * R * asin(corda / (2.0 * R))
			var d := float(ab.get("d", 0))
			var t0 := (d - s_arco * 0.5) / L
			var t1 := (d + s_arco * 0.5) / L
			if t0 < 0.0 or t1 > 1.0 or t0 < fim:
				continue
			vaos.append([t0, t1, ab])
			fim = t1
		# cortes: os pedacinhos (pelo ângulo e pelo comprimento), menos o miolo dos vãos, mais as bordas deles
		var n := maxi(ceili(absf(float(k.varredura)) / (PI * 0.5) * passos_quarto - 1e-6), ceili(L / pedaco_m - 1e-6))
		n = maxi(n, 1)
		var cortes: Array[float] = []
		for i in n + 1:
			var ti := float(i) / n
			var livre := true
			for v in vaos:
				if ti > float(v[0]) - 0.25 / n and ti < float(v[1]) + 0.25 / n:
					livre = false
					break
			if livre or i == 0 or i == n:
				cortes.append(ti)
		for v in vaos:
			cortes.append(float(v[0]))
			cortes.append(float(v[1]))
		cortes.sort()
		var limpos: Array[float] = []
		for ti in cortes:
			if limpos.is_empty() or ti - limpos[-1] > 1e-5:
				limpos.append(ti)
		limpos[0] = 0.0
		limpos[-1] = 1.0
		var centro: Vector2 = Arco.circulo(a, b, f).get("centro", (a + b) * 0.5)
		var ids: Array[String] = [de]
		for i in range(1, limpos.size() - 1):
			var p := Arco.ponto(a, b, f, limpos[i])
			var id_no := "%s~%d" % [tid, i]
			nos_l.append({"id": id_no, "p": [p.x, p.y]})
			ids.append(id_no)
		ids.append(para)
		for i in limpos.size() - 1:
			var sub: Dictionary = t.duplicate()
			sub.erase("curva_m")
			sub["id"] = "%s~%d" % [tid, i]
			sub["de"] = ids[i]
			sub["para"] = ids[i + 1]
			sub["pai"] = tid
			sub["s0_m"] = limpos[i] * L  # onde o pedacinho começa, ao longo da parede (ameias, balaústres)
			sub["comp_pai_m"] = L
			sub["centro"] = centro  # luz lisa na malha (normal pelo raio) e emendas sem risco
			tr_l.append(sub)
			for v in vaos:
				if absf(float(v[0]) - limpos[i]) < 1e-5 and absf(float(v[1]) - limpos[i + 1]) < 1e-5:
					var ab2: Dictionary = (v[2] as Dictionary).duplicate()
					ab2["trecho"] = sub.id
					ab2["d"] = Arco.ponto(a, b, f, limpos[i]).distance_to(Arco.ponto(a, b, f, limpos[i + 1])) * 0.5
					ab_l.append(ab2)
	var saida := andar.duplicate()
	saida["nos"] = nos_l
	saida["trechos"] = tr_l
	saida["aberturas"] = ab_l
	return saida
