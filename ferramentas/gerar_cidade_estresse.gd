extends SceneTree
## Mapa de ESTRESSE: res://mapas/cidade_estresse.json, cidade de 200 × 200 m para medir o construtor e o jogo
## no pior caso. Relevo acidentado com um morro grande (cidade alta), rio cortando a cidade, lago, pintura em
## camadas (ruas de terra, pedra nas encostas, areia na beira d'água); quarteirões 2 × 2 lotes com casas de
## 1, 2 e 3 andares (paredes internas, portas, janelas, escada reta e caracol, telhado automático), casas em
## platôs aplanados, casas assentadas na encosta (fundação) e algumas tortas; grupos por casa, por quarteirão e
## a cidade toda; tochas nas esquinas, barris e caixotes nas ruas e tokens espalhados.
## Monta tudo com as mesmas funções do editor (cada passo passa pelo Historico, como no editor).
##   godot --headless --path . -s res://ferramentas/gerar_cidade_estresse.gd [-- semente]

const LADO := 200.0
const PERIODO := 28.0  ## quarteirão (22 m = 2 lotes de 11 m) + rua de 6 m
const LOTE := 11.0
const RUA0 := 3.0  ## eixo da primeira rua
const SAIDA := "res://mapas/cidade_estresse.json"

var rng := RandomNumberGenerator.new()
var dados: Dictionary
var h: Historico
var conta := {"casas": 0, "andares": 0, "escadas": 0, "tortas": 0, "assentadas": 0, "aplanadas": 0, "puladas_agua": 0, "puladas_encosta": 0}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	rng.seed = int(args[0]) if args.size() > 0 else 2026
	var t0 := Time.get_ticks_msec()
	dados = Receita.nova("Cidade de estresse", 1.0)
	dados.nome = "Estresse - cidade 200 x 200"
	var exemplo := Receita.ler("res://mapas/sobrado_teste.json")
	if exemplo.erros.is_empty():
		dados.materiais = exemplo.dados.get("materiais", {}).duplicate(true)
	h = Historico.new(dados)
	_relevo()
	var t1 := Time.get_ticks_msec()
	var quarteiroes := _cidade()
	var t2 := Time.get_ticks_msec()
	_pintura()
	_ruas_e_tokens()
	_grupos(quarteiroes)
	var erros: Array = Receita.validar(dados).erros
	if not erros.is_empty():
		push_error(str(erros.slice(0, 10)))
	Receita.gravar(SAIDA, dados)
	var paredes := 0
	var aberturas := 0
	for c in dados.construcoes:
		for a in c.andares:
			paredes += a.trechos.size()
			aberturas += a.get("aberturas", []).size()
	print("gravado %s em %.1f s (relevo %.1f s, casas %.1f s)" % [SAIDA, (Time.get_ticks_msec() - t0) / 1000.0, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0])
	print("  %d construções, %d andares, %d paredes, %d aberturas, %d escadas" % [dados.construcoes.size(), conta.andares, paredes, aberturas, conta.escadas])
	print("  tortas %d, assentadas (fundação) %d, aplanadas %d; lotes pulados: água %d, encosta %d" % [conta.tortas, conta.assentadas, conta.aplanadas, conta.puladas_agua, conta.puladas_encosta])
	print("  %d blocos de terreno, %d águas, %d luzes, %d objetos, %d tokens, %d grupos" % [dados.terreno.blocos.size(), dados.terreno.aguas.size(), dados.luzes.size(), dados.objetos.size(), dados.tokens_iniciais.size(), dados.grupos.size()])
	quit()


# ------------------------------------------------------------------ relevo
func _relevo() -> void:
	var area := Rect2(0, 0, LADO, LADO)
	_faz(EdicaoTerreno.gerar(dados, "acidentado", area, {"semente": 11, "amplitude_m": 5.0, "escala_m": 55.0}))
	h.exec([Operacoes.muda(dados, ["terreno"], {"area_m": [0, 0, LADO, LADO]})], "área")
	# morro grande a nordeste (cidade alta) e um morrinho a oeste
	_faz(EdicaoTerreno.pincel(dados, "subir", Vector2(160, 38), 48.0, 10.0))
	_faz(EdicaoTerreno.pincel(dados, "subir", Vector2(150, 30), 26.0, 5.0))
	_faz(EdicaoTerreno.pincel(dados, "subir", Vector2(30, 40), 24.0, 4.5))
	# baixada ao sul (onde fica o lago)
	_faz(EdicaoTerreno.pincel(dados, "descer", Vector2(60, 175), 40.0, 3.0))
	_faz(EdicaoTerreno.nova_camada(dados, "Areia", "areia"))
	_faz(EdicaoTerreno.lago(dados, _circulo(Vector2(52, 172), 17.0), 2.2))
	_faz(EdicaoTerreno.rio(dados, PackedVector2Array([Vector2(0, 112), Vector2(40, 104), Vector2(78, 120), Vector2(118, 112), Vector2(160, 128), Vector2(200, 120)]), 7.0, 1.8))


