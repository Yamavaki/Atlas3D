extends TesteBase
## Etapa 8C: cavernas (salão pelo traço, túnel, junção, relevo do chão, teto).


func _faz(h: Historico, r: Dictionary) -> void:
	verdade(not r.get("ops", []).is_empty(), "o lote \"%s\" tem operações" % r.get("nome", ""))
	if not r.get("ops", []).is_empty():
		h.exec(r.ops, r.nome, String(r.get("junta", "")))


func _caverna(dados: Dictionary) -> Dictionary:
	for c in dados.get("construcoes", []):
		if EdicaoCavernas.e_caverna(c):
			return c
	return {}


func teste_contorno_do_traco() -> void:
	var P := EdicaoCavernas.contorno([Vector2(0, 0)], 3.0, 0.0)
	verdade(P.size() >= 12, "círculo reamostrado")
	perto(absf(Vetor2D.area(P)), PI * 9.0, 1.5, "área do círculo")
	var Q := EdicaoCavernas.contorno([Vector2(0, 0), Vector2(10, 0)], 1.0, 0.6, 7)
	verdade(Q.size() > 10, "túnel com pontos")
	perto(absf(Vetor2D.area(Q)), 20.0 + PI, 4.0, "área do túnel torto perto da lisa")
	igual(Q, EdicaoCavernas.contorno([Vector2(0, 0), Vector2(10, 0)], 1.0, 0.6, 7), "mesma semente, mesmo contorno")
	for i in Q.size():
		var p := Q[i]
		verdade(absf(p.y) < 1.0 + 0.8 + 0.01, "borda perto da largura")


func teste_salao_tunel_e_juncao() -> void:
	var dados := Receita.nova("Caverna", 1.0)
	var h := Historico.new(dados)
	_faz(h, EdicaoCavernas.salao(dados, [], EdicaoCavernas.contorno([Vector2(0, 0)], 4.0, 0.5, 1)))
	var c := _caverna(dados)
	verdade(not c.is_empty(), "caverna nova")
	igual(String(c.get("nome", "")), "Caverna 1", "nome de caverna")
	var A: Dictionary = c.andares[0]
	igual(float(A.pe_direito_m), 3.0, "teto padrão")
	verdade(A.trechos.size() >= 10, "paredes em volta do salão")
	verdade(A.trechos.all(func(t): return String(t.get("perfil", "")) == "rocha"), "tudo rocha")
	igual(Planta.do_andar(A).comodos.size(), 1, "um salão")
	# túnel que sai do salão: soma no mesmo andar, um cômodo só
	_faz(h, EdicaoCavernas.salao(dados, [], EdicaoCavernas.contorno([Vector2(2, 0), Vector2(14, 0)], 1.0, 0.5, 2)))
	c = _caverna(dados)
	igual(dados.construcoes.size(), 1, "mesma caverna")
	igual(Planta.do_andar(c.andares[0]).comodos.size(), 1, "salão + túnel = um cômodo")
	verdade(Planta.do_andar(c.andares[0]).comodos[0].area > PI * 16.0 + 10.0, "área cresceu")
	# tirar um pedaço
	var antes := float(Planta.do_andar(c.andares[0]).comodos[0].area)
	_faz(h, EdicaoCavernas.salao(dados, [], EdicaoCavernas.contorno([Vector2(-3, 0)], 1.5, 0.0, 3), "tirar"))
	c = _caverna(dados)
	verdade(float(Planta.do_andar(c.andares[0]).comodos[0].area) < antes - 3.0, "tirou do salão")
	var v := Receita.validar(dados)
	igual(v.erros.size(), 0, "receita válida %s" % [v.erros])
	h.desfazer()
	h.desfazer()
	h.desfazer()
	igual(dados.construcoes.size(), 0, "desfazer tira a caverna")


func teste_tunel_junta_cavernas() -> void:
	var dados := Receita.nova("Caverna", 1.0)
	var h := Historico.new(dados)
	_faz(h, EdicaoCavernas.salao(dados, [], EdicaoCavernas.contorno([Vector2(0, 0)], 4.0, 0.0)))
	_faz(h, EdicaoCavernas.salao(dados, [], EdicaoCavernas.contorno([Vector2(20, 0)], 4.0, 0.0)))
	igual(dados.construcoes.size(), 2, "dois salões longe = duas cavernas")
	var c2: Dictionary = dados.construcoes[1]
	var cam2 := ["construcoes", String(c2.id), "andares", String(c2.andares[0].id)]
	_faz(h, EdicaoCavernas.chao(dados, cam2, "descer", Vector2(20, 0), 2.0, 1.0))
	_faz(h, EdicaoCavernas.teto(dados, cam2, Vector2(20, 0), 6.0))
	_faz(h, EdicaoCavernas.boca(dados, cam2, Vector2(24, 0)))
	var bocas := (c2.andares[0].aberturas as Array).size()
	verdade(bocas == 1, "boca no segundo salão")
	# túnel entre os dois: uma caverna só, um salão, relevo e boca do segundo continuam
	_faz(h, EdicaoCavernas.salao(dados, [], EdicaoCavernas.contorno([Vector2(2, 0), Vector2(18, 0)], 1.2, 0.0)))
	igual(dados.construcoes.size(), 1, "túnel junta as cavernas")
	var A: Dictionary = dados.construcoes[0].andares[0]
	igual(Planta.do_andar(A).comodos.size(), 1, "um salão só")
	igual((A.get("aberturas", []) as Array).size(), 1, "a boca veio junto")
	var r := Relevo.de(A)
	perto(r.altura_em(Vector2(20, 0)), -1.0, 0.05, "o relevo veio junto")
	var v := Receita.validar(dados)
	igual(v.erros.size(), 0, "receita válida %s" % [v.erros])
	h.desfazer()
	igual(dados.construcoes.size(), 2, "desfazer separa de novo")


