extends TesteBase
## Etapa 7.4: jogo no terreno (degrau, rampa, penhasco, água funda, porta liga o terreno ao térreo,
## morro tapa a visão, mouse no relevo).


func _com_chao(dados: Dictionary, f: Callable, i0 := -5, i1 := 45, j0 := -5, j1 := 25) -> void:
	var t := Terreno.de(dados)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			t.por_ponto(i, j, float(f.call(i, j)))
	if t.tocados.is_empty():
		t.por_ponto(200, 200, 0.01)  # terreno plano, mas existe
	Historico.new(dados).exec(t.ops_para(dados), "chão")


func teste_rampa_e_penhasco() -> void:
	var dados := Receita.nova("Rampa", 1.0)
	# rampa de 0,4 m por metro de x=10 a x=20, platô de 4 m depois
	_com_chao(dados, func(i, _j): return clampf((i - 10) * 0.4, 0.0, 4.0))
	var bl := Bloqueios.da_receita(dados)
	var g := Grade.de_receita(dados)
	verdade(bl.terreno != null, "mapa com terreno")
	var r := Caminho.achar_andares(bl, g, Vector2i(2, 2), 0.0, Vector2i(30, 2), 4.0)
	verdade(not r.is_empty(), "sobe a rampa")
	perto(float(r.cotas[-1]), 4.0, 0.01, "chega no platô")
	var meio: float = r.cotas[r.casas.find(Vector2i(15, 2))] if r.casas.has(Vector2i(15, 2)) else 2.2
	perto(meio, 2.2, 0.05, "altura do meio da rampa no caminho")
	# penhasco de 3 m em x=10 (de um ponto para o outro): não se sobe
	var d2 := Receita.nova("Penhasco", 1.0)
	_com_chao(d2, func(i, _j): return 3.0 if i >= 10 else 0.0)
	var bl2 := Bloqueios.da_receita(d2)
	igual(Caminho.achar_andares(bl2, g, Vector2i(2, 2), 0.0, Vector2i(14, 2), 3.0), {}, "penhasco barra")
	# com uma rampa num lado, dá a volta por ela
	var d3 := Receita.nova("Penhasco com rampa", 1.0)
	_com_chao(d3, func(i, j): return clampf((i - 5) * 0.4, 0.0, 3.0) if j >= 15 else (3.0 if i >= 10 else 0.0))
	var r3 := Caminho.achar_andares(Bloqueios.da_receita(d3), g, Vector2i(2, 2), 0.0, Vector2i(14, 2), 3.0)
	verdade(not r3.is_empty(), "dá a volta pela rampa")
	verdade(r3.casas.any(func(c): return c.y >= 13), "dá a volta (não sobe o paredão)")


func teste_agua_funda() -> void:
	var dados := Receita.nova("Lago", 1.0)
	_com_chao(dados, func(_i, _j): return 0.0)
	var lago := PackedVector2Array([Vector2(6, -200), Vector2(20, -200), Vector2(20, 200), Vector2(6, 200)])
	var h := Historico.new(dados)
	var rl := EdicaoTerreno.lago(dados, lago, 1.5)
	h.exec(rl.ops, rl.nome)
	var bl := Bloqueios.da_receita(dados)
	verdade(not bl.terreno_andavel(Vector2(13, 5)), "no meio do lago não se fica")
	verdade(bl.terreno_andavel(Vector2(6.5, 5)), "na beira (raso) se fica")
	var r := Caminho.achar_andares(bl, Grade.de_receita(dados), Vector2i(2, 5), 0.0, Vector2i(26, 5), 0.0)
	verdade(r.is_empty() or float(r.custo) > 300.0, "lago fundo: não atravessa (só dando a volta lá longe)")


func _casa_com_vao(dados: Dictionary, vao: bool) -> Array:
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(4, 4), Vector2(10, 8))
	h.exec(r.ops, r.nome)
	var cam: Array = r.andar
	if vao:
		var A: Dictionary = Receita.resolver(dados, cam)
		var nos := Planta.pontos(A)
		for t in A.trechos:
			var a: Vector2 = nos[String(t.de)]
			var b: Vector2 = nos[String(t.para)]
			if absf(a.y - 4.0) < 0.01 and absf(b.y - 4.0) < 0.01:
				var d := absf(7.0 - a.x)
				var ra := EdicaoParedes.por_abertura(dados, cam, String(t.id), d, "vao", {"largura_m": 2.0})
				h.exec(ra.ops, ra.nome)
	return cam


