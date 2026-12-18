class_name MalhaEstrutura
extends RefCounted
## Transforma uma construção da receita (andares com nós e trechos de parede) em malhas 3D.
## Entrada: dicionário da construção, materiais por nome, tamanho do pedaço (m) e material padrão.
## Saída: {no: Node3D, pecas: número de superfícies (= chamadas de desenho), folhas: {id da abertura: Node3D}}.
## As folhas de porta e janela são nós à parte, com o pivô na dobradiça: quem abre e fecha é o estado do jogo.
##
## Cada andar vira poucas malhas: paredes, pisos e tetos são juntados por pedaço do mapa e por material
## (uma superfície por material em cada pedaço). Pedaço pequeno = cada malha recebe só as luzes perto
## dela, o que importa no Compatibility (limite de luzes por malha). A malha é gerada por código,
## sem CSG: as emendas vêm de Emendas e o piso de cada cômodo vem da Planta.

const PISO_Y := 0.0
const FOLHA_ESPESSURA := 0.05

## Índice da parede dos triângulos que saem agora (vai no UV2.x; 0 = nunca é cortado pelo recorte das
## paredes: piso, pilar, telhado; -1 = escada). Quem dá os índices é o RecorteParedes passado em construir.
static var _indice := 0
static var _centro: Variant = null  ## centro do círculo da parede curva que está sendo feita (normal pelo raio)
static var _reg: RecorteParedes
static var _mat_porta: StandardMaterial3D
static var _mat_vidro: StandardMaterial3D
const SOBRA := 0.6


static func construir(c: Dictionary, mats: Dictionary, pedaco_m: float, mat_padrao: Material = null, faixas_telhado := Telhado.FAIXAS, recorte: RecorteParedes = null, passos_curva := Arco.PASSOS_QUARTO) -> Dictionary:
	_reg = recorte
	_indice = 0
	var raiz := Node3D.new()
	raiz.name = String(c.get("id", "construcao"))
	var pos: Array = c.get("pos", [0, 0, 0])
	raiz.position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
	raiz.rotation_degrees.y = float(c.get("giro", 0))
	var pecas := 0
	var folhas := {}
	var cotas: Array = c.get("andares", []).map(func(x): return float(x.get("cota_m", 0)))
	for a_receita in c.get("andares", []):
		# parede curva: pedacinhos retos na resolução do nível gráfico
		var a := Planta.expandir(a_receita, passos_curva, INF)
		var no_andar := Node3D.new()
		no_andar.name = "Andar_%s" % a.get("id", "?")
		no_andar.position.y = float(a.get("cota_m", 0))
		raiz.add_child(no_andar)
		var pl := Planta.do_andar(a)
		var pe := float(a.get("pe_direito_m", 3.0))
		var cota := float(a.get("cota_m", 0))
		# Laje entre andares: o andar de cima começa LAJE abaixo do piso (as paredes dele cobrem a borda
		# da laje) e as paredes de quem tem andar em cima param ali, sem duas faces no mesmo lugar.
		var de_cima := cota > 0.01
		var tem_cima := cotas.any(func(x): return x > cota + 0.01)
		var lim := Limites.new(-LAJE if de_cima else 0.0, pe, pe - LAJE if tem_cima else pe)
		var paredes := Pacote.new(pedaco_m)
		var vaos := _vaos(a, pl, lim)
		_paredes(paredes, pl, lim, vaos, c, raiz.position.y + cota)
		_pilares(paredes, a, lim)
		_escadas(paredes, c, a)
		pecas += paredes.montar(no_andar, "Paredes", mats, mat_padrao)
		var pisos := Pacote.new(pedaco_m)
		var tetos := Pacote.new(pedaco_m)
		var buracos := _buracos_de_escada(c, a) if de_cima else []
		for q in pl.comodos:
			if q.vazio:
				continue  # mezanino, pé-direito duplo, buraco de escada: sem piso nem teto
			var furos: Array = q.furos
			if not buracos.is_empty():
				furos = furos + buracos.filter(func(B): return Vetor2D.caixa(B).intersects(Vetor2D.caixa(q.contorno)))
			_plano(pisos, q.contorno, furos, PISO_Y, true, q.piso)
			if de_cima:
				_borda_laje(pisos, q.contorno, q.piso, furos)
				for B in furos.slice(q.furos.size()):
					_borda_buraco(pisos, B, q.contorno, q.piso)
			if not tem_cima:
				_plano(tetos, q.contorno, q.furos, pe, false, q.teto)
		# piso do chão não faz sombra (está embaixo de tudo); laje de andar de cima faz: é o teto de baixo
		pecas += pisos.montar(no_andar, "Piso", mats, mat_padrao, true, de_cima)
		# teto só no andar mais alto (embaixo de outro andar, o fundo da laje faz o papel dele).
		# Fica pronto e escondido: a vista de cima não precisa dele.
		tetos.montar(no_andar, "Teto", mats, mat_padrao, false)
		var no_folhas := Node3D.new()
		no_folhas.name = "Aberturas"
		no_andar.add_child(no_folhas)
		for tid in vaos:
			for v in vaos[tid]:
				var f := _folha(v, mats)
				if f:
					f.set_meta("parede", int(v.get("parede", 0)))
					no_folhas.add_child(f)
					folhas[v.id] = f
	for t in c.get("telhados", []):
		pecas += _telhado(raiz, c, t, mats, pedaco_m, mat_padrao, faixas_telhado)
	_reg = null
	return {"no": raiz, "pecas": pecas, "folhas": folhas}


## Aberturas de cada trecho, já na medida ao longo da parede: {id_trecho: [{id, tipo, s0, s1, y0, y1, ...}]}.
## Abertura que não cabe mais na parede (por exemplo, depois de mover um canto) é ignorada.
static func _vaos(a: Dictionary, pl: Dictionary, lim: Limites) -> Dictionary:
	var saida := {}
	for ab in a.get("aberturas", []):
		var tid := String(ab.get("trecho", ""))
		if not pl.emendas.trechos.has(tid):
			continue
		var t: Dictionary = pl.trechos[tid]
		var g: Dictionary = pl.emendas.trechos[tid]
		var alt := lim.altura(t)
		var meia := float(ab.get("largura_m", 1.0)) * 0.5
		var d := float(ab.get("d", 0))
		if d - meia < 0.0 or d + meia > g.comp:
			continue
		var y0 := clampf(float(ab.get("peitoril_m", 0.0)), 0.0, alt)
		var y1 := clampf(y0 + float(ab.get("altura_m", 2.1)), y0, alt)
		if not saida.has(tid):
			saida[tid] = []
		saida[tid].append({
			"id": String(ab.get("id", "")), "tipo": String(ab.get("tipo", "porta")), "folhas": clampi(int(ab.get("folhas", 1)), 1, 2),
			"s0": d - meia, "s1": d + meia, "y0": y0, "y1": y1,
			"ini": pl.nos[String(t.de)], "dir": g.dir, "h": float(t.get("espessura_m", 0.3)) * 0.5,
		})
	for tid in saida:
		saida[tid].sort_custom(func(p, q): return p.s0 < q.s0)
	return saida


