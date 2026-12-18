extends TesteBase
## Grade de superfícies (fase 1): chãos por casa (terreno, piso, degrau, telhado), ligações e regiões.
const Sobrado := preload("res://testes/apoio/sobrado.gd")


func _com_chao(dados: Dictionary, f: Callable, i0 := -5, i1 := 45, j0 := -5, j1 := 25) -> void:
	var t := Terreno.de(dados)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			t.por_ponto(i, j, float(f.call(i, j)))
	if t.tocados.is_empty():
		t.por_ponto(200, 200, 0.01)
	Historico.new(dados).exec(t.ops_para(dados), "chão")


func _casa_com_vao(dados: Dictionary) -> Array:
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(4, 4), Vector2(10, 8))
	h.exec(r.ops, r.nome)
	var cam: Array = r.andar
	var A: Dictionary = Receita.resolver(dados, cam)
	var nos := Planta.pontos(A)
	for t in A.trechos:
		var a: Vector2 = nos[String(t.de)]
		var b: Vector2 = nos[String(t.para)]
		if absf(a.y - 4.0) < 0.01 and absf(b.y - 4.0) < 0.01:
			var ra := EdicaoParedes.por_abertura(dados, cam, String(t.id), absf(7.0 - a.x), "vao", {"largura_m": 2.0})
			h.exec(ra.ops, ra.nome)
	return cam


func _tipos(s: Superficies, casa: Vector2i) -> Array:
	return s.chaos(casa).map(func(c): return String(c.tipo))


func teste_chaos_do_sobrado() -> void:
	var sb: Dictionary = Sobrado.montar()
	var b := Bloqueios.da_receita(sb.dados)
	var g := Grade.de_receita(sb.dados)
	var s := Superficies.de(b, g)
	igual(_tipos(s, Vector2i(3, 1)), ["piso", "piso"], "salão embaixo, mezanino em cima")
	perto(float(s.chaos(Vector2i(3, 1))[1].y), 3.0, 1e-6, "mezanino a 3 m")
	perto(float(s.chaos(Vector2i(3, 1))[0].livre), 3.0, 1e-6, "livre até a laje")
	igual(_tipos(s, Vector2i(3, 5)), ["piso"], "no vazio do mezanino só o chão de baixo")
	verdade(s.no_em(Vector2i(3, 5), 3.0) == Superficies.SEM, "não se para no ar")
	var degraus := 0
	for lg in b.ligacoes:
		for d in Caminho.casas_da_escada(g, lg):
			degraus += s.chaos(d.casa).filter(func(c): return c.tipo == "degrau").size()
	verdade(degraus > 0, "há degraus nas casas da escada")
	verdade(String(s.chaos(Vector2i(3, 1))[1].construcao) != "", "o piso sabe de que casa é")


func teste_regioes_batem_com_o_caminho() -> void:
	var sb: Dictionary = Sobrado.montar()
	var g := Grade.de_receita(sb.dados)
	var b := Bloqueios.da_receita(sb.dados)
	var s := Superficies.de(b, g)
	var salao := s.no_em(Vector2i(3, 6), 0.0)
	var mezanino := s.no_em(Vector2i(3, 1), 3.0)
	var quarto := s.no_em(Vector2i(8, 2), 3.0)
	verdade(s.ligados(salao, mezanino), "salão e mezanino ligados pela escada")
	verdade(not s.ligados(mezanino, quarto), "portas fechadas: quarto de cima noutra região")
	igual(Caminho.achar_andares(b, g, Vector2i(3, 1), 3.0, Vector2i(8, 2), 3.0).is_empty(), true, "o Caminho concorda")
	var abertas := {}
	for a in sb.dados.construcoes[0].andares:
		for ab in a.aberturas:
			abertas[String(ab.id)] = true
	var s2 := Superficies.de(Bloqueios.da_receita(sb.dados, abertas), g)
	verdade(s2.ligados(s2.no_em(Vector2i(3, 1), 3.0), s2.no_em(Vector2i(8, 2), 3.0)), "portas abertas: mesma região")


func teste_terreno_rampa_e_penhasco() -> void:
	var g := Grade.new(1.0, Vector2.ZERO)
	var d1 := Receita.nova("Penhasco", 1.0)
	_com_chao(d1, func(i, _j): return 3.0 if i >= 10 else 0.0)
	var s1 := Superficies.de(Bloqueios.da_receita(d1), g)
	igual(_tipos(s1, Vector2i(2, 2)), ["terreno"], "fora de casa: só o terreno")
	verdade(not s1.ligados(s1.no_em(Vector2i(2, 2), 0.0), s1.no_em(Vector2i(14, 2), 3.0)), "penhasco separa as regiões")
	var d2 := Receita.nova("Penhasco com rampa", 1.0)
	_com_chao(d2, func(i, j): return clampf((i - 5) * 0.4, 0.0, 3.0) if j >= 15 else (3.0 if i >= 10 else 0.0))
	var s2 := Superficies.de(Bloqueios.da_receita(d2), g)
	verdade(s2.ligados(s2.no_em(Vector2i(2, 2), 0.0), s2.no_em(Vector2i(14, 2), 3.0)), "a rampa liga")
	var d3 := Receita.nova("Rampa", 1.0)
	_com_chao(d3, func(i, _j): return clampf((i - 10) * 0.4, 0.0, 4.0))
	var s3 := Superficies.de(Bloqueios.da_receita(d3), g)
	perto(float(s3.chaos(Vector2i(15, 2))[0].y), 2.2, 0.05, "altura do terreno no meio da casa")


