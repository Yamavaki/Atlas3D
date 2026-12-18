extends TesteBase
## Ajustes da Etapa 6 pedidos pelo Gustavo (18/12): telhado por casa, token de andar apagado,
## parede curva pelo arrasto, canto arredondado/chanfrado, sala que soma e tira.


func _duas_casas() -> Dictionary:
	var dados := Receita.nova("Duas casas", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(4, 4))
	h.exec(r.ops, r.nome)
	var cam: Array = r.andar
	var r2 := EdicaoParedes.sala(dados, cam, Vector2(10, 0), Vector2(16, 4))
	h.exec(r2.ops, r2.nome)
	var r3 := EdicaoParedes.sala(dados, cam, Vector2(16, 0), Vector2(19, 4))  # colada na segunda: mesma casa
	h.exec(r3.ops, r3.nome)
	return {"dados": dados, "h": h, "cam": cam}


func _alas(k: Dictionary) -> Array:
	var c: Dictionary = Receita.resolver(k.dados, (k.cam as Array).slice(0, 2))
	return c.get("telhados", [{}])[0].get("alas", [])


func teste_telhado_automatico_so_da_casa_clicada() -> void:
	var k := _duas_casas()
	var A: Dictionary = Receita.resolver(k.dados, k.cam)
	igual(EdicaoTelhado.predio_em(A, Vector2(12, 2)).size(), 2, "casa de dois cômodos colados")
	verdade(EdicaoTelhado.predio_em(A, Vector2(7, 2)).is_empty(), "fora de casa: nada")
	var r := EdicaoTelhado.automatico(k.dados, k.cam, {"ponto": Vector2(2, 2)})
	k.h.exec(r.ops, r.nome)
	var alas := _alas(k)
	igual(alas.size(), 1, "só a primeira casa")
	var bl := Bloqueios.da_receita(k.dados)
	verdade(not is_nan(bl.telhado_em(Vector2(2, 2))), "casa 1 coberta")
	verdade(is_nan(bl.telhado_em(Vector2(12, 2))), "casa 2 sem telhado")
	var r2 := EdicaoTelhado.automatico(k.dados, k.cam, {"ponto": Vector2(17, 2)})
	k.h.exec(r2.ops, r2.nome)
	bl = Bloqueios.da_receita(k.dados)
	verdade(not is_nan(bl.telhado_em(Vector2(12, 2))) and not is_nan(bl.telhado_em(Vector2(2, 2))), "as duas cobertas")
	verdade(_alas(k).any(func(a): return String(a.id) == String(alas[0].id)), "a ala da casa 1 continua a mesma")
	# refazer a casa 2 não duplica as alas dela
	var n := _alas(k).size()
	var r3 := EdicaoTelhado.automatico(k.dados, k.cam, {"ponto": Vector2(12, 2)})
	k.h.exec(r3.ops, r3.nome)
	igual(_alas(k).size(), n, "refazer troca, não soma")
	k.h.desfazer()
	k.h.desfazer()
	igual(_alas(k).size(), 1, "desfazer volta")


func teste_apagar_andar_desce_o_token_e_escolher_pela_tela() -> void:
	var dados := Receita.nova("Andar apagado", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(6, 6))
	h.exec(r.ops, r.nome)
	var rn := EdicaoAndares.novo(dados, r.andar)
	h.exec(rn.ops, rn.nome)
	var cima: Array = rn.andar
	dados["tokens_iniciais"] = [
		{"id": "k1", "nome": "No de cima", "casa": [2, 2], "tamanho": 1, "cota_m": 3.0},
		{"id": "k2", "nome": "Fora, no ar", "casa": [8, 2], "tamanho": 1, "cota_m": 3.0},
		{"id": "k3", "nome": "No chão", "casa": [1, 1], "tamanho": 1},
	]
	var ra := EdicaoAndares.apagar(dados, cima)
	h.exec(ra.ops, ra.nome)
	var cotas := {}
	for t in dados.tokens_iniciais:
		cotas[String(t.id)] = float(t.get("cota_m", 0))
	perto(cotas.k1, 0.0, 1e-6, "token do andar apagado desce")
	perto(cotas.k2, 0.0, 1e-6, "o que flutuava ao lado também")
	perto(cotas.k3, 0.0, 1e-6, "o do chão fica")
	h.desfazer()
	perto(float(dados.tokens_iniciais[0].cota_m), 3.0, 1e-6, "desfazer volta o andar e o token")
	# no editor: token fora do andar visto é escolhido pelo boneco na tela e levado com Shift+clique
	h.exec(ra.ops, ra.nome)
	dados.tokens_iniciais[1]["cota_m"] = 3.0  # preso no ar (arquivo antigo)
	const ARQ := "user://teste_token_preso.json"
	Receita.gravar(ARQ, dados)
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = ARQ
	arvore.root.add_child(cena)
	ed.abrir()
	ed.ver_tudo = true
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(6, 0, 3))
	cam.giro = 0.0
	cam.inclinacao = 50.0
	cam.distancia = 18.0
	cam._atualizar(1.0)
	ed.trocar_modo("jogar")
	var fj: FerramentaJogo = cena.get_node("Jogo")
	var m := MouseSimulado.new(arvore.root)
	var g := ed.grade
	var c := g.centro(Vector2i(8, 2))
	m.clicar(Vector3(c.x, 3.0 + 1.0, c.y))  # no meio do boneco, lá no alto
	igual(fj.escolhido, "k2", "escolhe o token preso pela tela")
	var alvo := g.centro(Vector2i(9, 4))
	m.mover(Vector3(alvo.x, 0, alvo.y), {"shift": true})
	m.botao(Vector3(alvo.x, 0, alvo.y), true, MOUSE_BUTTON_LEFT, {"shift": true})
	m.botao(Vector3(alvo.x, 0, alvo.y), false, MOUSE_BUTTON_LEFT, {"shift": true})
	igual(ed.estado.tokens["k2"].casa, Vector2i(9, 4), "Shift+clique leva direto")
	perto(float(ed.estado.tokens["k2"].cota), 0.0, 1e-6, "no chão")
	m.tecla(KEY_DELETE)
	verdade(not ed.estado.tokens.has("k2"), "Delete tira")
	cena.queue_free()