# ---------------------------------------------------------------- paredes
static func _paredes(pac: Pacote, pl: Dictionary, lim: Limites, vaos: Dictionary, c := {}, cota_mundo := 0.0) -> void:
	var em: Dictionary = pl.emendas
	var alturas := {}
	var indices := {}
	var y0 := lim.base
	var giro := Basis(Vector3.UP, deg_to_rad(float(c.get("giro", 0))))
	var id_c := String(c.get("id", ""))
	var caixas: Array = pl.comodos.map(func(q): return Vetor2D.caixa(q.contorno).grow(0.01))
	var pos: Array = c.get("pos", [0, 0, 0])
	var origem := Vector2(float(pos[0]), float(pos[2]))
	if _reg:
		for q in pl.comodos:
			if not bool(q.get("descoberto", false)) and not bool(q.get("vazio", false)):
				var P := PackedVector2Array()
				for v: Vector2 in q.contorno:
					P.append(_no_mundo(origem, giro, v))
				_reg.comodo(id_c, cota_mundo, P)
	# nós lisos: só duas paredes do mesmo círculo (pedacinhos de uma curva, quartos da sala redonda)
	var por_no := {}
	for id in em.trechos:
		var t: Dictionary = pl.trechos[id]
		for k in ["de", "para"]:
			if not por_no.has(String(t[k])):
				por_no[String(t[k])] = []
			por_no[String(t[k])].append(t)
	var liso := {}
	for id_no in por_no:
		var L: Array = por_no[id_no]
		if L.size() == 2 and L[0].has("centro") and L[1].has("centro") and (L[0].centro as Vector2).distance_to(L[1].centro) < 0.01:
			liso[id_no] = true
	for id in em.trechos:
		var t: Dictionary = pl.trechos[id]
		var g: Dictionary = em.trechos[id]
		var alt := lim.altura(t)
		alturas[id] = alt
		_centro = t.get("centro")
		var ini: Vector2 = pl.nos[String(t.de)]
		var d: Vector2 = g.dir
		var nE := Vector2(-d.y, d.x)
		_indice = 0
		if _reg:
			var meio_t: Vector2 = (ini + pl.nos[String(t.para)]) * 0.5
			var h := float(t.get("espessura_m", 0.3)) * 0.5 + 0.08
			var nm := giro * Vector3(nE.x, 0, nE.y)
			_indice = _reg.parede(id_c, cota_mundo, Vector2(nm.x, nm.z), _tem_comodo(pl.comodos, caixas, meio_t + nE * h), _tem_comodo(pl.comodos, caixas, meio_t - nE * h),
				_no_mundo(origem, giro, ini), _no_mundo(origem, giro, pl.nos[String(t.para)]))
		indices[id] = _indice
		for v in vaos.get(id, []):
			v["parede"] = _indice
		var mat_a := String(t.get("material_a", ""))
		var mat_b := String(t.get("material_b", mat_a))
		var poli: PackedVector2Array = g.poli
		var x0 := INF
		var x1 := -INF
		for p in poli:
			var x := (p - ini).dot(d)
			x0 = minf(x0, x)
			x1 = maxf(x1, x)
		var n := maxi(1, ceili((x1 - x0) / pac.pedaco - 1e-6))
		var passo := (x1 - x0) / n
		var larg := float(t.get("espessura_m", 0.3)) + 2.0
		var hh := float(t.get("espessura_m", 0.3)) * 0.5 + 0.08
		var meio_c: Vector2 = (ini + pl.nos[String(t.para)]) * 0.5
		_enfeites(pac, t, g, ini, d, y0, alt, mat_a, mat_b, _tem_comodo(pl.comodos, caixas, meio_c + nE * hh), _tem_comodo(pl.comodos, caixas, meio_c - nE * hh), vaos.get(id, []),
			liso.has(String(t.de)), liso.has(String(t.para)))
		if String(t.get("perfil", "")) == "balaustrada":
			n = 0  # o corpo é feito de peças (base, balaústres, corrimão) em _enfeites
		for k in n:
			var s0 := x0 + passo * k
			var s1 := s0 + passo
			var meio := ini + d * (s0 + s1) * 0.5
			var chave := pac.chave(meio)
			# topo: o polígono da parede recortado na faixa do pedaço
			var faixa := PackedVector2Array([ini + d * s0 - nE * larg, ini + d * s1 - nE * larg, ini + d * s1 + nE * larg, ini + d * s0 + nE * larg])
			for parte in Geometry2D.intersect_polygons(poli, faixa):
				_tampa(pac.st(chave, mat_a), parte, alt, true)
			# lados A e B
			var furos: Array = vaos.get(id, [])
			_lado(pac.st(chave, mat_a), g.a[0], g.a[1], ini, d, s0, s1, y0, alt, Vector3(nE.x, 0, nE.y), furos)
			_lado(pac.st(chave, mat_b), g.b[0], g.b[1], ini, d, s0, s1, y0, alt, Vector3(-nE.x, 0, -nE.y), furos)
			# tampas das pontas soltas
			if k == 0 and g.ponta_de:
				_parede(pac.st(chave, mat_a), g.a[0], g.b[0], y0, alt, Vector3(-d.x, 0, -d.y), 0.0)
			if k == n - 1 and g.ponta_para:
				_parede(pac.st(chave, mat_a), g.b[1], g.a[1], y0, alt, Vector3(d.x, 0, d.y), 0.0)
	_centro = null
	# a espessura dentro de cada buraco: batentes dos lados, peitoril embaixo e verga em cima
	for id in vaos:
		var t: Dictionary = pl.trechos[id]
		var mat := String(t.get("material_a", ""))
		var alt := lim.altura(t)
		_indice = int(indices.get(id, 0))
		for v in vaos[id]:
			_batentes(pac.st(pac.chave(v.ini + v.dir * (v.s0 + v.s1) * 0.5), mat), v, alt)
	# miolos (onde 3 ou mais paredes se encontram): só o topo, os lados são as pontas das paredes
	for id_no in em.miolos:
		var m: Dictionary = em.miolos[id_no]
		var alt := 0.0
		var mat := ""
		for tid in m.trechos:
			alt = maxf(alt, float(alturas.get(tid, lim.topo)))
			if mat == "":
				mat = String(pl.trechos[tid].get("material_a", ""))
		_indice = 0
		if _reg:
			_indice = _reg.miolo(id_c, cota_mundo, m.trechos.map(func(tid): return int(indices.get(tid, 0))))
		_tampa(pac.st(pac.chave(pl.nos[id_no]), mat), m.poli, alt, true)
	_indice = 0


# ---------------------------------------------------------------- ameias, balaústres e acabamentos
const AMEIA_DENTE := 0.6  ## largura do dente (merlão), antes de esticar
const AMEIA_VAO := 0.4  ## largura do vão (seteira)
const AMEIA_ALTURA := 0.8