func teste_casa_no_terreno_com_telhado() -> void:
	var dados := Receita.nova("Casa", 1.0)
	_com_chao(dados, func(_i, _j): return 0.0)
	var cam := _casa_com_vao(dados)
	var rt := EdicaoTelhado.automatico(dados, cam)
	Historico.new(dados).exec(rt.ops, rt.nome)
	var b := Bloqueios.da_receita(dados)
	var g := Grade.de_receita(dados)
	var s := Superficies.de(b, g)
	var dentro := _tipos(s, Vector2i(7, 6))
	igual(dentro, ["piso", "telhado"], "dentro: piso e o telhado em cima (sem terreno embaixo do piso)")
	var tl: Dictionary = s.chaos(Vector2i(7, 6))[1]
	verdade(float(tl.y) > 3.0, "telhado acima das paredes")
	igual(String(tl.construcao), String(dados.construcoes[0].id), "o telhado sabe de que casa é")
	perto(float(tl.andar), 0.0, 1e-6, "o telhado é do andar de baixo dele")
	var fora := s.no_em(Vector2i(7, 1), 0.0)
	verdade(s.ligados(fora, s.no_em(Vector2i(7, 6), 0.0)), "entra pelo vão")
	verdade(not s.ligados(fora, s.no_em(Vector2i(7, 6), float(tl.y))), "o telhado não se alcança andando")
	verdade(s.ligacoes(fora).size() >= 3, "terreno liga com as vizinhas")


func teste_regiao_aos_poucos_e_token_grande() -> void:
	var dados := Receita.nova("Casa", 1.0)
	_com_chao(dados, func(_i, _j): return 0.0)
	_casa_com_vao(dados)
	var b := Bloqueios.da_receita(dados)
	var g := Grade.de_receita(dados)
	var s := Superficies.de(b, g)
	var fora := s.no_em(Vector2i(7, 1), 0.0)
	var dentro := s.no_em(Vector2i(7, 6), 0.0)
	igual(s.ligados_se_souber(fora, dentro), -1, "antes de percorrer não se sabe")
	s.preparar(fora)
	var vezes := 0
	while not s.avancar(200.0):
		vezes += 1
	verdade(vezes > 0, "percorreu em mais de um pedaço (%d)" % vezes)
	igual(s.ligados_se_souber(fora, dentro), 1, "depois: ligados")
	igual(s.ligados(fora, dentro), true, "igual ao jeito de uma vez")
	# token grande: 2 x 2 passa no vão de 2 m, 3 x 3 não
	verdade(not Caminho.achar_andares(b, g, Vector2i(6, 0), 0.0, Vector2i(6, 5), 0.0, 2).is_empty(), "2 x 2 entra pelo vão")
	verdade(Caminho.achar_andares(b, g, Vector2i(6, 0), 0.0, Vector2i(5, 5), 0.0, 3).is_empty(), "3 x 3 não cabe no vão")
	verdade(not Caminho.achar_andares(b, g, Vector2i(6, 0), 0.0, Vector2i(5, 5), 0.0, 1).is_empty(), "1 x 1 entra")


func teste_casa_alta_na_fundacao_nao_se_passa_por_baixo() -> void:
	var dados := Receita.nova("Fundação", 1.0)
	_com_chao(dados, func(_i, _j): return 0.0)
	var cam := _casa_com_vao(dados)
	Historico.new(dados).exec([Operacoes.muda(dados, cam.slice(0, 2), {"pos": [0, 3.13, 0]})], "base")
	var b := Bloqueios.da_receita(dados)
	var g := Grade.de_receita(dados)
	verdade(not b.terreno_andavel(g.centro(Vector2i(7, 6))), "debaixo da casa (fundação de 3 m) não se fica")
	verdade(b.niveis().any(func(n): return absf(float(n) - 3.13) < 1e-4), "o andar guarda a altura exata (3,13, não 3,1)")
	var r := Caminho.achar_andares(b, g, Vector2i(2, 6), 0.0, Vector2i(14, 6), 0.0)
	verdade(not r.is_empty(), "dá a volta")
	var ok := true
	for i in range(1, r.get("casas", []).size()):
		ok = ok and not b.cruza(g.centro(r.casas[i - 1]), g.centro(r.casas[i]), Bloqueios.MOV, 3.13)
	verdade(ok, "não atravessa as paredes por baixo")