# ------------------------------------------------------------------ casas
## Quarteirões 2 × 2 lotes. Devolve {chave "i,j": [ids das casas]}.
func _cidade() -> Dictionary:
	var t := Terreno.de(dados)
	var quarteiroes := {}
	var n := int(LADO / PERIODO)
	for qj in n:
		for qi in n:
			if qi == 3 and qj == 2:
				continue  # praça
			var x0 := RUA0 + 3.0 + qi * PERIODO
			var z0 := RUA0 + 3.0 + qj * PERIODO
			var ids: Array = []
			for lj in 2:
				for li in 2:
					var lote := Rect2(x0 + li * LOTE, z0 + lj * LOTE, LOTE, LOTE)
					if lote.end.x > LADO - 1.0 or lote.end.y > LADO - 1.0:
						continue
					var id := _lote(t, lote, lj == 0)
					if id != "":
						ids.append(id)
			if not ids.is_empty():
				quarteiroes["%d,%d" % [qi, qj]] = ids
	return quarteiroes


## Uma casa no lote (frente para a rua de cima se norte, senão para a de baixo). Devolve o id ou "".
func _lote(t: Terreno, lote: Rect2, norte: bool) -> String:
	var baixo := INF
	var alto := -INF
	var x := lote.position.x - 2.0
	while x <= lote.end.x + 2.0:
		var z := lote.position.y - 2.0
		while z <= lote.end.y + 2.0:
			var p := Vector2(x, z)
			if not is_nan(t.agua_em(p)):
				conta.puladas_agua += 1
				return ""
			var y := t.altura_em(p)
			baixo = minf(baixo, y)
			alto = maxf(alto, y)
			z += 2.0
		x += 2.0
	# perto do rio a margem é cavada: confere a água um pouco mais longe
	for d in [Vector2(0, -6), Vector2(0, 6), Vector2(-6, 0), Vector2(6, 0)]:
		if not is_nan(t.agua_em(lote.get_center() + d + Vector2(sign(d.x), sign(d.y)) * LOTE * 0.5)):
			conta.puladas_agua += 1
			return ""
	if alto - baixo > 7.0:
		conta.puladas_encosta += 1
		return ""
	var sorteio := rng.randf()
	var andares := 1 if sorteio < 0.45 else (2 if sorteio < 0.82 else 3)
	var W := float(rng.randi_range(6, 9) if andares == 1 else rng.randi_range(7, 9))
	var D := float(rng.randi_range(6, 9) if andares == 1 else rng.randi_range(7, 9))
	var ox := floorf(lote.position.x + 1.0 + rng.randf() * (LOTE - 2.0 - W))
	var oz := lote.position.y + 1.0 if norte else lote.end.y - 1.0 - D
	oz = floorf(oz)
	var a := Vector2(ox, oz)
	var b := a + Vector2(W, D)
	var id := _casa(a, b, andares, norte)
	if id == "":
		return ""
	conta.casas += 1
	# terreno: torta (só assentada), encosta forte (assentada com fundação) ou platô aplanado
	var torta := rng.randf() < 0.12
	if torta:
		_faz(Construcoes.mudar_lugar(dados, id, {"giro": rng.randf_range(-22.0, 22.0)}))
		conta.tortas += 1
	if torta or alto - baixo > 3.5:
		_faz(Construcoes.assentar(dados, id))
		conta.assentadas += 1
	else:
		var meio := t.altura_em((a + b) * 0.5)
		_faz(Construcoes.mudar_lugar(dados, id, {"base_m": snappedf(meio + rng.randf_range(0.0, 0.4), 0.01)}))
		_faz(Construcoes.aplanar_embaixo(dados, id))
		conta.aplanadas += 1
	return id


