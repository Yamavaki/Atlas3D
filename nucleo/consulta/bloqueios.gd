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
const POR_TIPO := {"parede": TUDO, "porta_fechada": TUDO, "janela": MOV, "porta_aberta": 0, "vao": 0, "guarda_corpo": MOV, "pilar": TUDO, "escada": MOV,
	"objeto": MOV, "objeto_tapa": MOV | VISAO, "nada": 0}
## Perfis de parede baixa: barram o movimento, não a visão nem a luz.
const PERFIL_BAIXO := {"guarda_corpo": "guarda_corpo", "ameia": "guarda_corpo", "meia": "guarda_corpo", "balaustrada": "guarda_corpo"}
const ALTURA_TAPA := 1.6  ## parede de perfil baixo mais alta que isto (muralha com ameias) tapa a visão
const SOBRA := 0.002  ## a parede passa 2 mm do nó: fecha os cantos contra erro de arredondamento
const CELULA := 4.0  ## tamanho do balde do índice espacial (m)

## [{a: Vector2, b: Vector2, tipo, id (trecho ou abertura), bloqueia: int, cota: float, y0, y1: float}]
## y0 e y1: de que altura a que altura (m, mundo) a peça vai. so_3d = pedaço que só a visão 3D usa
## (parede em cima da porta, embaixo da janela): as perguntas 2D por andar não olham para ele.
var segmentos: Array = []
## Escadas: [{id, construcao, pe: Vector2, cota_pe, topo: Vector2, cota_topo, comp (m), pes: [Vector2], topos: [Vector2],
## dentro_pe, dentro_topo, contornos, linha (linha do meio), pisadas: [{poli, y}] (um por degrau)}] (mundo).
## O caminho anda degrau por degrau pela linha (Caminho.casas_da_escada). "pes" e "topos" são as saídas possíveis
## em ordem de preferência (reto, depois pelos lados): a escada que termina numa parede sai de lado.
var ligacoes: Array = []
var _baldes := {}
var _baldes_meus = null  ## com_objetos: baldes já copiados desta cópia (null = todos são dela)
## Pisos dos andares de cima: cota -> [{caixa: Rect2, poli, furos: Array, construcao (id)}] (mundo). Andar mais baixo de
## cada construção é chão: anda-se em qualquer lugar (dentro e fora da casa).
var _pisos := {}
var _chao := {}  ## cotas que são chão
var _exata := {}  ## chave da cota (10 cm) -> a cota de verdade do andar (casa com base 2,13 m: 2,13, não 2,1)
var _vazios := {}  ## cota -> [poli (mundo)]: cômodos sem piso (vão de mezanino, pé-direito duplo)
## Panos de telhado para a linha de visão 3D: [{inv: Transform2D (mundo -> construção), y: altura da
## construção, caixa: Rect2 (mundo), pecas: Telhado.pecas, construcao (id), base (beiral mais baixo, na
## construção), pegadas: [{poli (mundo), y0, y1 (altura, mundo)}]}]
## por telhado. As pegadas servem para a névoa entre andares (o telhado tapa a vista de cima e de baixo).
var telhados: Array = []
## Tampos onde se sobe (mesa, cadeira, caixote: Catalogo.hitbox_tipo "sobe"): [{id, centro: Vector2, giro (rad,
## plano x-z), meia: Vector2 (meia pegada), y0 (onde está), y (topo)}] (mundo). A Superficies faz deles chão.
var topos: Array = []
var _topos_baldes := {}  ## balde (CELULA) -> [índice em topos]
## Chão contínuo (mapa com relevo, Etapa 7). null = mapa sem terreno: o andar mais baixo de cada casa é chão
## em todo lugar (como antes). Com terreno, o andar de baixo só tem piso dentro dos cômodos; fora deles
## pisa-se no terreno (Caminho: nó TERRENO), subindo ou descendo DEGRAU por casa.
var terreno: Terreno = null
var area_terreno := Rect2()  ## onde há chão (a área do terreno e as casas com folga, como na tela): fora é a beira do mapa
const DEGRAU := 0.5  ## m: o maior degrau que se sobe andando (do terreno para um piso e de volta)
const INCLINACAO_MAX := 45.0  ## graus: encosta mais íngreme que isto não se sobe (entre duas casas do terreno)
const AGUA_FUNDA := 1.0  ## m: água mais funda que isto não se atravessa andando
const CABECA := 2.2  ## m: piso de casa até esta altura acima do chão cobre o terreno (não se fica embaixo)


