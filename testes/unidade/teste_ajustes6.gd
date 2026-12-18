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


func teste_janela_da_agua_furtada_cabe_no_oitao() -> void:
	var dados := Receita.nova("Cone", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala_redonda(dados, [], Vector2(5, 5), 4.0)
	h.exec(r.ops, r.nome)
	var cam: Array = r.andar
	var ra := EdicaoTelhado.automatico(dados, cam)
	h.exec(ra.ops, ra.nome)
	var c: Dictionary = Receita.resolver(dados, cam.slice(0, 2))
	var t: Dictionary = c.telhados[0]
	var ala: Dictionary = t.alas[0]
	igual(String(ala.tipo), "cone", "cone")
	var rf := EdicaoTelhado.agua_furtada(dados, cam, String(t.id), String(ala.id), 3)
	verdade(not rf.ops.is_empty(), "água-furtada no cone")
	h.exec(rf.ops, rf.nome)
	t = Receita.resolver(dados, cam.slice(0, 2)).telhados[0]
	var nova: Dictionary = t.alas[-1]
	var P := EdicaoTelhado._poli(nova.contorno)
	verdade(P[0].distance_to(P[1]) > 1.5 or P[1].distance_to(P[2]) > 1.5, "larga (passa por cima de vários lados do cone)")
	var js := Telhado.janelas(t)
	igual(js.size(), 1, "tem janela")
	if js.is_empty():
		return
	var j: Dictionary = js[0]
	var A := Telhado._ala(nova, Telhado.FAIXAS, "")
	var n: Vector2 = j.n
	for lado in [-1.0, 1.0]:
		var canto: Vector2 = j.centro + (j.b - j.a).normalized() * float(j.largura) * 0.5 * lado - n * 0.05
		var hr := Telhado.altura_em(A.pecas, canto)
		verdade(not is_nan(hr) and float(j.y1) < hr, "canto de cima da janela embaixo do telhado da água-furtada (%.2f < %.2f)" % [j.y1, hr])


func teste_flecha_pela_tangente() -> void:
	# meio círculo de (0,0) a (4,0) por baixo (direita de a→b): chega em b subindo (+y)
	perto(Arco.flecha_pela_tangente(Vector2(0, 0), Vector2(4, 0), Vector2(0, 1)), -2.0, 1e-4, "meio círculo")
	perto(Arco.flecha_pela_tangente(Vector2(0, 0), Vector2(4, 0), Vector2(1, 0)), 0.0, 1e-6, "na direção da corda: reta")
	var f := Arco.flecha_pela_tangente(Vector2(0, 0), Vector2(4, 0), Vector2(1, -1))
	var t := Arco.tangente(Vector2(0, 0), Vector2(4, 0), f, 1.0)
	verdade(t.normalized().dot(Vector2(1, -1).normalized()) > 0.999, "o arco chega na direção da alça")


func teste_parede_curva_puxando_o_fim() -> void:
	const ARQ := "user://teste_puxar.json"
	if FileAccess.file_exists(ARQ):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ARQ))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = ARQ
	arvore.root.add_child(cena)
	ed.abrir()
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(6, 0, 5))
	cam.giro = 0.0
	cam.inclinacao = 80.0
	cam.distancia = 24.0
	cam._atualizar(1.0)
	var m := MouseSimulado.new(arvore.root)
	ed.mudar_grade(1.0)
	m.tecla(KEY_P)
	m.clicar(Vector3(2, 0, 5))
	# aperta no fim e arrasta para cima: o arco chega em (8,5) andando para z menor
	m.mover(Vector3(8, 0, 5))
	m.botao(Vector3(8, 0, 5), true)
	var fp: FerramentaParedes = cena.get_node("Ferramenta")
	m.mover(Vector3(8, 0, 4))
	verdade(is_zero_approx(fp._flecha_puxada()), "logo depois de apertar ainda é reta")
	fp._puxar_t0 -= FerramentaParedes.PUXAR_ESPERA_MS + 10  # segurou um pouquinho
	m.mover(Vector3(8, 0, 3))
	m.botao(Vector3(8, 0, 3), false)
	var A: Dictionary = Receita.resolver(ed.dados, ed.andar)
	igual(A.get("trechos", []).size(), 1, "uma parede")
	if A.get("trechos", []).is_empty():
		cena.queue_free()
		return
	var f := float(A.trechos[0].get("curva_m", 0.0))
	perto(absf(f), 3.0, 0.05, "meio círculo puxado (flecha 3 m)")
	# clique simples continua reto, emendado no fim
	m.clicar(Vector3(8, 0, 9))
	A = Receita.resolver(ed.dados, ed.andar)
	igual(A.trechos.size(), 2, "segunda parede")
	verdade(not A.trechos[1].has("curva_m"), "clique sem arrastar: reta")
	m.tecla(KEY_ESCAPE)
	cena.queue_free()