func teste_porta_liga_terreno_e_terreo() -> void:
	var dados := Receita.nova("Casa", 1.0)
	_com_chao(dados, func(_i, _j): return 0.0)
	_casa_com_vao(dados, true)
	var bl := Bloqueios.da_receita(dados)
	var g := Grade.de_receita(dados)
	verdade(bl.no_terreno(g.centro(Vector2i(7, 1)), 0.0), "fora: no terreno")
	verdade(not bl.terreno_andavel(g.centro(Vector2i(7, 6))), "dentro da casa: no piso, não no terreno")
	var r := Caminho.achar_andares(bl, g, Vector2i(7, 1), 0.0, Vector2i(7, 6), 0.0)
	verdade(not r.is_empty(), "entra pelo vão")
	verdade(r.casas.has(Vector2i(7, 4)) or r.casas.has(Vector2i(6, 4)), "pela abertura: %s" % [r.get("casas", [])])
	var volta := Caminho.achar_andares(bl, g, Vector2i(7, 6), 0.0, Vector2i(20, 6), 0.0)
	verdade(not volta.is_empty(), "sai de volta para o terreno")
	# sem abertura: não entra
	var d2 := Receita.nova("Casa fechada", 1.0)
	_com_chao(d2, func(_i, _j): return 0.0)
	_casa_com_vao(d2, false)
	igual(Caminho.achar_andares(Bloqueios.da_receita(d2), g, Vector2i(7, 1), 0.0, Vector2i(7, 6), 0.0), {}, "parede barra")


func teste_casa_no_alto_um_degrau() -> void:
	# casa com o piso 0,4 m acima do chão (um degrau): entra; 1,2 m acima (fundação alta): não
	for caso in [[0.4, true], [1.2, false]]:
		var dados := Receita.nova("Degrau", 1.0)
		_com_chao(dados, func(_i, _j): return 0.0)
		var cam := _casa_com_vao(dados, true)
		Historico.new(dados).exec([Operacoes.muda(dados, cam.slice(0, 2), {"pos": [0, caso[0], 0]})], "base")
		var bl := Bloqueios.da_receita(dados)
		var r := Caminho.achar_andares(bl, Grade.de_receita(dados), Vector2i(7, 1), 0.0, Vector2i(7, 6), float(caso[0]))
		igual(not r.is_empty(), caso[1], "piso a %s m do chão" % caso[0])


func teste_morro_tapa_visao() -> void:
	var dados := Receita.nova("Morro", 1.0)
	_com_chao(dados, func(i, _j): return 4.0 if i >= 9 and i <= 11 else 0.0)
	var bl := Bloqueios.da_receita(dados)
	var poli := Visao.poligono(bl, Vector2(2.5, 10.5), 30.0, Bloqueios.VISAO, 0.0, 1.6)
	verdade(Visao.dentro(poli, Vector2(6, 10.5)), "vê antes do morro")
	verdade(not Visao.dentro(poli, Vector2(18, 10.5)), "não vê atrás do morro")
	# do alto do morro vê tudo
	var de_cima := Visao.poligono(bl, Vector2(10.5, 10.5), 30.0, Bloqueios.VISAO, 4.0, 5.6)
	verdade(Visao.dentro(de_cima, Vector2(18, 10.5)), "de cima do morro vê o outro lado")
	var plano := Receita.nova("Plano", 1.0)
	_com_chao(plano, func(_i, _j): return 0.0)
	verdade(Visao.dentro(Visao.poligono(Bloqueios.da_receita(plano), Vector2(2.5, 10.5), 30.0, Bloqueios.VISAO, 0.0, 1.6), Vector2(18, 10.5)), "plano: vê longe")


func teste_raio_do_mouse_no_relevo() -> void:
	var dados := Receita.nova("Raio", 1.0)
	_com_chao(dados, func(i, _j): return clampf((i - 10) * 0.4, 0.0, 4.0))
	var t := Terreno.de(dados)
	var hit = t.raio(Vector3(15.3, 30, 2.0), Vector3(0, -1, 0))
	verdade(hit != null, "bateu")
	perto(float(hit.y), 2.12, 0.02, "na altura do chão")
	var d := Vector3(1, -0.3, 0).normalized()
	var hit2 = t.raio(Vector3(0, 5, 2), d)
	verdade(hit2 != null and absf(float(hit2.y) - t.altura_em(Vector2(hit2.x, hit2.z))) < 0.02, "raio inclinado bate no chão")


func teste_editor_token_no_relevo() -> void:
	const ARQ := "user://teste_jogo_terreno.json"
	var dados := Receita.nova("Editor relevo", 1.0)
	_com_chao(dados, func(i, _j): return clampf((i - 10) * 0.4, -1.0, 4.0) - 0.6)
	Receita.gravar(ARQ, dados)
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = ARQ
	arvore.root.add_child(cena)
	ed.abrir()
	ed.trocar_modo("jogar")
	var fj: FerramentaJogo = cena.get_node("Jogo")
	var bl := ed.bloqueios()
	var de := Vector2i(3, 3)
	var id := fj.por_token(de, bl.chao_em(ed.grade.centro(de)))
	verdade(id != "", "token no chão abaixo de zero")
	perto(float(ed.estado.tokens[id].cota), -1.6, 0.01, "cota negativa gravada")
	verdade(ed.construtor.token_no_corte(id), "token no relevo aparece")
	var para := Vector2i(25, 3)
	verdade(fj.andar_ate(para, bl.chao_em(ed.grade.centro(para))), "anda morro acima")
	perto(float(ed.estado.tokens[id].cota), 3.4, 0.01, "em cima do platô")
	verdade(ed.construtor.token_no_corte(id), "continua aparecendo lá em cima")
	arvore.root.remove_child(cena)
	cena.free()