## Monta tudo a partir da receita. portas_abertas: {id_abertura: bool} (estado do jogo); sem ela vale
## o estado_inicial de cada porta.
static func da_receita(dados: Dictionary, portas_abertas := {}) -> Bloqueios:
	var bl := Bloqueios.new()
	var escondidas := Grupos.escondidas(dados)  # grupo desligado: como se não estivesse no mapa
	var chao := Terreno.de(dados)
	if typeof(dados.get("terreno")) == TYPE_DICTIONARY and not chao.vazio():
		bl.terreno = chao
		bl.area_terreno = chao.area()
		for c in dados.get("construcoes", []):
			if escondidas.has(String(c.get("id", ""))):
				continue
			var cx := Construcoes.caixa(c, 16.0)
			if cx.position.x != INF:
				bl.area_terreno = cx if bl.area_terreno.size == Vector2.ZERO else bl.area_terreno.merge(cx)
	for c in dados.get("construcoes", []):
		if escondidas.has(String(c.get("id", ""))):
			continue
		var xf := Construcoes.xf(c)
		var base := Construcoes.base(c)
		var andares: Array = c.get("andares", [])
		var mais_baixa := INF
		for a in andares:
			mais_baixa = minf(mais_baixa, float(a.get("cota_m", 0)))
		for a in andares:
			var cota := Construcoes.cota_mundo(c, a)
			var de_baixo := float(a.get("cota_m", 0)) <= mais_baixa + 0.01
			# no relevo, as paredes do andar de baixo descem até o chão (a fundação): não se passa por baixo
			bl._ate_o_chao = de_baixo and bl.terreno != null
			bl._andar(a, xf, cota, portas_abertas)
			bl._ate_o_chao = false
			bl._exata[_chave_cota(cota)] = cota
			if de_baixo and bl.terreno == null:
				bl._chao[_chave_cota(cota)] = true
			else:
				bl._pisos_do_andar(c, a, xf, cota, de_baixo)
		for a in andares:  # depois dos pisos: a saída da escada confere se há piso onde ela chega
			bl._escadas(c, a, xf, base)
		for t in c.get("telhados", []):
			var pecas := Telhado.pecas(t, 4)
			if pecas.is_empty():
				continue
			var caixa := Rect2()
			var pegadas: Array = []
			for k in pecas.size():
				var Pm: PackedVector2Array = xf * PackedVector2Array(pecas[k].poli)
				var cx := Vetor2D.caixa(Pm)
				caixa = cx if k == 0 else caixa.merge(cx)
				var y0 := INF
				var y1 := -INF
				for q: Vector2 in pecas[k].poli:
					var h := base + Telhado.altura_plano(pecas[k].plano, q)
					y0 = minf(y0, h)
					y1 = maxf(y1, h)
				pegadas.append({"poli": Pm, "y0": y0, "y1": y1})
			bl.telhados.append({"inv": xf.affine_inverse(), "y": base, "caixa": caixa, "pecas": pecas, "pegadas": pegadas,
				"construcao": String(c.get("id", "")), "base": Telhado.base_min(t),
				"chamines": Telhado.chamines(t, pecas).map(func(ch): return xf * PackedVector2Array(ch.poli))})
	bl._objetos(dados, escondidas)
	return bl


# ------------------------------------------------------------------ objetos (Etapa 8, A4)
## Objetos que barram (armário, estante, barril grande: Catalogo.hitbox_tipo "barra") viram as 4 bordas da
## pegada (caixa do catálogo girada), tipo "objeto" (só movimento) ou "objeto_tapa" (tapa a visão também).
## Da altura em que o objeto está até o topo dele. Os que sobem (mesa, cadeira) e os rasteiros não barram.
func _objetos(dados: Dictionary, escondidas: Dictionary) -> void:
	var cat := Catalogo.padrao()
	for o in dados.get("objetos", []):
		var id := String(o.get("id", ""))
		if escondidas.has(id):
			continue
		var e := cat.de(Catalogo.asset_de(o))
		var tipo := Catalogo.hitbox_tipo(e, o)
		if tipo == "sobe":
			_por_topo(o, id, Catalogo.tamanho(e, o), Catalogo.altura_topo(e, o))
		if tipo != "barra":
			continue
		var h: Dictionary = o.get("hitbox", {}) if typeof(o.get("hitbox")) == TYPE_DICTIONARY else {}
		var tapa := bool(h.get("tapa_visao", e.get("hitbox", {}).get("tapa_visao", false)))
		var tam := Catalogo.tamanho(e, o)
		var pos: Array = o.get("pos", [0, 0, 0])
		var c := Vector2(float(pos[0]), float(pos[2]))
		var y := float(pos[1])
		var giro := -deg_to_rad(float(o.get("giro", 0.0)))  # Basis(UP, giro) no plano x-z
		var P: Array = []
		for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			P.append(c + (q * Vector2(tam.x, tam.z) * 0.5).rotated(giro))
		_altura = Vector2(y, y + tam.y)
		for i in 4:
			_poe(P[i], P[(i + 1) % 4], "objeto_tapa" if tapa else "objeto", id, y)
			segmentos[-1]["objeto"] = true
	_formas(dados, escondidas)


## Formas modeladas (Etapa 8B, B5): OcupacaoFormas diz, no quadro da forma, as bordas que barram e os tampos
## onde se pisa; aqui só giram (y) e vão para o lugar. Bordas: tipo "objeto_tapa" (tapam a visão).
func _formas(dados: Dictionary, escondidas: Dictionary) -> void:
	OcupacaoFormas.preparar(dados.get("formas", []))
	for f in dados.get("formas", []):
		var id := String(f.get("id", ""))
		if escondidas.has(id):
			continue
		var oc := OcupacaoFormas.da_forma(f)
		if oc.is_empty():
			continue
		var pos := Formas._v3(f.get("pos"), Vector3.ZERO)
		var c := Vector2(pos.x, pos.z)
		var giro := -deg_to_rad(Formas._v3(f.get("giro"), Vector3.ZERO).y)
		var cota := pos.y + float(oc.base)
		for e in oc.bordas:
			_altura = Vector2(pos.y + float(e.y0), pos.y + float(e.y1))
			_poe(c + (e.a as Vector2).rotated(giro), c + (e.b as Vector2).rotated(giro), "objeto_tapa", id, cota)
			segmentos[-1]["objeto"] = true
		for t in oc.topos:
			_guardar_topo({"id": id, "centro": c + (t.centro as Vector2).rotated(giro), "giro": giro, "meia": t.meia,
				"y0": cota, "y": pos.y + float(t.y)})