func teste_arredondar_e_chanfrar_canto() -> void:
	for tipo in ["arco", "chanfro"]:
		var dados := Receita.nova("Canto", 1.0)
		var h := Historico.new(dados)
		var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(6, 4), {"espessura_m": 0.4})
		h.exec(r.ops, r.nome)
		var cam: Array = r.andar
		var A: Dictionary = Receita.resolver(dados, cam)
		var canto := EdicaoParedes.no_perto(A, Vector2(6, 4), 0.1)
		verdade(not canto.is_empty(), "canto achado")
		var rc := EdicaoParedes.canto(dados, cam, String(canto.id), 1.5, tipo)
		verdade(not rc.ops.is_empty(), "%s feito" % tipo)
		h.exec(rc.ops, rc.nome)
		A = Receita.resolver(dados, cam)
		igual(A.trechos.size(), 5, "%s: 5 paredes" % tipo)
		var pl := Planta.do_andar(A)
		igual(pl.comodos.size(), 1, "continua um cômodo")
		var area := float(pl.comodos[0].area)
		if tipo == "chanfro":
			perto(area, 24.0 - 1.5 * 1.5 * 0.5, 0.01, "chanfro tira um triângulo")
		else:
			perto(area, 24.0 - 1.5 * 1.5 * (1.0 - PI / 4.0), 0.05, "arco tira o canto de fora do quarto de círculo")
			var novo: Dictionary = A.trechos.filter(func(t): return t.has("curva_m"))[0]
			perto(float(novo.espessura_m), 0.4, 1e-6, "copia a espessura")
		verdade(EdicaoParedes.no_perto(A, Vector2(6, 4), 0.1).is_empty(), "o canto sumiu")
		# tirar o canto sem Ctrl+Z: as vizinhas voltam a se encontrar em (6,4)
		var id_canto := String(A.trechos.filter(func(t): return t.has("canto"))[0].id)
		verdade(EdicaoParedes.e_canto(A, id_canto), "%s: parede do canto reconhecida" % tipo)
		var rt := EdicaoParedes.tirar_canto(dados, cam, id_canto)
		verdade(not rt.ops.is_empty(), "%s: tirou o canto" % tipo)
		h.exec(rt.ops, rt.nome)
		A = Receita.resolver(dados, cam)
		igual(A.trechos.size(), 4, "%s: volta a 4 paredes" % tipo)
		igual(A.nos.size(), 4, "%s: 4 nós" % tipo)
		verdade(not EdicaoParedes.no_perto(A, Vector2(6, 4), 0.01).is_empty(), "%s: canto de novo em (6,4)" % tipo)
		pl = Planta.do_andar(A)
		perto(float(pl.comodos[0].area), 24.0, 0.01, "%s: área cheia de novo" % tipo)
		for t in A.trechos:
			verdade(not EdicaoParedes.e_canto(A, String(t.id)), "parede reta do retângulo não é canto")
		h.desfazer()
		h.desfazer()
		igual(Receita.resolver(dados, cam).trechos.size(), 4, "desfazer volta o canto")