## Ameias (perfil "ameia"), balaustrada e os acabamentos (cornija, embasamento, rodapé, friso) de um trecho.
## Os dentes e balaústres seguem a parede inteira da receita (s0_m/comp_pai_m nos pedacinhos de curva).
static func _enfeites(pac: Pacote, t: Dictionary, g: Dictionary, ini: Vector2, d: Vector2, y0: float, alt: float, mat_a: String, mat_b: String, comodo_a: bool, comodo_b: bool, furos: Array, liso_de := false, liso_para := false) -> void:
	var perfil := String(t.get("perfil", "cheia"))
	var esp := float(t.get("espessura_m", 0.3))
	var comp: float = g.comp
	var s0 := float(t.get("s0_m", 0.0))
	var Lp := float(t.get("comp_pai_m", comp))
	var chave := pac.chave(ini + d * comp * 0.5)
	if perfil == "ameia":
		for dente: Vector2 in dentes_da_ameia(Lp, s0, comp):
			_caixa_em_pe(pac.st(chave, mat_a), _retangulo(ini + d * (dente.x - s0), ini + d * (dente.y - s0), esp), alt, alt + AMEIA_ALTURA)
	elif perfil == "balaustrada":
		var st := pac.st(chave, mat_a)
		_caixa_em_pe(st, _retangulo(ini, ini + d * comp, esp), y0, 0.15)  # base
		_caixa_em_pe(st, _retangulo(ini, ini + d * comp, esp + 0.04), alt - 0.1, alt)  # corrimão
		var x := 0.15
		while x < Lp - 0.1:
			if x >= s0 and x < s0 + comp:
				_caixa_em_pe(st, _quadrado(ini + d * (x - s0), d, 0.1, 0.1), 0.15, alt - 0.1)
			x += 0.3
	# acabamentos: lado A (normal à esquerda de d) e lado B
	var lista: Array = t.get("acabamentos", [])
	if lista.is_empty():
		return
	var nA := Vector2(-d.y, d.x)
	var sem_comodo := not comodo_a and not comodo_b
	for ac in lista:
		var lado := String(ac.get("lado", "fora"))
		for qual in ["a", "b"]:
			var tem := comodo_a if qual == "a" else comodo_b
			var vale := lado == "ambos" or (lado == "dentro" and tem) or (lado == "fora" and (not tem or sem_comodo))
			if not vale:
				continue
			var linha: Array = g.a if qual == "a" else g.b
			var n := nA if qual == "a" else -nA
			var mat := String(ac.get("material", mat_a if qual == "a" else mat_b))
			_faixa_perfil(pac.st(chave, mat), linha[0], linha[1], ini, d, n, _perfil_acabamento(ac, y0, alt), furos, liso_de, liso_para)


## Dentes da ameia num pedaço [s0, s0 + comp] de uma parede de comprimento Lp: intervalos (início, fim)
## medidos na parede inteira. As pontas levam meio dente (duas paredes que se encontram formam um dente
## inteiro no canto, também nas emendas da torre redonda); o passo estica para caber um número inteiro.
static func dentes_da_ameia(Lp: float, s0: float, comp: float) -> Array[Vector2]:
	var passo := AMEIA_DENTE + AMEIA_VAO
	var k := maxi(1, roundi(Lp / passo))
	var esc := Lp / (k * passo)
	var saida: Array[Vector2] = []
	for i in k + 1:
		var meio := i * passo * esc
		var a0 := maxf(maxf(meio - AMEIA_DENTE * 0.5 * esc, 0.0), s0)
		var a1 := minf(minf(meio + AMEIA_DENTE * 0.5 * esc, Lp), s0 + comp)
		if a1 - a0 > 0.01:
			saida.append(Vector2(a0, a1))
	return saida


## O corte do acabamento: pontos (saliência, altura), de baixo para cima, começando e terminando na parede.
static func _perfil_acabamento(ac: Dictionary, y0: float, alt: float) -> PackedVector2Array:
	var h := float(ac.get("altura_m", 0.3))
	var s := float(ac.get("saliencia_m", 0.1))
	match String(ac.get("tipo", "")):
		"cornija":
			var b := alt - h
			return PackedVector2Array([Vector2(0, b), Vector2(s * 0.35, b + h * 0.2), Vector2(s * 0.35, b + h * 0.45),
				Vector2(s, b + h * 0.75), Vector2(s, alt), Vector2(0, alt)])
		"embasamento":
			return PackedVector2Array([Vector2(s, maxf(y0, 0.0)), Vector2(s, h - s), Vector2(0, h)])
		"rodape":
			return PackedVector2Array([Vector2(s, 0.0), Vector2(s, h), Vector2(0, h)])
		"friso":
			var y := float(ac.get("y_m", alt - 0.3))
			return PackedVector2Array([Vector2(0, y - h * 0.5), Vector2(s, y - h * 0.5), Vector2(s, y + h * 0.5), Vector2(0, y + h * 0.5)])
	return PackedVector2Array()


## Faixa com o corte P (saliência, altura) correndo pela linha p-q do lado n da parede; as pontas passam
## a saliência (fecha o canto com a parede vizinha). Pula os vãos (porta, janela) que cruzam a faixa.
static func _faixa_perfil(st: SurfaceTool, p: Vector2, q: Vector2, ini: Vector2, d: Vector2, n: Vector2, P: PackedVector2Array, furos: Array, liso_p := false, liso_q := false) -> void:
	if P.size() < 2:
		return
	var ap := (p - ini).dot(d)
	var aq := (q - ini).dot(d)
	var lo := INF
	var hi := -INF
	var smax := 0.0
	for c in P:
		lo = minf(lo, c.y)
		hi = maxf(hi, c.y)
		smax = maxf(smax, c.x)
	# ponta lisa (emenda no meio de uma curva): sem sobra nem tampa, o corte segue o raio (meia-esquadria)
	var s_min := minf(ap, aq)
	var s_max := maxf(ap, aq)
	var liso_min := liso_p if ap <= aq else liso_q
	var liso_max := liso_q if ap <= aq else liso_p
	var livres: Array = [[s_min - (0.0 if liso_min else smax), s_max + (0.0 if liso_max else smax)]]
	for v in furos:
		if float(v.y1) <= lo or float(v.y0) >= hi:
			continue
		var novos: Array = []
		for L in livres:
			if float(v.s1) <= L[0] or float(v.s0) >= L[1]:
				novos.append(L)
				continue
			if float(v.s0) > L[0]:
				novos.append([L[0], float(v.s0)])
			if float(v.s1) < L[1]:
				novos.append([float(v.s1), L[1]])
		livres = novos
	var base := p - d * ap  # ponto da linha do lado na coordenada 0
	# direção do corte em cada ponta lisa: o raio do círculo (do lado de n)
	var corte := func(s: float) -> Vector2:
		if _centro == null:
			return n
		var r := (base + d * s - (_centro as Vector2)).normalized()
		return r if r.dot(n) > 0.0 else -r
	var m_min: Vector2 = corte.call(s_min) if liso_min else n
	var m_max: Vector2 = corte.call(s_max) if liso_max else n
	var ponto := func(s: float, cx: float) -> Vector2:
		if liso_min and absf(s - s_min) < 1e-6:
			return base + d * s + m_min * (cx / maxf(m_min.dot(n), 0.5))
		if liso_max and absf(s - s_max) < 1e-6:
			return base + d * s + m_max * (cx / maxf(m_max.dot(n), 0.5))
		return base + d * s + n * cx
	for L in livres:
		var s_a: float = L[0]
		var s_b: float = L[1]
		if s_b - s_a < 0.01:
			continue
		for i in P.size() - 1:
			var c0 := P[i]
			var c1 := P[i + 1]
			var nf := Vector3(n.x, 0, n.y) * (c1.y - c0.y) - Vector3.UP * (c1.x - c0.x)
			if nf.length() < 1e-6:
				continue
			nf = nf.normalized()
			var A0: Vector2 = ponto.call(s_a, c0.x)
			var B0: Vector2 = ponto.call(s_b, c0.x)
			var A1: Vector2 = ponto.call(s_a, c1.x)
			var B1: Vector2 = ponto.call(s_b, c1.x)
			var V0 := Vector3(A0.x, c0.y, A0.y)
			var W0 := Vector3(B0.x, c0.y, B0.y)
			var V1 := Vector3(A1.x, c1.y, A1.y)
			var W1 := Vector3(B1.x, c1.y, B1.y)
			var Lx := s_b - s_a
			_tri(st, V0, W0, W1, nf, Vector2(0, -c0.y), Vector2(Lx, -c0.y), Vector2(Lx, -c1.y))
			_tri(st, V0, W1, V1, nf, Vector2(0, -c0.y), Vector2(Lx, -c1.y), Vector2(0, -c1.y))
		# tampas das pontas (o corte do acabamento), menos nas emendas lisas
		var tri := Geometry2D.triangulate_polygon(P)
		for s_fim: float in [s_a, s_b]:
			if (liso_min and absf(s_fim - s_min) < 1e-6) or (liso_max and absf(s_fim - s_max) < 1e-6):
				continue
			var sinal := -1.0 if s_fim == s_a else 1.0
			var o := base + d * s_fim
			for j in range(0, tri.size(), 3):
				var T: Array[Vector3] = []
				for kk in 3:
					var c := P[tri[j + kk]]
					var w := o + n * c.x
					T.append(Vector3(w.x, c.y, w.y))
				_tri(st, T[0], T[1], T[2], Vector3(d.x, 0, d.y) * sinal, Vector2.ZERO, Vector2(0.1, 0), Vector2(0, 0.1))