func _por_topo(o: Dictionary, id: String, tam: Vector3, topo: float) -> void:
	var pos: Array = o.get("pos", [0, 0, 0])
	_guardar_topo({"id": id, "centro": Vector2(float(pos[0]), float(pos[2])), "giro": -deg_to_rad(float(o.get("giro", 0.0))),
		"meia": Vector2(tam.x, tam.z) * 0.5, "y0": float(pos[1]), "y": float(pos[1]) + topo})


func _guardar_topo(t: Dictionary) -> void:
	var r := float(t.meia.length())
	var i := topos.size()
	topos.append(t)
	for k in _baldes_de(t.centro - Vector2(r, r), t.centro + Vector2(r, r)):
		if not _topos_baldes.has(k):
			_topos_baldes[k] = []
		_topos_baldes[k].append(i)


## Os tampos que cobrem o ponto (folga em m, para fora da pegada) ou cujo centro está na caixa dada.
func topos_em(p: Vector2, casa := Rect2(), folga := 0.0) -> Array:
	var saida: Array = []
	for i: int in _topos_baldes.get(Vector2i(floori(p.x / CELULA), floori(p.y / CELULA)), []):
		var t: Dictionary = topos[i]
		var l: Vector2 = (p - t.centro).rotated(-float(t.giro)).abs()
		if (l.x <= t.meia.x + folga and l.y <= t.meia.y + folga) or casa.has_point(t.centro):
			saida.append(t)
	return saida


## O tampo (Bloqueios.topos) que o raio acerta primeiro, antes de t_max: {t, topo}; {} se nenhum.
## pula(topo) -> bool deixa de fora os que não aparecem (andar cortado).
func topo_no_raio(o: Vector3, d: Vector3, t_max := INF, pula := Callable()) -> Dictionary:
	var melhor := {}
	if d.y > -1e-4:
		return melhor
	for t in topos:
		var k := (float(t.y) - o.y) / d.y
		if k <= 0.0 or k >= t_max:
			continue
		var q := Vector2(o.x + d.x * k, o.z + d.z * k)
		var l: Vector2 = (q - t.centro).rotated(-float(t.giro)).abs()
		if l.x > t.meia.x or l.y > t.meia.y or (pula.is_valid() and pula.call(t)):
			continue
		t_max = k
		melhor = {"t": k, "topo": t}
	return melhor


static func _chave_topo(t: Dictionary) -> String:
	return "%s|%s|%s|%s|%s" % [t.centro, t.giro, t.meia, t.y0, t.y]


## Cópia com os objetos da receita no lugar dos de antes (mover ou pôr um armário numa cidade inteira sem
## remontar as casas). Divide o resto com esta (as listas dos baldes tocados são copiadas antes de mudar):
## esta não muda. A caixa (mundo) do que mudou fica em meta "caixa_mudou" (vazia se nada barrava).
func com_objetos(dados: Dictionary) -> Bloqueios:
	var bl := Bloqueios.new()
	for campo in ["ligacoes", "_pisos", "_chao", "_exata", "_vazios", "telhados", "terreno", "area_terreno"]:
		bl.set(campo, get(campo))
	bl.segmentos = segmentos.duplicate()
	bl._baldes = _baldes.duplicate()
	bl._baldes_meus = {}
	var velhos := {}  ## chave da borda -> borda (as que não voltarem iguais mudaram)
	for i in bl.segmentos.size():
		var s: Dictionary = bl.segmentos[i]
		if s.has("objeto"):
			bl.segmentos[i] = {"a": s.a, "b": s.b, "tipo": "nada", "id": "", "bloqueia": 0, "cota": s.cota, "y0": 0.0, "y1": 0.0, "so_3d": true}
			velhos[_chave_borda(s)] = s
	var antes := bl.segmentos.size()
	bl._objetos(dados, Grupos.escondidas(dados))
	var caixa := Rect2(Vector2.INF, Vector2.ZERO)
	var topos_velhos := {}
	for t in topos:
		topos_velhos[_chave_topo(t)] = t
	for t in bl.topos:
		if not topos_velhos.erase(_chave_topo(t)):
			caixa = _juntar(caixa, t.centro - Vector2.ONE * t.meia.length(), t.centro + Vector2.ONE * t.meia.length())
	for t in topos_velhos.values():
		caixa = _juntar(caixa, t.centro - Vector2.ONE * t.meia.length(), t.centro + Vector2.ONE * t.meia.length())
	for i in range(antes, bl.segmentos.size()):
		var s: Dictionary = bl.segmentos[i]
		if not velhos.erase(_chave_borda(s)):
			caixa = _juntar(caixa, s.a, s.b)
	for s in velhos.values():
		caixa = _juntar(caixa, s.a, s.b)
	bl.set_meta("caixa_mudou", Rect2() if caixa.position.x == INF else caixa.grow(0.5))
	return bl