func teste_sala_que_soma_e_que_tira() -> void:
	# círculo + quadrado = um cômodo só, sem parede no meio
	var dados := Receita.nova("Somar", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala_redonda(dados, [], Vector2(5, 5), 3.0)
	h.exec(r.ops, r.nome)
	var cam: Array = r.andar
	var rs := EdicaoParedes.sala_combinada(dados, cam, {"tipo": "retangulo", "a": Vector2(5, 3), "b": Vector2(12, 7)}, "somar")
	verdade(not rs.ops.is_empty(), "somou")
	h.exec(rs.ops, rs.nome)
	var pl := Planta.do_andar(Receita.resolver(dados, cam))
	igual(pl.comodos.size(), 1, "um cômodo só")
	var esperado := PI * 9.0 + 7.0 * 4.0 - _area_dentro_do_circulo(Vector2(5, 5), 3.0, Rect2(5, 3, 7, 4))
	perto(float(pl.comodos[0].area), esperado, 0.4, "área da união (%.2f)" % esperado)
	var bl := Bloqueios.da_receita(dados)
	verdade(not bl.cruza(Vector2(5, 5), Vector2(10, 5)), "anda do círculo para o retângulo sem parede")
	h.desfazer()
	igual(Planta.do_andar(Receita.resolver(dados, cam)).comodos.size(), 1, "desfazer: só o círculo")
	perto(float(Planta.do_andar(Receita.resolver(dados, cam)).comodos[0].area), PI * 9.0, 0.35, "círculo de volta")
	# tirar: o quadrado come metade do círculo
	var rt := EdicaoParedes.sala_combinada(dados, cam, {"tipo": "retangulo", "a": Vector2(5, 0), "b": Vector2(10, 10)}, "tirar")
	verdade(not rt.ops.is_empty(), "tirou")
	h.exec(rt.ops, rt.nome)
	pl = Planta.do_andar(Receita.resolver(dados, cam))
	igual(pl.comodos.size(), 1, "sobra meio círculo")
	if pl.comodos.size() == 1:
		perto(float(pl.comodos[0].area), PI * 9.0 * 0.5, 0.3, "meia área")
	bl = Bloqueios.da_receita(dados)
	verdade(bl.cruza(Vector2(4, 5), Vector2(6, 5)), "parede reta no corte")
	verdade(not bl.cruza(Vector2(7, 5), Vector2(9, 5)), "do lado tirado não sobra parede")
	# tirar fora de qualquer cômodo não faz nada
	igual(EdicaoParedes.sala_combinada(dados, cam, {"tipo": "retangulo", "a": Vector2(20, 20), "b": Vector2(22, 22)}, "tirar").ops.size(), 0, "tirar no vazio: nada")


## Área do retângulo que cai dentro do círculo (amostrada).
func _area_dentro_do_circulo(c: Vector2, r: float, q: Rect2) -> float:
	var n := 200
	var dentro := 0
	for i in n:
		for j in n:
			var p := q.position + Vector2((i + 0.5) / n * q.size.x, (j + 0.5) / n * q.size.y)
			if p.distance_to(c) < r:
				dentro += 1
	return q.get_area() * dentro / float(n * n)


func teste_circulo_somado_num_quadrado() -> void:
	var dados := Receita.nova("Somar 2", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(6, 6))
	h.exec(r.ops, r.nome)
	var cam: Array = r.andar
	var rs := EdicaoParedes.sala_combinada(dados, cam, {"tipo": "circulo", "c": Vector2(6, 3), "r": 2.0}, "somar")
	h.exec(rs.ops, rs.nome)
	var pl := Planta.do_andar(Receita.resolver(dados, cam))
	igual(pl.comodos.size(), 1, "um cômodo (o círculo partiu a parede reta)")
	if pl.comodos.size() == 1:
		perto(float(pl.comodos[0].area), 36.0 + PI * 4.0 * 0.5, 0.2, "quadrado + meio círculo")
	verdade(not Bloqueios.da_receita(dados).cruza(Vector2(5, 3), Vector2(7, 3)), "sem parede entre os dois")
	# e uma parede curva desenhada sozinha também parte as retas que cruza
	var rc := EdicaoParedes.desenhar(dados, cam, Vector2(1, -1), Vector2(1, 7), {"curva_m": 1.0})
	h.exec(rc.ops, rc.nome)
	verdade(Planta.do_andar(Receita.resolver(dados, cam)).comodos.size() >= 2, "a curva divide o cômodo")


func teste_editor_somar_sala_e_arredondar_canto() -> void:
	const ARQ := "user://teste_somar.json"
	if FileAccess.file_exists(ARQ):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ARQ))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = ARQ
	arvore.root.add_child(cena)
	ed.abrir()
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(8, 0, 6))
	cam.giro = 0.0
	cam.inclinacao = 80.0
	cam.distancia = 26.0
	cam._atualizar(1.0)
	var m := MouseSimulado.new(arvore.root)
	ed.mudar_grade(1.0)
	var fp: FerramentaParedes = cena.get_node("Ferramenta")
	var painel: Node = cena.get_node("PainelEditor")
	m.tecla(KEY_R)
	m.arrastar(Vector3(2, 0, 2), Vector3(8, 0, 8))
	m.tecla(KEY_EQUAL)
	igual(fp.operacao_sala, "somar", "+ liga somar")
	m.arrastar(Vector3(6, 0, 4), Vector3(12, 0, 6))
	var pl := Planta.do_andar(Receita.resolver(ed.dados, ed.andar))
	igual(pl.comodos.size(), 1, "somou num cômodo só")
	if pl.comodos.size() == 1:
		perto(float(pl.comodos[0].area), 36.0 + 8.0, 0.01, "36 + 4×2")
	# Mover: clica no canto (8,2) e arredonda pelo painel
	m.tecla(KEY_V)
	m.clicar(Vector3(2, 0, 2))
	igual(fp.canto_escolhido != "", true, "canto escolhido")
	verdade(painel.parede._linha_canto.visible, "linha Canto aparece")
	fp.canto_m = 1.0
	verdade(fp.fazer_canto("arco"), "arredondou")
	pl = Planta.do_andar(Receita.resolver(ed.dados, ed.andar))
	perto(float(pl.comodos[0].area), 44.0 - (1.0 - PI / 4.0), 0.05, "canto arredondado")
	# clica na parede curva do canto: o painel oferece "Tirar canto"
	m.clicar(Vector3(2.29, 0, 2.29))
	verdade(fp.pode_tirar_canto(), "parede do canto escolhida")
	painel.atualizar()
	verdade(painel.parede._linha_canto.visible and painel.parede._tirar_canto.visible, "botão Tirar canto aparece")
	painel.parede._tirar_canto.pressed.emit()
	pl = Planta.do_andar(Receita.resolver(ed.dados, ed.andar))
	perto(float(pl.comodos[0].area), 44.0, 0.01, "canto de volta sem Ctrl+Z")
	cena.queue_free()


