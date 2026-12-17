extends TesteBase
## Etapa 2: emendas das paredes, edição do grafo (desenhar, partir, apagar, mover) e cômodos automáticos.

const TC := preload("res://testes/unidade/teste_construtor.gd")


func _andar(dados: Dictionary, cam: Array) -> Dictionary:
	return Receita.resolver(dados, cam)


func _faz(h: Historico, r: Dictionary) -> void:
	verdade(not r.ops.is_empty(), "o lote \"%s\" tem operações" % r.nome)
	h.exec(r.ops, r.nome)


func _n_comodos(dados: Dictionary, cam: Array) -> int:
	return Planta.do_andar(_andar(dados, cam)).comodos.size()


func _sem_erros(dados: Dictionary, msg: String) -> void:
	var v := Receita.validar(dados)
	igual(v.erros.size(), 0, "%s: receita válida %s" % [msg, v.erros])


# ---------------------------------------------------------------- emendas
func teste_emenda_em_L_e_ponta_solta() -> void:
	var nos := {"n1": Vector2(0, 0), "n2": Vector2(4, 0), "n3": Vector2(4, 3)}
	var lista_t := [
		{"id": "t1", "de": "n1", "para": "n2", "espessura_m": 0.2},
		{"id": "t2", "de": "n2", "para": "n3", "espessura_m": 0.2},
	]
	var e := Emendas.calcular(nos, lista_t)
	var t1: Dictionary = e.trechos.t1
	var t2: Dictionary = e.trechos.t2
	perto_v2(t1.a[1], Vector2(3.9, 0.1), 1e-5, "canto de dentro do L")
	perto_v2(t1.b[1], Vector2(4.1, -0.1), 1e-5, "canto de fora do L")
	perto_v2(t2.a[0], Vector2(3.9, 0.1), 1e-5, "o vizinho usa o mesmo canto de dentro")
	perto_v2(t2.b[0], Vector2(4.1, -0.1), 1e-5, "e o mesmo de fora")
	perto_v2(t1.a[0], Vector2(0, 0.1), 1e-5, "ponta solta reta")
	verdade(t1.ponta_de and not t1.ponta_para, "só a ponta solta leva tampa")
	igual(e.miolos.size(), 0, "L não precisa de miolo")


func teste_emendas_casa_de_4_comodos_sem_sobra_nem_fresta() -> void:
	# casa 10 x 8 com uma parede em cada sentido cruzando no meio (cruz em 5,4 e quatro T)
	var nos := {}
	var lista_t: Array = []
	var P := {"a": Vector2(0, 0), "b": Vector2(5, 0), "c": Vector2(10, 0), "d": Vector2(10, 4), "e": Vector2(10, 8),
		"f": Vector2(5, 8), "g": Vector2(0, 8), "h": Vector2(0, 4), "m": Vector2(5, 4)}
	for k in P:
		nos[k] = P[k]
	var lig := [["a", "b"], ["b", "c"], ["c", "d"], ["d", "e"], ["e", "f"], ["f", "g"], ["g", "h"], ["h", "a"],
		["b", "m"], ["m", "f"], ["h", "m"], ["m", "d"]]
	for i in lig.size():
		lista_t.append({"id": "t%d" % i, "de": lig[i][0], "para": lig[i][1], "espessura_m": 0.2})
	var e := Emendas.calcular(nos, lista_t)
	var soma := 0.0
	for id in e.trechos:
		var ar := absf(Vetor2D.area(e.trechos[id].poli))
		verdade(ar > 0.0, "parede %s com área" % id)
		soma += ar
	for id in e.miolos:
		soma += absf(Vetor2D.area(e.miolos[id].poli))
	igual(e.miolos.size(), 5, "a cruz e os quatro T têm miolo; os cantos em L não")
	var esperado := 10.2 * 8.2 - 4 * 4.8 * 3.8
	perto(soma, esperado, 1e-4, "soma das paredes = área ocupada (sem sobreposição nem fresta)")