func teste_relevo_e_teto() -> void:
	var dados := Receita.nova("Caverna", 1.0)
	var h := Historico.new(dados)
	_faz(h, EdicaoCavernas.salao(dados, [], EdicaoCavernas.contorno([Vector2(0, 0)], 5.0, 0.0)))
	var c := _caverna(dados)
	var cam := ["construcoes", String(c.id), "andares", String(c.andares[0].id)]
	_faz(h, EdicaoCavernas.chao(dados, cam, "subir", Vector2(0, 0), 2.0, 0.5, 0.0, "p1"))
	_faz(h, EdicaoCavernas.chao(dados, cam, "subir", Vector2(0, 0), 2.0, 0.5, 0.0, "p1"))
	var r := Relevo.de(Receita.resolver(dados, cam))
	perto(r.altura_em(Vector2(0, 0)), 1.0, 0.02, "duas pinceladas sobem 1 m no meio")
	perto(r.altura_em(Vector2(4, 0)), 0.0, 0.001, "fora do raio fica na cota")
	perto(r.altura_em(Vector2(1, 0)), 1.0 * 0.5 * 2.0 * 0.5 + 0.0, 0.6, "meio caminho sobe menos")
	verdade(r.altura_em(Vector2(1, 0)) < 1.0 and r.altura_em(Vector2(1, 0)) > 0.2, "encosta")
	h.desfazer()
	perto(Relevo.de(Receita.resolver(dados, cam)).altura_em(Vector2(0, 0)), 0.0, 0.001, "pincelada inteira é um passo (acumula)")
	h.refazer()
	_faz(h, EdicaoCavernas.rampa(dados, cam, Vector2(-4, 2), Vector2(4, 2), 0.0, 2.0, 1.0))
	r = Relevo.de(Receita.resolver(dados, cam))
	perto(r.altura_em(Vector2(0, 2)), 1.0, 0.05, "meio da rampa")
	perto(r.altura_em(Vector2(4, 2)), 2.0, 0.05, "topo da rampa")
	# a grade cresceu e volta igual da receita
	var de_novo := Relevo.de({"relevo": r.para_receita()})
	perto(de_novo.altura_em(Vector2(2, 2)), r.altura_em(Vector2(2, 2)), 0.001, "gravar e ler")
	_faz(h, EdicaoCavernas.teto(dados, cam, Vector2(0, 0), 6.0))
	var q: Dictionary = Receita.resolver(dados, cam).comodos[0]
	perto(EdicaoCavernas.teto_de(q), 6.0, 0.001, "teto do salão")
	igual(EdicaoCavernas.teto_de({}), EdicaoCavernas.TETO, "padrão")


func teste_boca_e_caminho_ate_o_fundo() -> void:
	var dados: Dictionary = Receita.ler("res://mapas/caverna_teste.json").dados
	var c: Dictionary = dados.construcoes[0]
	igual((c.andares[0].aberturas as Array).size(), 1, "a boca é um vão")
	igual(String(c.andares[0].aberturas[0].tipo), "vao", "tipo vão")
	var g := Grade.de_receita(dados)
	var b := Bloqueios.da_receita(dados)
	var s := Superficies.de(b, g)
	var fundo := g.casa_de(Vector2(38, 32))
	var tipos: Array = s.chaos(fundo).map(func(ch): return String(ch.tipo))
	verdade("piso" in tipos and "terreno" in tipos, "no fundo: chão da caverna e morro em cima %s" % [tipos])
	var piso: Dictionary = s.chaos(fundo).filter(func(ch): return ch.tipo == "piso")[0]
	perto(float(piso.y), -3.0, 0.1, "chão do salão fundo a -3 m")
	var fora := s.no_em(g.casa_de(Vector2(5, 22)), 0.0)
	var dentro := s.no_em(fundo, float(piso.y))
	verdade(fora != Superficies.SEM and dentro != Superficies.SEM, "nós achados")
	verdade(s.ligados(fora, dentro), "de fora, pela boca e pela rampa, chega-se ao fundo")
	var morro := s.no_em(fundo, Terreno.de(dados).altura_em(g.centro(fundo)))
	verdade(morro != Superficies.SEM, "dá para ficar no morro em cima do salão")
	verdade(not s.ligados(morro, dentro) or s.ligados(fora, morro), "o morro é do lado de fora")
	# sem a boca, o fundo fica separado
	var dados2: Dictionary = dados.duplicate(true)
	dados2.construcoes[0].andares[0].aberturas = []
	var s2 := Superficies.de(Bloqueios.da_receita(dados2), g)
	verdade(not s2.ligados(s2.no_em(g.casa_de(Vector2(5, 22)), 0.0), s2.no_em(fundo, float(piso.y))), "sem boca não se entra")