## Há cômodo (de verdade: pátio descoberto é rua) no ponto p?
static func _no_mundo(origem: Vector2, giro: Basis, p: Vector2) -> Vector2:
	var w := giro * Vector3(p.x, 0, p.y)
	return origem + Vector2(w.x, w.z)


static func _tem_comodo(comodos: Array, caixas: Array, p: Vector2) -> bool:
	for i in comodos.size():
		var q: Dictionary = comodos[i]
		if bool(q.get("descoberto", false)) or not (caixas[i] as Rect2).has_point(p):
			continue
		if Geometry2D.is_point_in_polygon(p, q.contorno):
			return true
	return false


## Lado da parede entre p e q, recortado na faixa [s0, s1] (medida ao longo de d a partir de ini),
## com os buracos das aberturas (fica só o que está embaixo do peitoril e em cima da verga).
static func _lado(st: SurfaceTool, p: Vector2, q: Vector2, ini: Vector2, d: Vector2, s0: float, s1: float, y0: float, alt: float, normal: Vector3, furos: Array) -> void:
	var ap := (p - ini).dot(d)
	var aq := (q - ini).dot(d)
	if absf(aq - ap) < 1e-9:
		return
	var x0 := maxf(minf(ap, aq), s0)
	var x1 := minf(maxf(ap, aq), s1)
	if x1 - x0 < 1e-6:
		return
	var em := func(x: float) -> Vector2: return p.lerp(q, (x - ap) / (aq - ap))
	var cursor := x0
	for f in furos:
		var f0 := maxf(float(f.s0), x0)
		var f1 := minf(float(f.s1), x1)
		if f1 <= f0:
			continue
		if f0 > cursor:
			_parede(st, em.call(cursor), em.call(f0), y0, alt, normal, cursor)
		if f.y0 > y0 + 1e-4:
			_parede(st, em.call(f0), em.call(f1), y0, f.y0, normal, f0)
		if f.y1 < alt - 1e-4:
			_parede(st, em.call(f0), em.call(f1), f.y1, alt, normal, f0)
		cursor = maxf(cursor, f1)
	if x1 > cursor + 1e-6:
		_parede(st, em.call(cursor), em.call(x1), y0, alt, normal, cursor)


## Faces de dentro do buraco: batente em cada lado, peitoril (janela) e verga (quando não vai até o topo).
static func _batentes(st: SurfaceTool, v: Dictionary, alt: float) -> void:
	var d: Vector2 = v.dir
	var nE := Vector2(-d.y, d.x) * float(v.h)
	var c0: Vector2 = v.ini + d * float(v.s0)
	var c1: Vector2 = v.ini + d * float(v.s1)
	_parede(st, c0 + nE, c0 - nE, v.y0, v.y1, Vector3(d.x, 0, d.y), 0.0)
	_parede(st, c1 - nE, c1 + nE, v.y0, v.y1, Vector3(-d.x, 0, -d.y), 0.0)
	if v.y0 > 1e-4:
		_tampa(st, PackedVector2Array([c0 + nE, c1 + nE, c1 - nE, c0 - nE]), v.y0, true)
	if v.y1 < alt - 1e-4:
		_tampa(st, PackedVector2Array([c0 + nE, c1 + nE, c1 - nE, c0 - nE]), v.y1, false)


## Folha da porta ou vidro da janela, num nó que fica no começo do vão (vão livre não tem folha).
## Cada folha de porta é um pivô na sua dobradiça, com as metas "giro_fechada" e "sentido" (quem abre é o estado).
## folhas = 2: porta dupla (duas folhas que abrem para o mesmo lado) ou janela dupla (dois vidros e um montante).
static func _folha(v: Dictionary, mats: Dictionary) -> Node3D:
	if v.tipo != "porta" and v.tipo != "janela":
		return null
	var d: Vector2 = v.dir
	var larg := float(v.s1) - float(v.s0)
	var alt := float(v.y1) - float(v.y0)
	var n := int(v.get("folhas", 1))
	var no := Node3D.new()
	no.name = "Folha_%s" % v.id
	var c0: Vector2 = v.ini + d * float(v.s0)
	no.position = Vector3(c0.x, float(v.y0), c0.y)
	no.rotation.y = atan2(-d.y, d.x)
	no.set_meta("tipo", v.tipo)
	no.set_meta("altura", alt)
	no.set_meta("folhas", n)
	var cada := larg / n
	if v.tipo == "porta":
		for i in n:
			var piv := Node3D.new()
			piv.name = "Giro%d" % i
			# a 1ª folha gira na ponta do começo; a 2ª, na ponta do fim (as duas abrem para o mesmo lado)
			var no_fim := i == 1
			piv.position.x = larg if no_fim else 0.0
			piv.set_meta("giro_fechada", 0.0)
			piv.set_meta("sentido", 1.0 if no_fim else -1.0)
			var bm := BoxMesh.new()
			bm.size = Vector3(cada - 0.02 - (0.005 if n == 2 else 0.0), alt - 0.01, FOLHA_ESPESSURA)
			var mi := MeshInstance3D.new()
			mi.name = "Malha"
			mi.mesh = bm
			mi.material_override = mats.get("porta", _material_porta())
			var meio := bm.size.x * 0.5 + 0.01
			mi.position = Vector3(-meio if no_fim else meio, bm.size.y * 0.5, 0)
			piv.add_child(mi)
			no.add_child(piv)
	else:
		for i in n:
			var bm := BoxMesh.new()
			bm.size = Vector3(cada, alt, 0.02)
			var mi := MeshInstance3D.new()
			mi.name = "Vidro%d" % i
			mi.mesh = bm
			mi.material_override = mats.get("vidro", _material_vidro())
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = Vector3(cada * (i + 0.5), alt * 0.5, 0)
			no.add_child(mi)
		if n == 2:
			var bm := BoxMesh.new()
			bm.size = Vector3(0.08, alt, float(v.h) * 1.2)
			var mi := MeshInstance3D.new()
			mi.name = "Montante"
			mi.mesh = bm
			mi.material_override = mats.get("porta", _material_porta())
			mi.position = Vector3(larg * 0.5, alt * 0.5, 0)
			no.add_child(mi)
	return no


static func _material_porta() -> StandardMaterial3D:
	if _mat_porta == null:
		_mat_porta = StandardMaterial3D.new()
		_mat_porta.albedo_color = Color(0.42, 0.27, 0.16)
		_mat_porta.roughness = 0.85
	return _mat_porta


static func _material_vidro() -> StandardMaterial3D:
	# opaco de propósito: transparente não escreve profundidade, ficaria fora da névoa e custa mais no celular
	if _mat_vidro == null:
		_mat_vidro = StandardMaterial3D.new()
		_mat_vidro.albedo_color = Color(0.42, 0.55, 0.62)
		_mat_vidro.metallic = 0.4
		_mat_vidro.roughness = 0.15
		_mat_vidro.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mat_vidro


