extends TesteBase
## Etapa 3: portas e janelas presas à parede, bloqueios e caminho na grade (1 m, 1,5 m e 2 m).

const TC := preload("res://testes/unidade/teste_construtor.gd")


## Sala de 4 x 3 casas com paredes nas linhas da grade, uma porta no meio da casa 1 da parede de baixo
## e uma janela na parede da direita. Devolve {dados, andar, porta, janela, h}.
func _sala(lado: float, porta_aberta := false) -> Dictionary:
	var dados := Receita.nova("X", lado)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(4 * lado, 3 * lado))
	h.exec(r.ops, r.nome)
	var cam: Array = r.andar
	var A: Dictionary = Receita.resolver(dados, cam)
	var baixo := EdicaoParedes.trecho_perto(A, Vector2(1.5 * lado, 0), 0.01)
	var dir := EdicaoParedes.trecho_perto(A, Vector2(4 * lado, 1.5 * lado), 0.01)
	# d medido a partir do nó "de" de cada parede
	var nos := Planta.pontos(A)
	var tb: Dictionary = EdicaoParedes._trecho(A, baixo.id)
	var td: Dictionary = EdicaoParedes._trecho(A, dir.id)
	var d_porta: float = nos[String(tb.de)].distance_to(Vector2(1.5 * lado, 0))
	var d_janela: float = nos[String(td.de)].distance_to(Vector2(4 * lado, 1.5 * lado))
	var larg := minf(1.0, lado * 0.8)
	var rp := EdicaoParedes.por_abertura(dados, cam, baixo.id, d_porta, "porta", {"largura_m": larg, "estado_inicial": "aberta" if porta_aberta else "fechada"})
	h.exec(rp.ops, rp.nome)
	var rj := EdicaoParedes.por_abertura(dados, cam, dir.id, d_janela, "janela", {"largura_m": larg})
	h.exec(rj.ops, rj.nome)
	var porta: String = rp.ops[0].item.id
	var janela: String = rj.ops[0].item.id
	return {"dados": dados, "andar": cam, "porta": porta, "janela": janela, "h": h}


func teste_por_porta_e_janela() -> void:
	var s := _sala(1.5)
	var A: Dictionary = Receita.resolver(s.dados, s.andar)
	igual(A.aberturas.size(), 2, "porta e janela na receita")
	var p: Dictionary = A.aberturas[0]
	igual(p.tipo, "porta")
	perto(float(p.d), 2.25, 1e-4, "porta no meio da casa 1")
	# não deixa pôr outra abertura em cima, nem fora da parede
	igual(EdicaoParedes.por_abertura(s.dados, s.andar, String(p.trecho), 2.4, "janela").ops.size(), 0, "em cima da porta: não")
	var curta := EdicaoParedes.lugar_da_abertura(A, String(p.trecho), -5.0, 1.0)
	verdade(curta > 0.5, "longe da ponta: puxada para dentro (%s)" % curta)
	# mover ao longo da parede
	var rm := EdicaoParedes.mover_abertura(s.dados, s.andar, s.porta, String(p.trecho), 3.75)
	s.h.exec(rm.ops, rm.nome)
	perto(float(Receita.resolver(s.dados, s.andar + ["aberturas", s.porta]).d), 3.75, 1e-4, "porta andou")
	# apagar a parede leva a porta junto; desfazer traz de volta
	s.h.exec(EdicaoParedes.apagar(s.dados, s.andar, String(p.trecho)).ops, "x")
	igual(Receita.resolver(s.dados, s.andar).aberturas.size(), 1, "porta foi com a parede")
	s.h.desfazer()
	igual(Receita.resolver(s.dados, s.andar).aberturas.size(), 2, "desfazer traz a porta")
	igual(Receita.validar(s.dados).erros.size(), 0)