func teste_emenda_diagonal_e_y() -> void:
	# três paredes saindo do mesmo ponto a 0°, 45° e 180°: os cantos ficam nas linhas das faces
	var nos := {"o": Vector2.ZERO, "x": Vector2(3, 0), "d": Vector2(3, 3), "w": Vector2(-3, 0)}
	var lista_t := [
		{"id": "t1", "de": "o", "para": "x", "espessura_m": 0.2},
		{"id": "t2", "de": "o", "para": "d", "espessura_m": 0.2},
		{"id": "t3", "de": "w", "para": "o", "espessura_m": 0.2},
	]
	var e := Emendas.calcular(nos, lista_t)
	var c: Vector2 = e.trechos.t1.a[0]  # canto entre 0° e 45°
	perto(c.y, 0.1, 1e-5, "canto na face de cima da parede de 0°")
	var n45 := Vector2(1, -1).normalized()
	perto(absf((c).dot(n45)), 0.1, 1e-5, "e na face da diagonal")
	verdade(c.x > 0.1 and c.x < 1.0, "canto perto do nó (%s)" % c)
	# parede de 180° continua reta para a de 0°: lado de baixo sem degrau
	perto_v2(e.trechos.t3.b[1], Vector2(0, -0.1), 1e-5, "lado de baixo reto")


# ---------------------------------------------------------------- edição
func teste_casa_de_4_comodos_divide_desfaz_e_reabre() -> void:
	var dados := Receita.nova("Casa", 1.0)
	var texto0 := Receita.para_texto(dados)
	var h := Historico.new(dados)
	# sala 10 x 8 (cria a construção no mesmo lote)
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(10, 8), {"espessura_m": 0.2})
	_faz(h, r)
	var cam: Array = r.andar
	igual(cam.size(), 4, "andar criado")
	igual(_andar(dados, cam).nos.size(), 4)
	igual(_andar(dados, cam).trechos.size(), 4)
	igual(_n_comodos(dados, cam), 1, "uma sala")
	# o mestre escolhe o piso da sala (registro com o ponto bem no meio, onde as paredes vão passar)
	h.exec([Operacoes.cria(cam + ["comodos"], {"id": "q1", "ponto": [5, 4], "piso": "madeira"})], "Piso")
	# parede no meio: divide em dois
	_faz(h, EdicaoParedes.desenhar(dados, cam, Vector2(5, 0), Vector2(5, 8)))
	igual(_andar(dados, cam).nos.size(), 6, "dois nós novos nas paredes de fora")
	igual(_andar(dados, cam).trechos.size(), 7, "as duas paredes de fora foram partidas")
	igual(_n_comodos(dados, cam), 2, "dois cômodos")
	# parede atravessando a do meio: quatro cômodos (a cruz parte as duas)
	_faz(h, EdicaoParedes.desenhar(dados, cam, Vector2(0, 4), Vector2(10, 4)))
	igual(_andar(dados, cam).nos.size(), 9)
	igual(_andar(dados, cam).trechos.size(), 12)
	var pl := Planta.do_andar(_andar(dados, cam))
	igual(pl.comodos.size(), 4, "quatro cômodos")
	var com_madeira := 0
	for q in pl.comodos:
		perto(q.area, 20.0, 1e-4, "cada cômodo com 5 x 4 m (pelo meio das paredes)")
		if q.piso == "madeira" and q.registro:
			com_madeira += 1
	igual(com_madeira, 4, "os pedaços herdaram o piso de madeira")
	# o ponto do registro estava em cima da cruz: foi para dentro de um cômodo
	var p: Array = _andar(dados, cam).comodos[0].ponto
	verdade(Vector2(p[0], p[1]).distance_to(Vector2(5, 4)) > 0.5, "ponto saiu de cima da parede")
	# divide um dos quartos em dois
	_faz(h, EdicaoParedes.desenhar(dados, cam, Vector2(0, 2), Vector2(5, 2)))
	igual(_n_comodos(dados, cam), 5, "cinco cômodos")
	_sem_erros(dados, "casa pronta")
	var texto_final := Receita.para_texto(dados)
	# grava e reabre igual
	var arq := "user://teste_casa.json"
	igual(Receita.gravar(arq, dados), OK)
	var lido := Receita.ler(arq)
	igual(lido.erros.size(), 0)
	igual(Receita.para_texto(lido.dados), texto_final, "reabre igual")
	# o mesmo desenho a partir do arquivo dá as mesmas malhas
	var m1 := MalhaEstrutura.construir(dados.construcoes[0], {}, 3.0)
	var m2 := MalhaEstrutura.construir(lido.dados.construcoes[0], {}, 3.0)
	igual(TC.triangulos(m1.no, "Paredes").size(), TC.triangulos(m2.no, "Paredes").size(), "mesma malha")
	m1.no.free()
	m2.no.free()
	# desfaz tudo: volta byte a byte
	while h.pode_desfazer():
		h.desfazer()
	igual(Receita.para_texto(dados), texto0, "desfazer tudo volta ao começo")
	while h.pode_refazer():
		h.refazer()
	igual(Receita.para_texto(dados), texto_final, "refazer tudo volta ao fim")