func teste_ala_a_mao_nasce_no_andar_desenhado() -> void:
	var dados := Receita.nova("Ala", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(6, 4), {})
	h.exec(r.ops, r.nome)
	var cam1: Array = r.andar
	var A1: Dictionary = Receita.resolver(dados, cam1)
	var pe := float(A1.get("pe_direito_m", 3.0))
	# no 1º andar, em cima da sala: topo das paredes; longe das paredes: no chão
	perto(EdicaoTelhado.base_da_ala(A1, Vector2(0, 0), Vector2(6, 4)), pe, 1e-6, "em cima da sala: topo da parede")
	perto(EdicaoTelhado.base_da_ala(A1, Vector2(20, 20), Vector2(24, 24)), 0.0, 1e-6, "sem parede: chão do andar")
	# 2º andar vazio: a ala desenhada lá nasce no chão dele (= topo do 1º), não um andar acima
	var rn := EdicaoAndares.novo(dados, cam1, false)
	h.exec(rn.ops, rn.nome)
	var cam2: Array = rn.andar
	var A2: Dictionary = Receita.resolver(dados, cam2)
	perto(float(A2.cota_m), pe, 1e-6, "2º andar na altura do topo do 1º")
	var ra := EdicaoTelhado.nova_ala(dados, cam2, Vector2(0, 0), Vector2(6, 4))
	h.exec(ra.ops, ra.nome)
	var c: Dictionary = Receita.resolver(dados, cam2.slice(0, 2))
	perto(float(c.telhados[0].alas[0].base_m), pe, 1e-6, "ala do 2º andar vazio em cima do 1º")