func teste_parede_partida_leva_a_porta_para_o_pedaco_certo() -> void:
	var s := _sala(1.5)
	# parede de baixo vai de (0,0) a (6,0); a porta está em x = 2,25. Parede nova em x = 1,5 parte a de baixo.
	var r := EdicaoParedes.desenhar(s.dados, s.andar, Vector2(1.5, 0), Vector2(1.5, 4.5))
	s.h.exec(r.ops, r.nome)
	var A: Dictionary = Receita.resolver(s.dados, s.andar)
	var ab: Dictionary = Receita.resolver(s.dados, s.andar + ["aberturas", s.porta])
	var t: Dictionary = EdicaoParedes._trecho(A, String(ab.trecho))
	var nos := Planta.pontos(A)
	var centro: Vector2 = nos[String(t.de)] + (nos[String(t.para)] - nos[String(t.de)]).normalized() * float(ab.d)
	perto_v2(centro, Vector2(2.25, 0), 1e-4, "a porta continua no mesmo lugar do mundo")


func teste_buraco_na_malha() -> void:
	var s := _sala(1.5)
	var m := MalhaEstrutura.construir(s.dados.construcoes[0], {}, 4.5)
	var tris: Array = TC.triangulos(m.no, "Paredes")
	# área de cada lado vertical: sem aberturas seria (comprimento do lado) x 3 m; o buraco tira largura x altura
	var area_lados := 0.0
	for t in tris:
		if absf(t[3].y) < 0.1:
			area_lados += (t[1] - t[0]).cross(t[2] - t[0]).length() * 0.5
	var L := 6.0
	var P := 4.5
	var e := 0.2
	var sem := ((L + e) + (L - e) + (P + e) + (P - e)) * 2.0 * 3.0
	var furo := 2.0 * (1.0 * 2.1) + 2.0 * (1.0 * 1.1)  # dois lados de cada abertura
	var batentes := 2.0 * (2.1 * e) + 2.0 * (1.1 * e)  # faces de dentro, verticais
	perto(area_lados, sem - furo + batentes, 1e-3, "lados com buraco e batentes")
	igual(m.folhas.size(), 2, "folha da porta e vidro da janela")
	m.no.free()


func teste_porta_janela_e_parede_barram_certo() -> void:
	for porta_aberta in [false, true]:
		var s := _sala(1.5, porta_aberta)
		var bl := Bloqueios.da_receita(s.dados)
		var g := Grade.de_receita(s.dados)
		var dentro := g.centro(Vector2i(1, 0))
		var fora := g.centro(Vector2i(1, -1))
		igual(bl.cruza(dentro, fora, Bloqueios.MOV), not porta_aberta, "porta %s barra o movimento" % ("aberta não" if porta_aberta else "fechada"))
		igual(bl.cruza(dentro, fora, Bloqueios.VISAO), not porta_aberta, "e a visão")
		# janela: barra o movimento, não a visão
		var j_dentro := g.centro(Vector2i(3, 1))
		var j_fora := g.centro(Vector2i(4, 1))
		verdade(bl.cruza(j_dentro, j_fora, Bloqueios.MOV), "janela barra o movimento")
		verdade(not bl.cruza(j_dentro, j_fora, Bloqueios.VISAO), "janela não barra a visão")
		# parede
		verdade(bl.cruza(g.centro(Vector2i(2, 0)), g.centro(Vector2i(2, -1)), Bloqueios.TUDO), "parede barra")
		# o estado do jogo manda mais que o estado inicial
		var bl2 := Bloqueios.da_receita(s.dados, {s.porta: not porta_aberta})
		igual(bl2.cruza(dentro, fora, Bloqueios.MOV), porta_aberta, "estado do jogo vira a porta")