## Retângulo vertical de a até b, de y0 a y1, virado para "normal".
static func _parede(st: SurfaceTool, a: Vector2, b: Vector2, y0: float, y1: float, normal: Vector3, u0: float) -> void:
	var L := a.distance_to(b)
	var A0 := Vector3(a.x, y0, a.y)
	var B0 := Vector3(b.x, y0, b.y)
	var A1 := Vector3(a.x, y1, a.y)
	var B1 := Vector3(b.x, y1, b.y)
	_tri(st, A0, B0, B1, normal, Vector2(u0, y0), Vector2(u0 + L, y0), Vector2(u0 + L, y1))
	_tri(st, A0, B1, A1, normal, Vector2(u0, y0), Vector2(u0 + L, y1), Vector2(u0, y1))


## Polígono horizontal na altura y, virado para cima ou para baixo.
static func _tampa(st: SurfaceTool, P: PackedVector2Array, y: float, para_cima: bool) -> void:
	var tri := Geometry2D.triangulate_polygon(P)
	var n := Vector3.UP if para_cima else Vector3.DOWN
	for i in range(0, tri.size(), 3):
		var a := P[tri[i]]
		var b := P[tri[i + 1]]
		var c := P[tri[i + 2]]
		_tri(st, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y), n, a, b, c)


## Triângulo com a frente para "n" (no Godot a frente é o sentido horário visto de frente).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
		var tu := ub
		ub = uc
		uc = tu
	var u2 := Vector2(_indice, 0)
	st.set_uv2(u2)
	st.set_normal(_liso(n, a))
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_uv2(u2)
	st.set_normal(_liso(n, b))
	st.set_uv(ub)
	st.add_vertex(b)
	st.set_uv2(u2)
	st.set_normal(_liso(n, c))
	st.set_uv(uc)
	st.add_vertex(c)


## Na parede curva a parte de lado da normal segue o raio no próprio vértice: a luz corre lisa pela curva
## em vez de mudar de pedacinho em pedacinho. Faces de ponta (normal ao longo da parede) ficam como estão.
static func _liso(n: Vector3, v: Vector3) -> Vector3:
	if _centro == null:
		return n
	var h := Vector2(n.x, n.z)
	var lh := h.length()
	if lh < 0.05:
		return n
	var r := Vector2(v.x, v.z) - (_centro as Vector2)
	if r.length() < 1e-4:
		return n
	r = r.normalized()
	var cosseno := r.dot(h / lh)
	if absf(cosseno) < 0.7:
		return n
	if cosseno < 0.0:
		r = -r
	return Vector3(r.x * lh, n.y, r.y * lh).normalized()


# ---------------------------------------------------------------- pilares
## Pilares soltos do andar: quadrados ou redondos, do piso ao pé-direito (juntam com as paredes).
static func _pilares(pac: Pacote, a: Dictionary, lim: Limites) -> void:
	for pil in a.get("pilares", []):
		var P := EdicaoAndares.contorno_pilar(pil)
		var mat := String(pil.get("material", "parede"))
		var st := pac.st(pac.chave(Vector2(float(pil.p[0]), float(pil.p[1]))), mat)
		var u := 0.0
		for i in P.size():
			var p := P[i]
			var q := P[(i + 1) % P.size()]
			var d := (q - p).normalized()
			_parede(st, p, q, lim.base, lim.topo, Vector3(d.y, 0, -d.x) * _sentido(P), u)
			u += p.distance_to(q)
		_tampa(st, P, lim.topo, true)


## +1 se o polígono gira no sentido em que (d.y, -d.x) aponta para fora; -1 se não.
static func _sentido(P: PackedVector2Array) -> float:
	return -1.0 if Geometry2D.is_polygon_clockwise(P) else 1.0


# ---------------------------------------------------------------- pisos e tetos
const LAJE := 0.2  ## espessura da laje entre um andar e outro (m)


## Borda e fundo da laje de um cômodo do andar de cima: aparece no mezanino, na varanda e no balanço.
## Onde há parede embaixo, a borda fica escondida dentro dela (custa pouco e evita conta de vizinhança).
static func _borda_laje(pac: Pacote, contorno: PackedVector2Array, mat: String, furos: Array = []) -> void:
	var sentido := _sentido(contorno)
	for i in contorno.size():
		var p := contorno[i]
		var q := contorno[(i + 1) % contorno.size()]
		if p.distance_to(q) < 1e-4:
			continue
		var d := (q - p).normalized()
		_parede(pac.st(pac.chave((p + q) * 0.5), mat), p, q, -LAJE, PISO_Y, Vector3(d.y, 0, -d.x) * sentido, 0.0)
	# fundo da laje com os mesmos furos do piso (buraco da escada): sem isso o fundo tampava o buraco
	var c := Vetor2D.caixa(contorno)
	for limpo in _sem_furos(contorno, furos, 0):
		_tampa(pac.st(pac.chave(c.get_center()), mat), limpo, -LAJE, false)
## Buracos no piso deste andar: o contorno das escadas (de qualquer andar da construção) que chegam nele.
static func _buracos_de_escada(c: Dictionary, a: Dictionary) -> Array:
	var saida: Array = []
	for b in c.get("andares", []):
		for esc in b.get("escadas", []):
			if is_same(EdicaoEscadas.chegada(c, b, esc), a):
				saida.append_array(EdicaoEscadas.contorno(esc))
	return saida


## Espessura da laje em volta do buraco da escada (só a parte dentro do cômodo), virada para o buraco.
static func _borda_buraco(pac: Pacote, B: PackedVector2Array, contorno: PackedVector2Array, mat: String) -> void:
	var sentido := _sentido(B)
	for i in B.size():
		var p := B[i]
		var q := B[(i + 1) % B.size()]
		if p.distance_to(q) < 1e-4 or not Geometry2D.is_point_in_polygon((p + q) * 0.5, contorno):
			continue
		var d := (q - p).normalized()
		_parede(pac.st(pac.chave((p + q) * 0.5), mat), p, q, -LAJE, PISO_Y, Vector3(-d.y, 0, d.x) * sentido, 0.0)


# ---------------------------------------------------------------- escadas
## Degraus das escadas que saem deste andar: blocos maciços do chão até o degrau (linha) ou
## degraus soltos com um mastro no meio (caracol). Entram no pacote das paredes (fazem sombra).
static func _escadas(pac: Pacote, c: Dictionary, a: Dictionary) -> void:
	_indice = -1  # escada: nunca cortada e com um pouco de brilho próprio (não some no escuro embaixo da laje)
	_escadas_malha(pac, c, a)
	_indice = 0


static func _escadas_malha(pac: Pacote, c: Dictionary, a: Dictionary) -> void:
	for esc in a.get("escadas", []):
		var alt := EdicaoEscadas.altura(c, a, esc)
		if alt <= 0.01:
			continue
		var mat := String(esc.get("material", "piso"))
		var caracol := String(esc.get("tipo", "linha")) == "caracol"
		var lista := EdicaoEscadas.degraus(esc, alt)
		for i in lista.size():
			var dg: Dictionary = lista[i]
			var P: PackedVector2Array = dg.poligono if dg.has("poligono") else PackedVector2Array([dg.a, dg.b, dg.c, dg.d])
			var st := pac.st(pac.chave(Vetor2D.caixa(P).get_center()), mat)
			if caracol:
				_bloco(st, P, float(dg.y1) - 0.06, float(dg.y1))
			else:
				_bloco(st, P, 0.0, float(dg.y1))
		if caracol:
			var centro := EdicaoEscadas._v(esc.get("centro", [0, 0]))
			var pilar := {"p": [centro.x, centro.y], "tam_m": minf(0.24, float(esc.get("raio_m", 1.0)) * 0.4), "forma": "redondo"}
			var P := EdicaoAndares.contorno_pilar(pilar)
			_bloco(pac.st(pac.chave(centro), mat), P, 0.0, alt)