func teste_modo_caverna_no_editor() -> void:
	var arq := "user://teste_caverna_editor.json"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	Receita.gravar(arq, Receita.nova("Caverna", 1.0))
	ed.arquivo = arq
	arvore.root.add_child(cena)
	ed.abrir()
	await arvore.process_frame
	ed.trocar_modo("caverna")
	igual(EditorCena.espaco_de("caverna"), "construir", "no espaço Construir")
	var f: FerramentaCaverna = ed.get_node("Caverna")
	verdade(f.ativa(), "ferramenta ativa")
	verdade(f.salao([Vector2(0, 0), Vector2(3, 0)]), "salão pelo traço")
	f.largura = 2.0
	verdade(f.tunel([Vector2(4, 0), Vector2(14, 2)]), "túnel")
	verdade(not f.andar_em(Vector2(12, 2)).is_empty(), "túnel faz parte da caverna")
	verdade(f.chao(Vector2(12, 2), "descer", "t1"), "pincel do chão")
	f.teto_m = 4.5
	verdade(f.teto(Vector2(0, 0)), "teto")
	verdade(f.boca(Vector2(-4.6, 0)), "boca")
	var painel: PainelEditor = cena.get_node("PainelEditor")
	painel.atualizar()
	verdade(painel.secao_caverna.serve() and painel.secao_caverna.visible, "seção Caverna aparece")
	var co: ConstrutorMapa = cena.get_node("Construtor")
	var cid := String(ed.dados.construcoes[0].id)
	verdade(co._construcoes.has(cid), "caverna montada na cena")
	verdade((co._construcoes[cid] as Node3D).has_meta("caverna"), "marcada como caverna")
	ed.desfazer()
	ed.desfazer()
	ed.desfazer()
	ed.desfazer()
	ed.desfazer()
	igual(ed.dados.get("construcoes", []).size(), 0, "desfazer tudo")
	arvore.root.remove_child(cena)
	cena.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(arq))


func teste_pilar_e_regiao_rapida() -> void:
	var dados := Receita.nova("Caverna", 1.0)
	var h := Historico.new(dados)
	_faz(h, EdicaoCavernas.salao(dados, [], EdicaoCavernas.contorno([Vector2(0, 0)], 8.0, 0.0)))
	# tirar no meio deixa um pilar: dois contornos de parede, sem ponta solta
	_faz(h, EdicaoCavernas.salao(dados, [], EdicaoCavernas.contorno([Vector2(0, 0)], 2.0, 0.0), "tirar"))
	var A: Dictionary = dados.construcoes[0].andares[0]
	var grau := {}
	for t in A.trechos:
		grau[t.de] = grau.get(t.de, 0) + 1
		grau[t.para] = grau.get(t.para, 0) + 1
	verdade(grau.values().all(func(g): return g == 2), "toda parede liga em duas")
	var area := EdicaoCavernas._area_das_faces(Planta.faces_do_andar(A))
	var reg := RegiaoRapida.de(area)
	verdade(reg.dentro(Vector2(5, 0)), "chão do salão")
	verdade(not reg.dentro(Vector2(0, 0)), "pilar fora")
	verdade(not reg.dentro(Vector2(12, 0)), "fora do salão")
	verdade(not reg.longe(Vector2(2.05, 0), 0.2) and reg.longe(Vector2(5, 0), 0.5), "longe da borda")
	# somar por cima do pilar tira ele
	_faz(h, EdicaoCavernas.salao(dados, [], EdicaoCavernas.contorno([Vector2(0, 0)], 3.0, 0.0)))
	A = dados.construcoes[0].andares[0]
	igual(Planta.faces_do_andar(A).size(), 1, "pilar coberto: uma face")
	var u := RegiaoRapida.de([PackedVector2Array([Vector2(0, 0), Vector2(4, 0), Vector2(4, 4), Vector2(0, 4)]), PackedVector2Array([Vector2(2, 2), Vector2(6, 2), Vector2(6, 6), Vector2(2, 6)])], true)
	verdade(u.dentro(Vector2(3, 3)), "união: o pedaço comum fica dentro")
	igual(u.intervalos(3.0), PackedFloat32Array([0.0, 6.0]), "união: um trecho só na linha")