func teste_casas_separadas() -> void:
	var dados := Receita.nova("Casas", 1.0)
	var h := Historico.new(dados)
	# casa 1 e um desenho solto no chão: casa nova
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(6, 4), {})
	h.exec(r.ops, r.nome)
	var cam1: Array = r.andar
	igual(Construcoes.alvo(dados, cam1, [Vector2(20, 0), Vector2(26, 0), Vector2(26, 4), Vector2(20, 4)], true, 0.0), [], "solto no térreo: casa nova")
	igual(Construcoes.alvo(dados, cam1, [Vector2(6, 1), Vector2(9, 1)], false, 0.0), cam1, "encostando na parede: a mesma casa")
	igual(Construcoes.alvo(dados, cam1, [Vector2(2, 1), Vector2(2, 3)], false, 0.0), cam1, "dentro do cômodo: a mesma casa")
	var r2 := EdicaoParedes.sala(dados, [], Vector2(20, 0), Vector2(26, 4), {})
	h.exec(r2.ops, r2.nome)
	igual(dados.construcoes.size(), 2, "duas casas")
	igual(String(dados.construcoes[1].nome), "Casa 2", "nome da casa nova")
	igual(Construcoes.alvo(dados, cam1, [Vector2(26, 1), Vector2(28, 1)], false, 0.0), r2.andar, "encostar na casa 2 desenha na casa 2")
	# andar vazio em cima da casa 1: desenho solto lá continua na casa 1
	var rn := EdicaoAndares.novo(dados, cam1, false)
	h.exec(rn.ops, rn.nome)
	igual(Receita.resolver(dados, rn.andar).trechos.size(), 0, "+ Vazio: andar sem paredes")
	igual(Construcoes.alvo(dados, rn.andar, [Vector2(1, 1), Vector2(3, 1)], false, 3.0), rn.andar, "andar de cima: fica na casa")
	# telhado automático só da casa ativa
	var rt := EdicaoTelhado.automatico(dados, r2.andar)
	h.exec(rt.ops, rt.nome)
	verdade(not dados.construcoes[1].get("telhados", []).is_empty(), "casa 2 com telhado")
	verdade(dados.construcoes[0].get("telhados", []).is_empty(), "casa 1 sem telhado")


func teste_separar_mapa_antigo() -> void:
	var dados := Receita.nova("Antigo", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(8, 6), {})
	h.exec(r.ops, r.nome)
	var cam: Array = r.andar
	var r2 := EdicaoParedes.sala(dados, cam, Vector2(20, 0), Vector2(24, 4), {})  # tudo numa construção (como antes)
	h.exec(r2.ops, r2.nome)
	var rn := EdicaoAndares.novo(dados, cam, true)
	h.exec(rn.ops, rn.nome)
	var rt := EdicaoTelhado.automatico(dados, rn.andar)
	h.exec(rt.ops, rt.nome)
	igual(dados.construcoes.size(), 1, "mapa antigo: uma construção")
	var rs := Construcoes.separar(dados, String(cam[1]))
	verdade(not rs.ops.is_empty(), "separou")
	h.exec(rs.ops, rs.nome)
	igual(dados.construcoes.size(), 2, "duas casas")
	var c1: Dictionary = dados.construcoes[0]
	var c2: Dictionary = dados.construcoes[1]
	igual(c1.andares[0].trechos.size(), 4, "a maior fica com as 4 paredes dela")
	igual(c2.andares[0].trechos.size(), 4, "a menor leva as 4 dela")
	igual(c2.andares.size(), 2, "o andar de cima também foi repartido")
	igual(c1.andares[1].trechos.size(), 4, "paredes de cima da maior")
	igual(c2.andares[1].trechos.size(), 4, "paredes de cima da menor")
	verdade(not c2.get("telhados", []).is_empty() and not c2.telhados[0].alas.is_empty(), "a menor leva as alas dela")
	igual(Receita.validar(dados).erros, [], "receita válida depois de separar")
	h.desfazer()
	igual(dados.construcoes.size(), 1, "Ctrl+Z junta de novo")