func teste_caminho_na_grade_de_1_15_e_2_m() -> void:
	for lado in [1.0, 1.5, 2.0]:
		var s := _sala(lado)
		var g := Grade.de_receita(s.dados)
		var est := EstadoMesa.da_receita(s.dados)
		var dentro := Vector2i(3, 2)
		var fora := Vector2i(1, -2)
		# porta fechada: sem caminho (a sala está fechada)
		var bl := Bloqueios.da_receita(s.dados, est.portas)
		igual(Caminho.achar(bl, g, dentro, fora).size(), 0, "grade %s m: porta fechada para o token" % lado)
		verdade(not Caminho.pode_passo(bl, g, Vector2i(1, 0), Vector2i(1, -1)), "grade %s m: não atravessa a porta fechada" % lado)
		# abre a porta: sai pela porta
		est.alternar_porta(s.porta)
		bl = Bloqueios.da_receita(s.dados, est.portas)
		var cam := Caminho.achar(bl, g, dentro, fora)
		verdade(cam.size() > 0, "grade %s m: com a porta aberta há caminho" % lado)
		verdade(Vector2i(1, 0) in cam and Vector2i(1, -1) in cam, "grade %s m: passa pela casa da porta %s" % [lado, cam])
		igual(Caminho.casas(g, cam), 4, "grade %s m: 4 casas (diagonal vale 1)" % lado)
		# cada passo do caminho é permitido e nenhum cruza parede nem janela
		for i in range(1, cam.size()):
			verdade(Caminho.pode_passo(bl, g, cam[i - 1], cam[i]), "passo %d livre" % i)
		# janela: não sai por ela mesmo aberta a porta (caminho vai pela porta, não pela janela)
		verdade(not Caminho.pode_passo(bl, g, Vector2i(3, 1), Vector2i(4, 1)), "grade %s m: não pula a janela" % lado)


func teste_diagonal_nao_espreme_no_canto_e_regra_121() -> void:
	var s := _sala(1.5)
	var g := Grade.de_receita(s.dados)
	var bl := Bloqueios.da_receita(s.dados)
	verdade(not Caminho.pode_passo(bl, g, Vector2i(0, 0), Vector2i(-1, -1)), "não sai pelo canto na diagonal")
	verdade(Caminho.pode_passo(bl, g, Vector2i(0, 0), Vector2i(1, 1)), "diagonal livre dentro da sala")
	g.regra_diagonal = "1-2-1"
	var cam := Caminho.achar(bl, g, Vector2i(0, 0), Vector2i(3, 2))
	igual(Caminho.casas(g, cam), 4, "1-2-1: duas diagonais (1 + 2) e uma reta")


func teste_token_grande() -> void:
	var s := _sala(1.0, true)
	var g := Grade.de_receita(s.dados)
	var bl := Bloqueios.da_receita(s.dados)
	# token 2 x 2 não passa por porta de 1 casa
	igual(Caminho.achar(bl, g, Vector2i(1, 1), Vector2i(1, -3), 2).size(), 0, "2 x 2 não cabe na porta")
	verdade(Caminho.achar(bl, g, Vector2i(1, 1), Vector2i(1, -3), 1).size() > 0, "1 x 1 passa")


func teste_estado_acompanha_a_receita() -> void:
	var s := _sala(1.5)
	s.dados.tokens_iniciais.append({"id": "k1", "nome": "A", "casa": [1, 1], "tamanho": 1})
	var est := EstadoMesa.da_receita(s.dados)
	igual(est.casa_do_token("k1"), Vector2i(1, 1))
	verdade(not est.porta_aberta(s.porta), "porta começa fechada")
	var avisos: Array = []
	est.mudou.connect(func(o, id): avisos.append([o, id]))
	est.por_token("k1", Vector2i(2, 1))
	est.alternar_porta(s.porta)
	igual(avisos.size(), 2, "avisou token e porta")
	igual(est.token_na_casa(Grade.de_receita(s.dados), Vector2i(2, 1)), "k1")
	s.h.exec(EdicaoParedes.apagar_abertura(s.dados, s.andar, s.porta).ops, "x")
	est.sincronizar(s.dados)
	verdade(not est.portas.has(s.porta), "porta apagada sai do estado")
	igual(est.casa_do_token("k1"), Vector2i(2, 1), "token fica onde a partida deixou")


func teste_caminho_rapido_em_mapa_grande() -> void:
	# 100 x 100 casas sem paredes no meio: caminho de canto a canto
	var dados := Receita.nova("G", 1.5)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(150, 150))
	h.exec(r.ops, r.nome)
	var g := Grade.de_receita(dados)
	var bl := Bloqueios.da_receita(dados)
	var t0 := Time.get_ticks_msec()
	var cam := Caminho.achar(bl, g, Vector2i(1, 1), Vector2i(98, 97))
	var ms := Time.get_ticks_msec() - t0
	print("    caminho de %d casas em mapa 100 x 100: %d ms" % [cam.size(), ms])
	igual(Caminho.casas(g, cam), 97)
	verdade(ms < 500, "rápido (%d ms)" % ms)