static func _chave_borda(s: Dictionary) -> String:
	return "%s|%s|%s|%s|%s|%s" % [s.a, s.b, s.tipo, s.cota, s.y0, s.y1]


static func _juntar(caixa: Rect2, a: Vector2, b: Vector2) -> Rect2:
	var r := Rect2(a, Vector2.ZERO).expand(b)
	return r if caixa.position.x == INF else caixa.merge(r)


## Cópia com a porta aberta ou fechada, sem remontar a receita (abrir porta no jogo de uma cidade inteira).
## A cópia divide tudo com esta, menos a lista de segmentos (rasa, com os da porta trocados): esta não muda,
## então quem estiver lendo esta noutro núcleo continua certo. null se a porta não está aqui.
## A caixa (mundo) do que mudou fica em meta "caixa_mudou".
func com_porta(id: String, aberta: bool) -> Bloqueios:
	var tipo := "porta_aberta" if aberta else "porta_fechada"
	var novos := segmentos.duplicate()
	var caixa := Rect2(Vector2.INF, Vector2.ZERO)
	for i in novos.size():
		var s: Dictionary = novos[i]
		if String(s.id) != id or not String(s.tipo).begins_with("porta_"):
			continue
		var t := s.duplicate()
		t.tipo = tipo
		t.bloqueia = int(POR_TIPO[tipo])
		novos[i] = t
		var r := Rect2(t.a, Vector2.ZERO).expand(t.b)
		caixa = r if caixa.position.x == INF else caixa.merge(r)
	if caixa.position.x == INF:
		return null
	var bl := Bloqueios.new()
	for campo in ["ligacoes", "_baldes", "_pisos", "_chao", "_exata", "_vazios", "telhados", "topos", "_topos_baldes", "terreno", "area_terreno"]:
		bl.set(campo, get(campo))
	bl.segmentos = novos
	bl.set_meta("caixa_mudou", caixa)
	return bl


static func _chave_cota(cota: float) -> int:
	return roundi(cota * 10.0)


## Altura (mundo) do telhado no ponto p (mundo): o pano mais alto de todos os telhados ali; NAN se não há
## telhado. O telhado é um andar a mais: o token pode ficar em cima dele (Caminho.achar_andares).
func telhado_em(p: Vector2) -> float:
	return float(telhado_pano(p).get("y", NAN))


## O pano de telhado mais alto no ponto p (mundo): {y (mundo), construcao}; {} sem telhado (ou na chaminé).
func telhado_pano(p: Vector2) -> Dictionary:
	var h := NAN
	var dono := ""
	for tl in telhados:
		if not (tl.caixa as Rect2).has_point(p):
			continue
		var na_chamine := false
		for P: PackedVector2Array in tl.get("chamines", []):
			na_chamine = na_chamine or Geometry2D.is_point_in_polygon(p, P)
		if na_chamine:
			return {}  # em cima da chaminé não se fica (ela barra quem anda no telhado)
		var y := Telhado.altura_em(tl.pecas, (tl.inv as Transform2D) * p)
		if not is_nan(y) and (is_nan(h) or float(tl.y) + y > h):
			h = float(tl.y) + y
			dono = String(tl.construcao)
	return {} if is_nan(h) else {"y": h, "construcao": dono}


## Quem está na altura "cota" no ponto p está em cima de um telhado (e não num andar nem num degrau)?
func no_telhado(p: Vector2, cota: float) -> bool:
	var h := telhado_em(p)
	if is_nan(h) or absf(h - cota) > 0.3:
		return false
	for n in niveis():
		if absf(float(n) - cota) < 0.05 and tem_piso(p, float(n)):
			return false  # telhado plano rente a um terraço: conta como o andar
	return true


## O andar de quem está em p na altura cota: em cima do telhado, o último andar embaixo dele; senão o
## andar mais perto (andar_de: num degrau, o andar mais perto).
func andar_do_token(p: Vector2, cota: float) -> float:
	return andar_sob(cota) if no_telhado(p, cota) else andar_de(cota)


## O andar de baixo mais perto de uma altura (o mais alto que não passa dela): o do token em cima do
## telhado é o último andar da casa embaixo dele.
func andar_sob(cota: float) -> float:
	var melhor := NAN
	for n in niveis():
		if float(n) <= cota + 0.05:
			melhor = float(n)
	return niveis()[0] if is_nan(melhor) else melhor


## A cota é chão (o andar mais baixo de alguma construção: pisa-se em qualquer lugar)?
func e_chao(cota: float) -> bool:
	return _chao.has(_chave_cota(cota)) or (_pisos.is_empty() and absf(cota) < 0.05 and terreno == null)


# ------------------------------------------------------------------ terreno
## Altura do terreno no ponto p (mundo); NAN sem terreno.
func chao_em(p: Vector2) -> float:
	return terreno.altura_em(p) if terreno else NAN