## Bloco reto: tampa em cima e os lados de y0 a y1 (o fundo não aparece).
static func _bloco(st: SurfaceTool, P: PackedVector2Array, y0: float, y1: float) -> void:
	var sentido := _sentido(P)
	var u := 0.0
	for i in P.size():
		var p := P[i]
		var q := P[(i + 1) % P.size()]
		if p.distance_to(q) < 1e-5:
			continue
		var d := (q - p).normalized()
		_parede(st, p, q, y0, y1, Vector3(d.y, 0, -d.x) * sentido, u)
		u += p.distance_to(q)
	_tampa(st, P, y1, true)
	if y0 > 0.01:
		_tampa(st, P, y0, false)


## Piso (ou teto) de um cômodo, cortado nos pedaços do mapa, com furo onde há ilha de paredes dentro.
static func _plano(pac: Pacote, contorno: PackedVector2Array, furos: Array, y: float, para_cima: bool, mat: String) -> void:
	var cx := Vetor2D.caixa(contorno)
	var P := pac.pedaco
	# sobras finas (até SOBRA m) nas bordas vão para o pedaço vizinho: menos malhas por nada
	var ix0 := floori((cx.position.x + SOBRA) / P)
	var iz0 := floori((cx.position.y + SOBRA) / P)
	var ix1 := maxi(ix0, floori((cx.end.x - SOBRA) / P))
	var iz1 := maxi(iz0, floori((cx.end.y - SOBRA) / P))
	for ix in range(ix0, ix1 + 1):
		for iz in range(iz0, iz1 + 1):
			var x0 := minf(ix * P, cx.position.x - 1.0) if ix == ix0 else ix * P
			var x1 := maxf((ix + 1) * P, cx.end.x + 1.0) if ix == ix1 else (ix + 1) * P
			var z0 := minf(iz * P, cx.position.y - 1.0) if iz == iz0 else iz * P
			var z1 := maxf((iz + 1) * P, cx.end.y + 1.0) if iz == iz1 else (iz + 1) * P
			var ret := PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)])
			var ret_caixa := Rect2(x0, z0, x1 - x0, z1 - z0)
			var meus: Array = []
			for f in furos:
				if Vetor2D.caixa(f).intersects(ret_caixa):
					meus.append(f)
			for parte in Geometry2D.intersect_polygons(contorno, ret):
				if Geometry2D.is_polygon_clockwise(parte) != Geometry2D.is_polygon_clockwise(contorno):
					continue  # furo devolvido pelo recorte
				for limpo in _sem_furos(parte, meus, 0):
					_tampa(pac.st(Vector2i(ix, iz), mat), limpo, y, para_cima)


## Tira os furos do polígono. Quando o furo fica inteiro dentro (o Godot devolveria um contorno com
## buraco, que não dá para triangular), corta o polígono ao meio pelo furo e trata cada metade.
static func _sem_furos(P: PackedVector2Array, furos: Array, nivel: int) -> Array:
	var partes: Array = [P]
	for f in furos:
		var novas: Array = []
		for parte in partes:
			var r := Geometry2D.clip_polygons(parte, f)
			var tem_buraco := false
			for x in r:
				if Geometry2D.is_polygon_clockwise(x) != Geometry2D.is_polygon_clockwise(parte):
					tem_buraco = true
			if not tem_buraco:
				novas.append_array(r)
			elif nivel < 6:
				var meio_x := Vetor2D.caixa(f).get_center().x
				var c := Vetor2D.caixa(parte)
				var esq := PackedVector2Array([Vector2(c.position.x - 1, c.position.y - 1), Vector2(meio_x, c.position.y - 1), Vector2(meio_x, c.end.y + 1), Vector2(c.position.x - 1, c.end.y + 1)])
				var dir := PackedVector2Array([Vector2(meio_x, c.position.y - 1), Vector2(c.end.x + 1, c.position.y - 1), Vector2(c.end.x + 1, c.end.y + 1), Vector2(meio_x, c.end.y + 1)])
				for metade in Geometry2D.intersect_polygons(parte, esq) + Geometry2D.intersect_polygons(parte, dir):
					novas.append_array(_sem_furos(metade, [f], nivel + 1))
		partes = novas
	return partes