func teste_nao_duplica_parede() -> void:
	var dados := Receita.nova("X", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(6, 4))
	_faz(h, r)
	var cam: Array = r.andar
	igual(EdicaoParedes.desenhar(dados, cam, Vector2(0, 0), Vector2(6, 0)).ops.size(), 0, "parede igual: nada a fazer")
	igual(EdicaoParedes.desenhar(dados, cam, Vector2(6, 0), Vector2(0, 0)).ops.size(), 0, "ao contrário também")
	igual(EdicaoParedes.sala(dados, cam, Vector2(0, 0), Vector2(6, 4)).ops.size(), 0, "sala igual")
	# por cima de um pedaço: parte a parede mas não cria outra em cima
	_faz(h, EdicaoParedes.desenhar(dados, cam, Vector2(2, 0), Vector2(4, 0)))
	var A := _andar(dados, cam)
	var pares := {}
	for t in A.trechos:
		var k := [String(t.de), String(t.para)]
		k.sort()
		verdade(not pares.has(str(k)), "sem parede repetida")
		pares[str(k)] = true
	igual(_n_comodos(dados, cam), 1)
	_sem_erros(dados, "sobreposta")


func teste_diagonal_e_parede_solta() -> void:
	var dados := Receita.nova("X", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(6, 4))
	_faz(h, r)
	var cam: Array = r.andar
	# parede solta saindo do meio da parede de baixo (T sem fechar cômodo)
	_faz(h, EdicaoParedes.desenhar(dados, cam, Vector2(3, 0), Vector2(3, 2)))
	var pl := Planta.do_andar(_andar(dados, cam))
	igual(pl.comodos.size(), 1, "parede solta não fecha cômodo")
	perto(pl.comodos[0].area, 24.0, 1e-4, "contorno limpo, sem a ida e volta da parede solta")
	var m := MalhaEstrutura.construir(dados.construcoes[0], {}, 3.0)
	perto(TC.area_topo(TC.triangulos(m.no, "Piso")), 24.0, 1e-3, "piso inteiro com a parede solta")
	m.no.free()
	h.desfazer()
	# diagonal de canto a canto
	_faz(h, EdicaoParedes.desenhar(dados, cam, Vector2(0, 0), Vector2(6, 4)))
	pl = Planta.do_andar(_andar(dados, cam))
	igual(pl.comodos.size(), 2, "diagonal divide em dois triângulos")
	for q in pl.comodos:
		perto(q.area, 12.0, 1e-4)
	m = MalhaEstrutura.construir(dados.construcoes[0], {}, 3.0)
	var tris: Array = TC.triangulos(m.no, "Paredes")
	verdade(tris.size() > 0, "malha da diagonal")
	for t in tris:
		verdade((t[1] - t[0]).cross(t[2] - t[0]).dot(t[3]) < 0, "triângulos virados para fora")
	m.no.free()
	_sem_erros(dados, "diagonal")