## Dá para ficar em pé no terreno em p? Não em furo, não em água funda e não embaixo do piso de uma casa
## (o piso de um andar até CABECA m acima do chão cobre o terreno: ali se está na casa, não embaixo dela).
func terreno_andavel(p: Vector2) -> bool:
	if terreno == null or not area_terreno.has_point(p) or terreno.no_furo(p):
		return false
	var h := terreno.altura_em(p)
	var agua := terreno.agua_em(p)
	if not is_nan(agua) and agua - h > AGUA_FUNDA:
		return false
	if not piso_perto(p, 0.01):
		return true
	for k in _pisos:
		var y := float(_exata.get(k, float(k) / 10.0))
		if y < h - DEGRAU:
			continue
		var pz := piso_em(p, y)
		var yr := y + altura_relevo(pz, p)  # caverna: o chão de verdade (túnel fundo embaixo do morro)
		if not pz.is_empty() and pz.has("relevo"):
			if yr + float(pz["teto"]) < h - 0.2:
				continue  # a rocha da caverna fica toda embaixo do chão: anda-se por cima
			return false  # a caverna sai do chão aqui (boca, parte rasa): ali se está nela
		# debaixo do andar de baixo de uma casa (mesmo alto, numa fundação): é a fundação, não se fica ali
		if not pz.is_empty() and (yr <= h + CABECA or pz.get("de_baixo", false)):
			return false
	return true


## Dá para ir andando no terreno de a (altura ha) até b (hb)? Degrau de até DEGRAU, ou encosta de até
## INCLINACAO_MAX (o que for maior para a distância).
static func sobe(a: Vector2, ha: float, b: Vector2, hb: float) -> bool:
	return absf(hb - ha) <= maxf(DEGRAU, a.distance_to(b) * tan(deg_to_rad(INCLINACAO_MAX))) + 1e-3


## Há piso de algum andar perto de p (dentro da caixa de um piso, com "folga" m)? Barato: o caminho no
## terreno só procura porta e varanda onde isto dá sim.
func piso_perto(p: Vector2, folga := 1.6) -> bool:
	for k in _pisos:
		for pz in _pisos[k]:
			if (pz.caixa as Rect2).grow(folga).has_point(p):
				return true
	return false


## Quem está em p na altura cota está em pé no terreno (e não num andar, degrau ou telhado)?
func no_terreno(p: Vector2, cota: float) -> bool:
	return terreno != null and absf(terreno.altura_em(p) - cota) < 0.35 and terreno_andavel(p)


## Pisos de um andar de cima: [{caixa, poli, furos}] (mundo). Vazio para chão ou cota sem andar.
func pisos_em(cota: float) -> Array:
	return _pisos.get(_chave_cota(cota), [])


## Cômodos sem piso de um andar (vão de mezanino, pé-direito duplo): [poli] (mundo).
func vazios_em(cota: float) -> Array:
	return _vazios.get(_chave_cota(cota), [])


## As cotas (m) em que há andar, da mais baixa à mais alta.
func niveis() -> Array:
	var vistos := {}
	for k in _chao:
		vistos[k] = true
	for k in _pisos:
		vistos[k] = true
	if vistos.is_empty():
		vistos[0] = true
	var saida: Array = vistos.keys().map(func(k): return float(_exata.get(k, k / 10.0)))
	saida.sort()
	return saida


## Os níveis (como niveis()) que têm piso dentro da caixa (mundo). Chão sem piso (mapa sem terreno) conta
## sempre. Serve para a névoa entre andares não olhar o andar de uma casa a 50 m (custava 100-400 ms por
## casa andada dentro de casa no mapa com várias casas).
## construcao: só os pisos dessa construção (a casa do token; as outras o olho 3D já vê).
func niveis_perto(caixa: Rect2, construcao := "") -> Array:
	var saida: Array = []
	for n in niveis():
		var k := _chave_cota(float(n))
		if _chao.has(k) or not _pisos.has(k):
			saida.append(n)
			continue
		for pz in _pisos[k]:
			if construcao != "" and String(pz.get("construcao", "")) != construcao:
				continue
			if (pz.caixa as Rect2).intersects(caixa):
				saida.append(n)
				break
	return saida


## O andar (cota de niveis()) mais perto de uma altura qualquer: o token num degrau da escada conta como
## do andar mais perto (no meio exato, o de baixo). Serve para visão, névoa e paredes de quem está na escada.
func andar_de(cota: float) -> float:
	var melhor := 0.0
	var dist := INF
	for n in niveis():
		var d := absf(float(n) - cota)
		if d < dist - 1e-6:
			dist = d
			melhor = float(n)
	return melhor


## O ponto p (mundo) está em cima ou embaixo de uma escada que sai do andar "cota"? Ali não se anda pelo
## chão: quem está na casa está num degrau (Caminho.achar_andares).
## tambem_topo = true: vale também para o andar onde a escada chega (o buraco no piso de cima).
func na_escada(p: Vector2, cota := 0.0, tambem_topo := false) -> bool:
	for lg in ligacoes:
		if absf(float(lg.cota_pe) - cota) > 0.5 and not (tambem_topo and absf(float(lg.cota_topo) - cota) <= 0.5):
			continue
		for P: PackedVector2Array in lg.get("contornos", []):
			if Geometry2D.is_point_in_polygon(p, P):
				return true
	return false