## Casa de 1 a 3 andares de a até b (mundo, giro 0). Parede interna com porta, porta da frente, janelas,
## escada reta do térreo ao 1º andar e caracol do 1º ao 2º; telhado automático. Devolve o id.
func _casa(a: Vector2, b: Vector2, andares: int, norte: bool) -> String:
	var r := EdicaoParedes.sala(dados, [], a, b, {})
	if r.get("ops", []).is_empty():
		return ""
	_faz(r)
	var terreo: Array = r.andar
	var id := String(terreo[1])
	var W := b.x - a.x
	var D := b.y - a.y
	var corte := a.x + roundf(W * 0.55)
	var frente_z := a.y if norte else b.y
	var fundo_z := b.y if norte else a.y
	var mz := a.y + floorf(D * 0.5) + 0.5  # meio fora da linha da grade (porta transitável)
	var mx := a.x + floorf(W * 0.5) + 0.5
	_faz(EdicaoParedes.desenhar(dados, terreo, Vector2(corte, a.y), Vector2(corte, b.y)))
	_abre(terreo, Vector2(mx, frente_z), "porta")
	_abre(terreo, Vector2(corte, mz), "porta")
	_abre(terreo, Vector2(a.x, mz), "janela", {"largura_m": 1.2})
	_abre(terreo, Vector2(b.x, mz), "janela", {"largura_m": 1.2})
	_abre(terreo, Vector2(a.x + (corte - a.x) * 0.5 + 0.25, fundo_z), "janela")
	var andar := terreo
	var cams: Array = [terreo]
	for k in range(1, andares):
		var rn := EdicaoAndares.novo(dados, andar, true)
		_faz(rn)
		var cima: Array = rn.andar
		_faz(EdicaoParedes.desenhar(dados, cima, Vector2(corte, a.y), Vector2(corte, b.y)))
		_abre(cima, Vector2(corte, mz), "porta")
		_abre(cima, Vector2(mx, frente_z), "janela", {"largura_m": 1.8, "folhas": 2})
		_abre(cima, Vector2(b.x, mz), "janela")
		_abre(cima, Vector2(a.x + (corte - a.x) * 0.5 + 0.25, fundo_z), "janela")
		if k == 1:
			# reta encostada na parede da esquerda, do fundo para a frente
			var x := a.x + 0.7
			var sentido := -1.0 if norte else 1.0
			var z1 := fundo_z + sentido * 0.75
			if _faz(EdicaoEscadas.por_linha(dados, andar, [Vector2(x, z1), Vector2(x, z1 + sentido * 4.4)], {"largura_m": 1.0})):
				conta.escadas += 1
		else:
			# caracol no canto de fundo do cômodo da direita
			var c := Vector2(b.x - 1.25, fundo_z + (-1.25 if norte else 1.25))
			if _faz(EdicaoEscadas.por_caracol(dados, andar, c, {"raio_m": 0.9, "inicio_graus": 90.0 if norte else 270.0})):
				conta.escadas += 1
		andar = cima
		cams.append(cima)
	conta.andares += andares
	_faz(EdicaoTelhado.automatico(dados, terreo))
	return id


func _abre(cam: Array, p: Vector2, tipo: String, campos := {}) -> void:
	var A: Dictionary = Receita.resolver(dados, cam)
	var tr_ := EdicaoParedes.trecho_perto(A, p, 0.05)
	if tr_.is_empty():
		return
	var t: Dictionary = EdicaoParedes._trecho(A, tr_.id)
	var d: float = (Planta.pontos(A)[String(t.de)] as Vector2).distance_to(p)
	_faz(EdicaoParedes.por_abertura(dados, cam, String(tr_.id), d, tipo, campos))


# ------------------------------------------------------------------ pintura
func _pintura() -> void:
	var t := Terreno.de(dados)
	var terra := String(t.camadas[1].id)
	var pedra := String(t.camadas[2].id)
	var areia := String(t.camadas[3].id)
	for j in range(0, int(LADO) + 1, 3):
		for i in range(0, int(LADO) + 1, 3):
			if t.inclinacao_em(Vector2(i, j)) > 22.0:
				_faz(EdicaoTerreno.pintar(dados, pedra, Vector2(i, j), 2.5, 0.8))
	for ag in t.aguas:
		var pts: Array = ag.get("contorno", ag.get("linha", []))
		for k in range(0, pts.size(), 2):
			_faz(EdicaoTerreno.pintar(dados, areia, Vector2(pts[k][0], pts[k][1]), 7.0, 0.9))
	# ruas de terra (eixos a cada PERIODO m)
	var n := int(LADO / PERIODO)
	for k in n + 1:
		var e := RUA0 + k * PERIODO
		var s := 0.0
		while s <= LADO:
			for p in [Vector2(e, s), Vector2(s, e)]:
				if is_nan(t.agua_em(p)):
					_faz(EdicaoTerreno.pintar(dados, terra, p, 2.6, 0.75))
			s += 2.5