## Junta triângulos por pedaço do mapa e por material, e vira MeshInstance3D no fim.
# ---------------------------------------------------------------- telhado
## Um telhado (alas da receita) vira o nó "Telhado_<id>" com meta "cota" (a base mais baixa, para o
## corte): panos com UV ao longo da água (as telhas correm paralelas ao beiral), forro por baixo,
## testeira nas bordas e oitões com o material das paredes. Material do pano: "<nome>@uv".
static func _telhado(raiz: Node3D, c: Dictionary, t: Dictionary, mats: Dictionary, pedaco_m: float, mat_padrao: Material, faixas: int) -> int:
	var alas := Telhado.alas_de(t, faixas)
	if alas.is_empty():
		return 0
	var inteiro := Telhado.visiveis(alas)
	var vis := Telhado.sem_furos(inteiro, t)
	var no := Node3D.new()
	no.name = "Telhado_%s" % t.get("id", "?")
	no.set_meta("cota", Telhado.base_min(t))
	raiz.add_child(no)
	var pac := Pacote.new(pedaco_m)
	var esp := Telhado.ESPESSURA
	for pc: Dictionary in vis:
		var poli: PackedVector2Array = pc.poli
		var tri := Geometry2D.triangulate_polygon(poli)
		if tri.is_empty():
			continue
		var cp: Vector3 = pc.plano
		var st := pac.st(pac.chave(Vetor2D.caixa(poli).get_center()), String(pc.material) + "@uv")
		var n := Vector3(-cp.y, 1.0, -cp.z).normalized()
		var baixo := Vector3(0, -esp, 0)
		for i in range(0, tri.size(), 3):
			var P3: Array[Vector3] = []
			var U: Array[Vector2] = []
			for k in 3:
				var p := poli[tri[i + k]]
				P3.append(Vector3(p.x, Telhado.altura_plano(cp, p), p.y))
				U.append(_uv_telhado(pc, p))
			_tri(st, P3[0], P3[1], P3[2], n, U[0], U[1], U[2])
			_tri(st, P3[0] + baixo, P3[1] + baixo, P3[2] + baixo, -n, U[0], U[1], U[2])
		# testeira: a borda do pano que é borda da ala (beiral e empena)
		var A: Telhado.Ala = alas[int(pc.ala)]
		var sentido := 1.0 if Vetor2D.area(poli) > 0.0 else -1.0
		for i in poli.size():
			var p := poli[i]
			var q := poli[(i + 1) % poli.size()]
			if p.distance_to(q) < 0.005 or not _na_borda(A.E, p, q):
				continue
			var d := (q - p).normalized() * sentido
			var nf := Vector3(d.y, 0, -d.x)
			var hp := Telhado.altura_plano(cp, p)
			var hq := Telhado.altura_plano(cp, q)
			var Pa := Vector3(p.x, hp, p.y)
			var Qa := Vector3(q.x, hq, q.y)
			var L := p.distance_to(q)
			_tri(st, Pa, Qa, Qa + baixo, nf, Vector2(0, 0), Vector2(L, 0), Vector2(L, esp))
			_tri(st, Pa, Qa + baixo, Pa + baixo, nf, Vector2(0, 0), Vector2(L, esp), Vector2(0, esp))
	# saias (lanternim, água-furtada): faixa em pé com o pé no telhado de baixo (uma face só, sem brigar).
	# Saia de vidro: mureta da parede até vidro_de, vidro em cima e montantes de madeira.
	for sa: Dictionary in Telhado.saias(t):
		var vidro := sa.has("vidro_de")
		var mat_parede := _material_parede(c, float(sa.y1))
		var mat_s := String(sa.material) if String(sa.material) != "" else mat_parede
		var a2: Vector2 = sa.a
		var b2: Vector2 = sa.b
		var chave := pac.chave((a2 + b2) * 0.5)
		var d := (b2 - a2).normalized()
		var nf := Vector3(d.y, 0, -d.x)  # contorno anti-horário: para fora
		var y1 := float(sa.y1)
		var meio := float(sa.vidro_de) if vidro else -INF
		var pe: PackedVector2Array = sa.pe
		for k in pe.size() - 1:
			var t0 := pe[k].x
			var t1 := pe[k + 1].x
			if vidro:
				_faixa(pac.st(chave, mat_parede), a2, b2, t0, t1, pe[k].y, pe[k + 1].y, meio, meio, nf)
				_faixa(pac.st(chave, mat_s), a2, b2, t0, t1, maxf(pe[k].y, meio), maxf(pe[k + 1].y, meio), y1, y1, nf)
			else:
				_faixa(pac.st(chave, mat_s), a2, b2, t0, t1, pe[k].y, pe[k + 1].y, y1, y1, nf)
		if vidro:
			# montantes: um em cada ponta e a cada ~0,9 m, e uma travessa em cima e embaixo do vidro
			var st_m := pac.st(chave, "madeira")
			var L := a2.distance_to(b2)
			var n_vaos := maxi(1, roundi(L / 0.9))
			var nv := Vector2(nf.x, nf.z)
			for k in n_vaos + 1:
				var q := a2.lerp(b2, float(k) / n_vaos) + nv * 0.02
				_caixa_em_pe(st_m, _quadrado(q, d, 0.06, 0.06), meio, y1 - 0.04)
			for yy in [meio, y1 - 0.1]:
				_caixa_em_pe(st_m, _retangulo(a2 + nv * 0.02, b2 + nv * 0.02, 0.06), yy, yy + 0.06)
	# furos: moldura de madeira em volta, que acompanha o telhado (amostras a cada 0,2 m: o furo pode
	# pegar duas águas ou uma água-furtada) e desce a espessura do telhado
	for F: PackedVector2Array in Telhado.furos_de(t):
		var st_f := pac.st(pac.chave(Vetor2D.caixa(F).get_center()), "madeira")
		for i in F.size():
			var p := F[i]
			var q := F[(i + 1) % F.size()]
			var d := (q - p).normalized()
			var nf := Vector3(-d.y, 0, d.x)  # furo anti-horário: a borda olha para dentro do furo
			var n_pass := maxi(1, ceili(p.distance_to(q) / 0.2))
			for k in n_pass:
				var t0 := float(k) / n_pass
				var t1 := float(k + 1) / n_pass
				var hp := Telhado.altura_em(inteiro, p.lerp(q, t0))
				var hq := Telhado.altura_em(inteiro, p.lerp(q, t1))
				if is_nan(hp) or is_nan(hq):
					continue
				# face de dentro (toda a espessura), face de fora (só a sobra acima das telhas) e o topo
				_faixa(st_f, p, q, t0, t1, hp - esp - 0.03, hq - esp - 0.03, hp + 0.05, hq + 0.05, nf)
				var fora := Vector2(d.y, -d.x) * 0.07
				_faixa(st_f, p + fora, q + fora, t0, t1, hp - 0.02, hq - 0.02, hp + 0.05, hq + 0.05, -nf)
				var pa := p.lerp(q, t0)
				var pb := p.lerp(q, t1)
				var A0 := Vector3(pa.x, hp + 0.05, pa.y)
				var B0 := Vector3(pb.x, hq + 0.05, pb.y)
				var f3 := Vector3(fora.x, 0, fora.y)
				_tri(st_f, A0, B0, B0 + f3, Vector3.UP, Vector2.ZERO, Vector2(0.2, 0), Vector2(0.2, 0.07))
				_tri(st_f, A0, B0 + f3, A0 + f3, Vector3.UP, Vector2.ZERO, Vector2(0.2, 0.07), Vector2(0, 0.07))
	# janelas das águas-furtadas: vidro e moldura na frente da saia
	for j: Dictionary in Telhado.janelas(t):
		no.add_child(_janela_telhado(j, mats))
	# chaminés: caixa do material das paredes de cima
	for ch: Dictionary in Telhado.chamines(t, vis):
		var P: PackedVector2Array = ch.poli
		var st_c := pac.st(pac.chave(Vetor2D.caixa(P).get_center()), _material_parede(c, Telhado.base_min(t)))
		_caixa_em_pe(st_c, P, float(ch.y0), float(ch.y1))
	# oitões: material das paredes do andar onde a ala apoia
	for o: Dictionary in Telhado.oitoes(alas):
		var mat := _material_parede(c, float(o.base))
		var a: Vector2 = o.a
		var b: Vector2 = o.b
		var ni: Vector2 = o.n
		var st := pac.st(pac.chave((a + b) * 0.5), mat)
		_oitao(st, a, b, float(o.base), o.fora, Vector3(-ni.x, 0, -ni.y))
		var dentro := ni * float(o.espessura)
		_oitao(st, a + dentro, b + dentro, float(o.base), o.dentro, Vector3(ni.x, 0, ni.y))
	return pac.montar(no, "Malha", mats, mat_padrao)


## Faixa em pé no lado a-b, de t0 a t1, com o pé em (ya0, yb0) e o topo em (ya1, yb1). Pula se não tem altura.
static func _faixa(st: SurfaceTool, a: Vector2, b: Vector2, t0: float, t1: float, ya0: float, yb0: float, ya1: float, yb1: float, nf: Vector3) -> void:
	if ya1 - ya0 < 0.005 and yb1 - yb0 < 0.005:
		return
	var p := a.lerp(b, t0)
	var q := a.lerp(b, t1)
	var L0 := a.distance_to(b) * t0
	var L1 := a.distance_to(b) * t1
	var A0 := Vector3(p.x, ya0, p.y)
	var B0 := Vector3(q.x, yb0, q.y)
	var A1 := Vector3(p.x, maxf(ya1, ya0), p.y)
	var B1 := Vector3(q.x, maxf(yb1, yb0), q.y)
	_tri(st, A0, B0, B1, nf, Vector2(L0, -ya0), Vector2(L1, -yb0), Vector2(L1, -B1.y))
	_tri(st, A0, B1, A1, nf, Vector2(L0, -ya0), Vector2(L1, -B1.y), Vector2(L0, -A1.y))


## Quadrado de lado l (ao longo de d) por w, centrado em c (planta).
static func _quadrado(c: Vector2, d: Vector2, l: float, w: float) -> PackedVector2Array:
	var n := d.orthogonal()
	return PackedVector2Array([c - d * l * 0.5 - n * w * 0.5, c + d * l * 0.5 - n * w * 0.5, c + d * l * 0.5 + n * w * 0.5, c - d * l * 0.5 + n * w * 0.5])


## Retângulo de a até b com largura w (planta).
static func _retangulo(a: Vector2, b: Vector2, w: float) -> PackedVector2Array:
	var n := (b - a).normalized().orthogonal() * w * 0.5
	return PackedVector2Array([a - n, b - n, b + n, a + n])