func teste_editor_casas_separadas() -> void:
	const ARQ := "user://teste_casas.json"
	if FileAccess.file_exists(ARQ):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ARQ))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = ARQ
	arvore.root.add_child(cena)
	ed.abrir()
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(10, 0, 6))
	cam.giro = 0.0
	cam.inclinacao = 80.0
	cam.distancia = 28.0
	cam._atualizar(1.0)
	var m := MouseSimulado.new(arvore.root)
	ed.mudar_grade(1.0)
	var painel: Node = cena.get_node("PainelEditor")
	m.tecla(KEY_R)
	m.arrastar(Vector3(4, 0, 2), Vector3(9, 0, 7))
	m.arrastar(Vector3(13, 0, 2), Vector3(17, 0, 6))
	igual(ed.dados.construcoes.size(), 2, "duas salas soltas = duas casas")
	var casa2 := String(ed.andar[1])
	painel.atualizar()
	igual(painel.casa._casas.get_item_text(painel.casa._casas.selected), "Casa 2", "painel mostra a casa ativa")
	# no modo Porta, clicar dentro da casa 1 passa a editar ela
	m.tecla(KEY_O)
	m.clicar(Vector3(6, 0, 4))
	verdade(String(ed.andar[1]) != casa2, "clique na casa 1 escolhe a casa 1")
	# + Vazio e Automático valem só para a casa ativa
	verdade(ed.novo_andar(false), "+ Vazio")
	igual(Receita.resolver(ed.dados, ed.andar).trechos.size(), 0, "andar novo sem paredes")
	verdade(ed.telhado_automatico(), "telhado automático da casa 1")
	igual(ed.dados.construcoes[1].get("telhados", []).size(), 0, "a casa 2 ficou sem telhado")
	verdade(ed.telhado_em_todas(), "Todas")
	verdade(not ed.dados.construcoes[1].get("telhados", []).is_empty(), "agora a casa 2 também")
	# destaque: a casa ativa tem contorno
	var dq: DestaqueCasas = ed.get_node("DestaqueCasas")
	dq.refazer()
	verdade(dq.linhas >= 4, "contorno da casa ativa desenhado (%d linhas)" % dq.linhas)
	# Nova casa: sala colada na casa 2 vira casa 3 (geminada)
	m.tecla(KEY_PAGEDOWN)
	m.tecla(KEY_R)
	ed.nova_casa = true
	m.arrastar(Vector3(17, 0, 2), Vector3(20, 0, 6))
	igual(ed.dados.construcoes.size(), 3, "Nova casa: geminada é outra casa")
	verdade(not ed.nova_casa, "Nova casa vale para um desenho")
	# Travar: sala solta longe vai para a casa ativa
	ed.travar_casa = true
	m.arrastar(Vector3(4, 0, 9), Vector3(7, 0, 11))
	igual(ed.dados.construcoes.size(), 3, "Travar: nada de casa nova")
	ed.travar_casa = false
	# renomear e juntar (casa 3 entra na ativa)
	verdade(ed.renomear_casa("Taverna"), "renomeou")
	igual(ed.nome_da_casa(), "Taverna", "nome novo")
	var outra := String(ed.dados.construcoes[0].id) if String(ed.dados.construcoes[0].id) != String(ed.andar[1]) else String(ed.dados.construcoes[1].id)
	verdade(ed.juntar_casa(outra), "juntou")
	igual(ed.dados.construcoes.size(), 2, "duas casas depois de juntar")
	igual(Receita.validar(ed.dados).erros, [], "receita válida depois de juntar")
	cena.queue_free()


func teste_muitas_casas_busca_rapida() -> void:
	var dados := Receita.nova("Cidade", 1.0)
	var h := Historico.new(dados)
	for i in 10:
		for j in 10:
			var r := EdicaoParedes.sala(dados, [], Vector2(i * 10, j * 10), Vector2(i * 10 + 6, j * 10 + 6), {})
			h.exec(r.ops, r.nome)
	igual(dados.construcoes.size(), 100, "100 casas soltas")
	var t0 := Time.get_ticks_usec()
	var achou := EdicaoAndares.construcao_em(dados, Vector2(93, 93))
	var cam := Construcoes.alvo(dados, [], [Vector2(96, 92), Vector2(99, 92)], false, 0.0)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	igual(achou, String(dados.construcoes[99].id), "acha a casa do canto")
	igual(cam.slice(0, 2), ["construcoes", String(dados.construcoes[99].id)], "parede encostada vai para a casa certa")
	verdade(ms < 50.0, "busca com 100 casas em %.1f ms" % ms)