func teste_apagar_junta_comodos_e_paredes() -> void:
	var dados := Receita.nova("X", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(10, 8))
	_faz(h, r)
	var cam: Array = r.andar
	_faz(h, EdicaoParedes.desenhar(dados, cam, Vector2(5, 0), Vector2(5, 8)))
	h.exec([Operacoes.cria(cam + ["comodos"], {"id": "q1", "ponto": [2, 2], "piso": "pedra"})], "Piso")
	var texto_dois := Receita.para_texto(dados)
	_faz(h, EdicaoParedes.desenhar(dados, cam, Vector2(0, 4), Vector2(10, 4)))
	igual(_n_comodos(dados, cam), 4)
	# apaga as duas metades da parede horizontal
	var A := _andar(dados, cam)
	var alvo := EdicaoParedes.trecho_perto(A, Vector2(2.5, 4), 0.1)
	verdade(not alvo.is_empty(), "acha a parede pelo ponto")
	_faz(h, EdicaoParedes.apagar(dados, cam, alvo.id))
	igual(_n_comodos(dados, cam), 3, "dois cômodos viraram um")
	alvo = EdicaoParedes.trecho_perto(_andar(dados, cam), Vector2(7.5, 4), 0.1)
	_faz(h, EdicaoParedes.apagar(dados, cam, alvo.id))
	igual(_n_comodos(dados, cam), 2)
	A = _andar(dados, cam)
	igual(A.nos.size(), 6, "nós que ficaram em linha foram dissolvidos")
	igual(A.trechos.size(), 7, "paredes em linha foram juntadas")
	var regs := 0
	for q in A.comodos:
		regs += 1
	igual(regs, 1, "registro repetido no mesmo cômodo foi tirado (%d)" % regs)
	_sem_erros(dados, "apagar")
	# desfazer volta exatamente
	h.desfazer()
	h.desfazer()
	h.desfazer()
	igual(Receita.para_texto(dados), texto_dois, "desfaz as apagadas e a parede")


func teste_ilha_dentro_de_sala_fura_o_piso() -> void:
	var dados := Receita.nova("X", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(10, 10))
	_faz(h, r)
	_faz(h, EdicaoParedes.sala(dados, r.andar, Vector2(4, 4), Vector2(6, 6)))
	var pl := Planta.do_andar(_andar(dados, r.andar))
	igual(pl.comodos.size(), 2)
	igual(pl.comodos[0].furos.size(), 1, "a sala grande tem um furo")
	var m := MalhaEstrutura.construir(dados.construcoes[0], {}, 3.0)
	perto(TC.area_topo(TC.triangulos(m.no, "Piso")), 100.0, 1e-3, "piso da sala com furo + piso da ilha = 100 m²")
	m.no.free()


func teste_mover_canto() -> void:
	var dados := Receita.nova("X", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(10, 8))
	_faz(h, r)
	var no := EdicaoParedes.no_perto(_andar(dados, r.andar), Vector2(10.1, 8.1), 0.5)
	verdade(not no.is_empty(), "acha o canto")
	_faz(h, EdicaoParedes.mover_no(dados, r.andar, no.id, Vector2(12, 8)))
	perto(Planta.do_andar(_andar(dados, r.andar)).comodos[0].area, 88.0, 1e-4, "sala virou trapézio")


func teste_cinquenta_paredes_poucas_malhas() -> void:
	# 6 x 6 cômodos de 3 m: 84 paredes; desenho por linhas como o mestre faria
	var dados := Receita.nova("X", 1.5)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(18, 18))
	_faz(h, r)
	for i in range(1, 6):
		_faz(h, EdicaoParedes.desenhar(dados, r.andar, Vector2(i * 3, 0), Vector2(i * 3, 18)))
		_faz(h, EdicaoParedes.desenhar(dados, r.andar, Vector2(0, i * 3), Vector2(18, i * 3)))
	var A := _andar(dados, r.andar)
	igual(A.trechos.size(), 84, "84 paredes")
	igual(_n_comodos(dados, r.andar), 36, "36 cômodos")
	var t0 := Time.get_ticks_usec()
	var m := MalhaEstrutura.construir(dados.construcoes[0], {}, 4.5)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("    84 paredes e 36 cômodos montados em %.1f ms, %d superfícies" % [ms, m.pecas])
	verdade(m.pecas < 42, "menos de uma chamada de desenho para cada duas paredes (%d)" % m.pecas)
	m.no.free()


func teste_casa_de_teste_do_repositorio() -> void:
	var r := Receita.ler("res://mapas/casa_teste.json")
	igual(r.erros.size(), 0, "casa_teste.json válida")
	var A: Dictionary = r.dados.construcoes[0].andares[0]
	igual(Planta.do_andar(A).comodos.size(), 5, "4 cômodos + 1 dividido na diagonal")
	igual(Receita.para_texto(r.dados), FileAccess.get_file_as_string("res://mapas/casa_teste.json"), "reabre igual ao arquivo")