## Janela da água-furtada: vidro um pouco para fora da saia, com moldura de madeira (4 réguas).
static func _janela_telhado(j: Dictionary, mats: Dictionary) -> Node3D:
	var no := Node3D.new()
	no.name = "JanelaTelhado"
	var n: Vector2 = j.n
	var c: Vector2 = j.centro + n * 0.03
	var larg := float(j.largura)
	var alt := float(j.y1) - float(j.y0)
	no.position = Vector3(c.x, float(j.y0), c.y)
	var d: Vector2 = (j.b - j.a).normalized()
	no.rotation.y = atan2(-d.y, d.x)
	var vidro := BoxMesh.new()
	vidro.size = Vector3(larg, alt, 0.02)
	var mv := MeshInstance3D.new()
	mv.name = "Vidro"
	mv.mesh = vidro
	mv.material_override = mats.get("vidro", _material_vidro())
	mv.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mv.position = Vector3(0, alt * 0.5, 0)
	no.add_child(mv)
	var m := 0.07
	for r in [[Vector3(larg + m * 2.0, m, 0.06), Vector3(0, 0, 0)], [Vector3(larg + m * 2.0, m, 0.06), Vector3(0, alt, 0)],
			[Vector3(m, alt, 0.06), Vector3(-larg * 0.5 - m * 0.5, alt * 0.5, 0)], [Vector3(m, alt, 0.06), Vector3(larg * 0.5 + m * 0.5, alt * 0.5, 0)],
			[Vector3(m * 0.6, alt, 0.05), Vector3(0, alt * 0.5, 0)]]:
		var bm := BoxMesh.new()
		bm.size = r[0]
		var mi := MeshInstance3D.new()
		mi.name = "Moldura"
		mi.mesh = bm
		mi.material_override = mats.get("porta", _material_porta())
		mi.position = r[1]
		no.add_child(mi)
	return no


## Prisma em pé (laterais e tampa de cima) de um polígono anti-horário, de y0 a y1.
static func _caixa_em_pe(st: SurfaceTool, P: PackedVector2Array, y0: float, y1: float) -> void:
	var sentido := 1.0 if Vetor2D.area(P) > 0.0 else -1.0
	var h := y1 - y0
	for i in P.size():
		var a := P[i]
		var b := P[(i + 1) % P.size()]
		var d := (b - a).normalized() * sentido
		var nf := Vector3(d.y, 0, -d.x)
		var L := a.distance_to(b)
		_tri(st, Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), nf, Vector2(0, h), Vector2(L, h), Vector2(L, 0))
		_tri(st, Vector3(a.x, y0, a.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y), nf, Vector2(0, h), Vector2(L, 0), Vector2(0, 0))
	var tri := Geometry2D.triangulate_polygon(P)
	for i in range(0, tri.size(), 3):
		var q0 := P[tri[i]]
		var q1 := P[tri[i + 1]]
		var q2 := P[tri[i + 2]]
		_tri(st, Vector3(q0.x, y1, q0.y), Vector3(q1.x, y1, q1.y), Vector3(q2.x, y1, q2.y), Vector3.UP, q0, q1, q2)


## UV do pano em metros: u ao longo da água, v descendo pela água (o topo da textura fica para a cumeeira).
static func _uv_telhado(pc: Dictionary, p: Vector2) -> Vector2:
	var uv: Dictionary = pc.uv
	if uv.is_empty():
		return p
	var e: Vector2 = uv.e
	var nn: Vector2 = uv.n
	var dd := p.dot(nn) - float(uv.k)
	return Vector2(p.dot(e), -(float(uv.v0) + (dd - float(uv.d0)) * float(uv.esc)))


static func _na_borda(E: PackedVector2Array, p: Vector2, q: Vector2) -> bool:
	for i in E.size():
		var a := E[i]
		var b := E[(i + 1) % E.size()]
		if Vetor2D.dist_seg(p, a, b) < 0.002 and Vetor2D.dist_seg(q, a, b) < 0.002:
			return true
	return false


static func _oitao(st: SurfaceTool, a: Vector2, b: Vector2, base: float, trechos: Array, normal: Vector3) -> void:
	var L := a.distance_to(b)
	for trecho: Dictionary in trechos:
		var p := a.lerp(b, float(trecho.t0))
		var q := a.lerp(b, float(trecho.t1))
		var h0 := maxf(float(trecho.h0), base)
		var h1 := maxf(float(trecho.h1), base)
		var u0 := float(trecho.t0) * L
		var u1 := float(trecho.t1) * L
		_tri(st, Vector3(p.x, base, p.y), Vector3(q.x, base, q.y), Vector3(q.x, h1, q.y), normal, Vector2(u0, base), Vector2(u1, base), Vector2(u1, h1))
		if h0 > base + 0.001:
			_tri(st, Vector3(p.x, base, p.y), Vector3(q.x, h1, q.y), Vector3(p.x, h0, p.y), normal, Vector2(u0, base), Vector2(u1, h1), Vector2(u0, h0))


## Material das paredes do andar cujo topo está na altura "topo" (o oitão continua a parede dele).
static func _material_parede(c: Dictionary, topo: float) -> String:
	for a in c.get("andares", []):
		if absf(float(a.get("cota_m", 0)) + float(a.get("pe_direito_m", 3.0)) - topo) < 0.05:
			for t in a.get("trechos", []):
				var m := String(t.get("material_a", ""))
				if m != "":
					return m
	return "parede"


## Alturas de um andar: onde as paredes começam (base), o pé-direito e onde a parede cheia para (topo).
class Limites:
	var base: float
	var pe: float
	var topo: float

	func _init(b: float, p: float, t: float) -> void:
		base = b
		pe = p
		topo = t

	## Altura do trecho: parede cheia vai até o topo; baixa ou alta (altura própria) fica como é.
	func altura(t: Dictionary) -> float:
		var alt := EdicaoAndares.altura_trecho(t, pe)
		return topo if absf(alt - pe) < 0.01 else alt


class Pacote:
	var pedaco: float
	var _sts := {}  # Vector2i -> {material: SurfaceTool}

	func _init(pedaco_m: float) -> void:
		pedaco = maxf(pedaco_m, 0.5)

	func chave(p: Vector2) -> Vector2i:
		return Vector2i(floori(p.x / pedaco), floori(p.y / pedaco))

	func st(ch: Vector2i, mat: String) -> SurfaceTool:
		if not _sts.has(ch):
			_sts[ch] = {}
		var por_mat: Dictionary = _sts[ch]
		if not por_mat.has(mat):
			var s := SurfaceTool.new()
			s.begin(Mesh.PRIMITIVE_TRIANGLES)
			por_mat[mat] = s
		return por_mat[mat]

	## Cria um nó com uma MeshInstance3D por pedaço. Devolve o número de superfícies.
	func montar(pai: Node3D, nome: String, mats: Dictionary, mat_padrao: Material, visivel := true, sombra := true) -> int:
		var no := Node3D.new()
		no.name = nome
		no.visible = visivel
		pai.add_child(no)
		var n := 0
		for ch in _sts:
			var malha := ArrayMesh.new()
			for mat in _sts[ch]:
				var s: SurfaceTool = _sts[ch][mat]
				var antes := malha.get_surface_count()
				s.generate_tangents()
				s.commit(malha)
				if malha.get_surface_count() > antes:
					malha.surface_set_material(antes, mats.get(mat, mat_padrao))
			if malha.get_surface_count() == 0:
				continue
			var mi := MeshInstance3D.new()
			mi.name = "%s_%d_%d" % [nome, ch.x, ch.y]
			mi.mesh = malha
			if not sombra:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			no.add_child(mi)
			n += malha.get_surface_count()
		return n