# ------------------------------------------------------------------ tochas, objetos, tokens
func _ruas_e_tokens() -> void:
	var t := Terreno.de(dados)
	var n := int(LADO / PERIODO)
	var esquinas: Array = []
	for j in n + 1:
		for i in n + 1:
			var p := Vector2(RUA0 + i * PERIODO + 0.5, RUA0 + j * PERIODO + 0.5)
			if p.x < LADO and p.y < LADO and is_nan(t.agua_em(p)):
				esquinas.append(p)
	# tochas: uma esquina sim, outra não
	var nl := 0
	for k in range(0, esquinas.size(), 2):
		var p: Vector2 = esquinas[k] + Vector2(1.2, 1.2)
		nl += 1
		dados.luzes.append({"id": "l%d" % nl, "tipo": "tocha", "pos": [p.x, snappedf(t.altura_em(p) + 2.2, 0.01), p.y], "cor": "#ffad5c", "alcance_m": 8.0, "energia": 2.2})
	# barris e caixotes nas beiras das ruas e na praça
	var modelos := ["res://assets/gerados/modelos/barril", "res://assets/terceiros/modelos/caixote", "res://assets/terceiros/modelos/entulho", "res://assets/terceiros/modelos/mesa"]
	var no := 0
	for k in 60:
		var e := RUA0 + rng.randi_range(0, n) * PERIODO
		var s := rng.randf_range(4.0, LADO - 4.0)
		var p := Vector2(e + rng.randf_range(-2.2, 2.2), s) if k % 2 == 0 else Vector2(s, e + rng.randf_range(-2.2, 2.2))
		if not is_nan(t.agua_em(p)):
			continue
		no += 1
		var m: String = modelos[k % 3]
		dados.objetos.append({"id": "o%d" % no, "pos": [snappedf(p.x, 0.01), snappedf(t.altura_em(p), 0.01), snappedf(p.y, 0.01)], "giro": rng.randi_range(0, 359), "modelo": m})
	var praca := Vector2(RUA0 + 3.0 + 3 * PERIODO + 11.0, RUA0 + 3.0 + 2 * PERIODO + 11.0)
	for k in 6:
		var p := praca + Vector2.from_angle(TAU * k / 6.0) * 6.0
		no += 1
		dados.objetos.append({"id": "o%d" % no, "pos": [snappedf(p.x, 0.01), snappedf(t.altura_em(p), 0.01), snappedf(p.y, 0.01)], "giro": k * 60, "modelo": modelos[3] if k % 2 == 0 else modelos[0]})
	# tokens: 4 na praça e o resto em esquinas
	var imgs := ["res://assets/tokens/guerreiro.png", "res://assets/tokens/maga.png"]
	var lugares: Array = [praca + Vector2(-1.5, -1.5), praca + Vector2(1.5, -1.5), praca + Vector2(-1.5, 1.5), praca + Vector2(1.5, 1.5)]
	for k in range(1, esquinas.size(), 5):
		lugares.append(esquinas[k])
	var nt := 0
	for p: Vector2 in lugares:
		var casa := [floori(p.x), floori(p.y)]
		var c := Vector2(casa[0] + 0.5, casa[1] + 0.5)
		nt += 1
		dados.tokens_iniciais.append({"id": "k%d" % nt, "nome": ("Guerreiro %d" if nt % 2 == 1 else "Maga %d") % nt, "imagem": imgs[(nt + 1) % 2],
			"casa": casa, "tamanho": 1, "altura_m": 1.8, "cota_m": snappedf(t.altura_em(c), 0.01)})


# ------------------------------------------------------------------ grupos
## Cada casa já ganhou um grupo (Grupos.acompanhar); aqui: um grupo por quarteirão e a cidade inteira.
func _grupos(quarteiroes: Dictionary) -> void:
	var grupos_q: Array = []
	for chave in quarteiroes:
		var membros: Array = []
		for cid in quarteiroes[chave]:
			var g := Grupos.pai_de(dados, String(cid))
			membros.append(g if g != "" else String(cid))
		var r := Grupos.criar(dados, membros, "Quarteirão %s" % chave)
		if _faz(r):
			grupos_q.append(r.grupo)
	_faz(Grupos.criar(dados, grupos_q, "Cidade"))


# ------------------------------------------------------------------ apoio
## Aplica como o editor (Grupos.acompanhar junto). Devolve se fez algo.
func _faz(r: Dictionary) -> bool:
	if r.get("ops", []).is_empty():
		return false
	var ops: Array = r.ops + Grupos.acompanhar(dados, r.ops)
	return not h.exec(ops, String(r.get("nome", ""))).is_empty()


func _circulo(c: Vector2, raio: float) -> PackedVector2Array:
	var P := PackedVector2Array()
	for i in 28:
		P.append(c + Vector2.from_angle(TAU * i / 28.0) * raio * (1.0 + 0.15 * sin(i * 1.7)))
	return P