## Dá para ficar em pé no ponto p (mundo) no andar "cota"? Chão: sempre. Andar de cima: só em cima
## de um cômodo com piso (não no vazio do mezanino nem no buraco da escada).
func tem_piso(p: Vector2, cota := 0.0) -> bool:
	var k := _chave_cota(cota)
	if _chao.has(k) or (_pisos.is_empty() and absf(cota) < 0.05 and terreno == null):
		return true
	return not piso_em(p, cota).is_empty()


## A construção do piso do andar "cota" em p, contando os furos (escada) como dele; "" fora de casa.
func construcao_em(p: Vector2, cota := 0.0) -> String:
	for pz in _pisos.get(_chave_cota(cota), []):
		if pz.caixa.has_point(p) and Geometry2D.is_point_in_polygon(p, pz.poli):
			return String(pz.get("construcao", ""))
	return ""


## O piso de um andar de cima debaixo de p (fora dos furos): {caixa, poli, furos, construcao}; {} se não há.
## O chão "em todo lugar" (andar mais baixo sem terreno) não é piso daqui: veja tem_piso.
func piso_em(p: Vector2, cota := 0.0) -> Dictionary:
	for pz in _pisos.get(_chave_cota(cota), []):
		if not pz.caixa.has_point(p) or not Geometry2D.is_point_in_polygon(p, pz.poli):
			continue
		var no_furo := false
		for f in pz.furos:
			if Geometry2D.is_point_in_polygon(p, f):
				no_furo = true
				break
		if not no_furo:
			return pz
	return {}


## Altura (mundo) do piso do andar "cota" em p: a cota, mais o relevo do chão nas cavernas.
func altura_piso(p: Vector2, cota := 0.0) -> float:
	var pz := piso_em(p, cota)
	return cota + altura_relevo(pz, p)


## Quanto o chão do piso pz sobe (ou desce) da cota em p; 0 sem relevo.
static func altura_relevo(pz: Dictionary, p: Vector2) -> float:
	if pz.is_empty() or not pz.has("relevo"):
		return 0.0
	return (pz["relevo"] as Relevo).altura_em((pz["inv"] as Transform2D) * p)


func _pisos_do_andar(c: Dictionary, a: Dictionary, xf: Transform2D, cota: float, de_baixo := false) -> void:
	var buracos: Array = []
	for b in c.get("andares", []):
		for esc in b.get("escadas", []):
			if is_same(EdicaoEscadas.chegada(c, b, esc), a):
				for P in EdicaoEscadas.contorno(esc):
					buracos.append(xf * PackedVector2Array(P))
	var lista: Array = _pisos.get(_chave_cota(cota), [])
	for q in Planta.do_andar(a).comodos:
		if q.vazio:
			var vs: Array = _vazios.get(_chave_cota(cota), [])
			vs.append(xf * PackedVector2Array(q.contorno))
			_vazios[_chave_cota(cota)] = vs
			continue
		var P: PackedVector2Array = xf * PackedVector2Array(q.contorno)
		var furos: Array = buracos.duplicate()
		for f in q.furos:
			furos.append(xf * PackedVector2Array(f))
		var pz := {"caixa": Vetor2D.caixa(P), "poli": P, "furos": furos, "construcao": String(c.get("id", "")), "de_baixo": de_baixo}
		if a.has("relevo"):  # caverna: chão irregular (altura somada à cota, no espaço da construção)
			pz["relevo"] = Relevo.de(a)
			pz["inv"] = xf.affine_inverse()
			pz["teto"] = EdicaoCavernas.teto_de(q)
		lista.append(pz)
	_pisos[_chave_cota(cota)] = lista


## Laterais da escada barram o movimento no andar de baixo (entra-se só pelo pé); a escada vira uma ligação.
func _escadas(c: Dictionary, a: Dictionary, xf: Transform2D, base_y: float) -> void:
	var cota := base_y + float(a.get("cota_m", 0))
	for esc in a.get("escadas", []):
		var alt := EdicaoEscadas.altura(c, a, esc)
		if alt <= 0.01:
			continue
		var id := String(esc.get("id", ""))
		var L := EdicaoEscadas.linha(esc)
		var meia := float(esc.get("largura_m", EdicaoEscadas.LARGURA)) * 0.5
		var caracol := String(esc.get("tipo", "linha")) == "caracol"
		_altura = Vector2(cota, cota + alt)
		var u0 := (L[1] - L[0]).normalized() if L.size() >= 2 else Vector2.RIGHT
		var pe_a := L[0] - Vector2(-u0.y, u0.x) * meia
		var pe_b := L[0] + Vector2(-u0.y, u0.x) * meia
		for P in EdicaoEscadas.contorno(esc):
			for i in P.size():
				var p: Vector2 = P[i]
				var q: Vector2 = P[(i + 1) % P.size()]
				if not caracol and Vetor2D.dist_seg((p + q) * 0.5, pe_a, pe_b) < 0.01:
					continue  # o pé fica aberto
				_poe(xf * p, xf * q, "escada", id, cota)
		var pt := EdicaoEscadas.pontas(esc)
		var lg := {"id": id, "construcao": String(c.get("id", "")), "pe": xf * Vector2(pt.pe), "cota_pe": cota, "topo": xf * Vector2(pt.topo), "cota_topo": cota + alt, "comp": float(pt.comp)}
		lg.pes = [lg.pe]
		lg.topos = [lg.topo]
		lg.dentro_pe = lg.pe
		lg.dentro_topo = lg.topo
		lg.contornos = EdicaoEscadas.contorno(esc).map(func(P: PackedVector2Array) -> PackedVector2Array: return xf * P)
		# para andar degrau por degrau: a linha do meio e o piso de cada degrau (mundo, altura do topo)
		lg.linha = xf * L
		lg.pisadas = []
		for dg in EdicaoEscadas.degraus(esc, alt):
			var Pd: PackedVector2Array = dg.poligono if dg.has("poligono") else PackedVector2Array([dg.a, dg.b, dg.c, dg.d])
			lg.pisadas.append({"poli": xf * Pd, "y": cota + float(dg.y1)})
		if not caracol and L.size() >= 2:
			var u1 := (L[-1] - L[-2]).normalized()
			var w0 := Vector2(-u0.y, u0.x)
			var w1 := Vector2(-u1.y, u1.x)
			lg.dentro_pe = xf * (L[0] + u0 * 0.3)
			lg.dentro_topo = xf * (L[-1] - u1 * 0.3)
			for lado in [meia + 0.5, meia + 1.0]:
				for sinal in [1.0, -1.0]:
					lg.pes.append(xf * (L[0] + u0 * 0.5 + w0 * lado * sinal))
					lg.topos.append(xf * (L[-1] - u1 * 0.5 + w1 * lado * sinal))
		ligacoes.append(lg)


func _andar(a: Dictionary, xf: Transform2D, cota: float, portas_abertas: Dictionary) -> void:
	a = Planta.expandir(a)  # parede curva: os pedacinhos retos (iguais em todo nível gráfico)
	var nos := Planta.pontos(a)
	var pe := float(a.get("pe_direito_m", EdicaoAndares.PE_DIREITO))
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
		var alt := EdicaoAndares.altura_trecho(t, pe)
		if alt > ALTURA_TAPA:
			tipo_parede = "parede"  # muralha alta com ameias: o corpo tapa (os dentes ficam acima do olho)
		_altura = Vector2(cota, cota + alt)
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
			var y0 := cota + float(ab.get("peitoril_m", 0.0))
			var y1 := minf(y0 + float(ab.get("altura_m", 2.1)), cota + alt)
			_altura = Vector2(y0, y1)
			_poe(p0 + u * s0, p0 + u * s1, tipo, String(ab.get("id", "")), cota)
			# parede embaixo e em cima do buraco: só para a visão 3D
			_altura = Vector2(cota, y0)
			if y0 > cota + 0.01:
				_poe(p0 + u * s0, p0 + u * s1, tipo_parede, id, cota, true)
			_altura = Vector2(y1, cota + alt)
			if y1 < cota + alt - 0.01:
				_poe(p0 + u * s0, p0 + u * s1, tipo_parede, id, cota, true)
			_altura = Vector2(cota, cota + alt)
			cursor = s1 - SOBRA
		_poe(p0 + u * cursor, p0 + u * (comp + SOBRA), tipo_parede, id, cota)
	_altura = Vector2(cota, cota + pe)
	for pil in a.get("pilares", []):
		var P := EdicaoAndares.contorno_pilar(pil)
		for i in P.size():
			_poe(xf * P[i], xf * P[(i + 1) % P.size()], "pilar", String(pil.get("id", "")), cota)


var _altura := Vector2(0, 3)  ## y0, y1 da próxima peça (quem monta acerta antes de pôr)
var _ate_o_chao := false  ## peças que começam no piso descem até bem embaixo (andar de baixo no relevo)


func _poe(a: Vector2, b: Vector2, tipo: String, id: String, cota: float, so_3d := false) -> void:
	var s := {"a": a, "b": b, "tipo": tipo, "id": id, "bloqueia": int(POR_TIPO.get(tipo, TUDO)), "cota": cota,
		"y0": -1.0e4 if _ate_o_chao and _altura.x <= cota + 0.01 else _altura.x, "y1": _altura.y}
	if so_3d:
		s["so_3d"] = true
	var i := segmentos.size()
	segmentos.append(s)
	for k in _baldes_de(a, b):
		if not _baldes.has(k):
			_baldes[k] = []
		elif _baldes_meus != null and not _baldes_meus.has(k):
			_baldes[k] = (_baldes[k] as Array).duplicate()  # a lista é dividida com os Bloqueios de antes
		if _baldes_meus != null:
			_baldes_meus[k] = true
		_baldes[k].append(i)


## Não há peça nenhuma (parede, porta, escada... de qualquer andar) perto do trecho de a até b? Atalho para
## quem anda longe das casas (terreno aberto): nada para conferir.
func sem_pecas(a: Vector2, b: Vector2) -> bool:
	for x in range(floori(minf(a.x, b.x) / CELULA), floori(maxf(a.x, b.x) / CELULA) + 1):
		for z in range(floori(minf(a.y, b.y) / CELULA), floori(maxf(a.y, b.y) / CELULA) + 1):
			if _baldes.has(Vector2i(x, z)):
				return false
	return true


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
			if (s.bloqueia & mascara) == 0 or absf(s.cota - cota) > 0.5 or s.has("so_3d"):
				continue
			if Geometry2D.segment_intersects_segment(a, b, s.a, s.b) != null:
				return s
	return {}


## Linha de visão em 3D (de olho a olho, em andares diferentes ou de fora para dentro): a reta de a até b
## passa por alguma parede, pilar, porta fechada (na altura certa) ou atravessa uma laje com piso?
## Janela, guarda-corpo baixo e vão deixam ver; o vazio do mezanino e o buraco da escada também.
## O telhado barra também (os panos; o oitão ainda não). Primeiro passo para atacar de um andar no outro.
## so_paredes: só paredes, pilares e portas (andar em cima do telhado: o pano e a laje não contam).
func cruza_3d(a: Vector3, b: Vector3, mascara := VISAO, so_paredes := false) -> bool:
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	var comp := a2.distance_to(b2)
	var vistos := {}
	for k in _baldes_de(a2, b2):
		for i in _baldes.get(k, []):
			if vistos.has(i):
				continue
			vistos[i] = true
			var s: Dictionary = segmentos[i]
			if (s.bloqueia & mascara) == 0:
				continue
			var p = Geometry2D.segment_intersects_segment(a2, b2, s.a, s.b)
			if p == null:
				continue
			var t: float = a2.distance_to(p) / comp if comp > 1e-6 else 0.0
			var h := lerpf(a.y, b.y, t)
			if h >= float(s.get("y0", s.cota)) - 1e-3 and h <= float(s.get("y1", s.cota + 3.0)) + 1e-3:
				return true
	if so_paredes:
		return false
	# telhados: a reta atravessa um pano (de baixo para cima ou de cima para baixo)
	var caixa_ab := Rect2(a2, Vector2.ZERO).expand(b2)
	for tl in telhados:
		if not (tl.caixa as Rect2).intersects(caixa_ab):
			continue
		var inv: Transform2D = tl.inv
		var la: Vector2 = inv * a2
		var lb: Vector2 = inv * b2
		var ya := a.y - float(tl.y)
		var yb := b.y - float(tl.y)
		for pc in tl.pecas:
			var cp: Vector3 = pc.plano
			# altura da reta menos a do pano, ao longo de t: f(t) = f0 + (f1 - f0) t
			var f0 := ya - Telhado.altura_plano(cp, la)
			var f1 := yb - Telhado.altura_plano(cp, lb)
			if f0 * f1 >= 0.0:
				continue
			var t := f0 / (f0 - f1)
			if Geometry2D.is_point_in_polygon(la.lerp(lb, t), pc.poli):
				return true
	# lajes: a reta passa pela altura de um andar de cima num lugar onde há piso
	for k in _pisos:
		var y := float(_exata.get(k, float(k) / 10.0))
		if (a.y - y) * (b.y - y) >= 0.0:
			continue
		var t := (y - a.y) / (b.y - a.y)
		if tem_piso(a2.lerp(b2, t), y):
			return true
	return false


func cruza(a: Vector2, b: Vector2, mascara := MOV, cota := 0.0) -> bool:
	return not o_que_barra(a, b, mascara, cota).is_empty()


## O mesmo, sem contar os segmentos de um id (a própria escada, para achar a saída dela).
func cruza_sem(a: Vector2, b: Vector2, ignora: String, mascara := MOV, cota := 0.0) -> bool:
	for s in perto(Rect2(a, Vector2.ZERO).expand(b).grow(0.01), mascara, cota):
		if String(s.id) != ignora and Geometry2D.segment_intersects_segment(a, b, s.a, s.b) != null:
			return true
	return false


## Segmentos que barram "mascara" no andar "cota" e tocam o retângulo (sem repetir).
## Para quem está em cima de um telhado (olho na altura "olho", mundo): o que é mais alto que o olho e tapa a
## vista, de qualquer andar: paredes cujo topo passa do olho e a borda de telhados mais altos (menos o
## telhado debaixo de "origem").
func perto_acima(caixa: Rect2, olho: float, origem: Vector2, mascara := VISAO) -> Array:
	var saida: Array = []
	var vistos := {}
	for k in _baldes_de(caixa.position, caixa.end):
		for i in _baldes.get(k, []):
			if vistos.has(i):
				continue
			vistos[i] = true
			var s: Dictionary = segmentos[i]
			if (s.bloqueia & mascara) != 0 and float(s.get("y1", s.cota + 3.0)) > olho:
				saida.append(s)
	for tl in telhados:
		if not (tl.caixa as Rect2).intersects(caixa):
			continue
		for pg in tl.pegadas:
			var P: PackedVector2Array = pg.poli
			if float(pg.y1) <= olho or Geometry2D.is_point_in_polygon(origem, P):
				continue
			for j in P.size():
				saida.append({"a": P[j], "b": P[(j + 1) % P.size()], "tipo": "telhado", "bloqueia": TUDO, "cota": float(pg.y0)})
	return saida


func perto(caixa: Rect2, mascara := VISAO, cota := 0.0) -> Array:
	var saida: Array = []
	var vistos := {}
	for k in _baldes_de(caixa.position, caixa.end):
		for i in _baldes.get(k, []):
			if vistos.has(i):
				continue
			vistos[i] = true
			var s: Dictionary = segmentos[i]
			if (s.bloqueia & mascara) != 0 and absf(s.cota - cota) <= 0.5 and not s.has("so_3d"):
				saida.append(s)
	return saida
