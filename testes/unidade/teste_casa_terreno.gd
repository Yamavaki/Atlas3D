extends TesteBase
## Etapa 7.3: casas no terreno (base, giro livre, assentar, aplanar embaixo, fundação automática).


func _casa_no_morro() -> Dictionary:
	var dados := Receita.nova("Casa no morro", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(10, 10), Vector2(16, 14))
	h.exec(r.ops, r.nome)
	var cam: Array = r.andar
	var r2 := EdicaoParedes.sala(dados, cam, Vector2(16, 10), Vector2(19, 14))
	h.exec(r2.ops, r2.nome)
	# rampa: o chão sobe 0,5 m por metro em x (de 10 a 19 m: 0..4,5 m)
	var t := Terreno.new()
	for j in range(0, 30):
		for i in range(0, 30):
			t.por_ponto(i, j, maxf(0.0, (i - 10) * 0.5))
	h.exec(t.ops_para(dados), "rampa")
	return {"dados": dados, "h": h, "cam": cam, "id": String(cam[1])}


func teste_pegada_une_comodos() -> void:
	var k := _casa_no_morro()
	var c: Dictionary = Receita.resolver(k.dados, ["construcoes", k.id])
	var P: Array = Construcoes.pegada(c)
	igual(P.size(), 1, "dois cômodos colados = uma pegada")
	perto(absf(Vetor2D.area(P[0])), 9.0 * 4.0, 0.01, "área 9 x 4")
	var faixa := Construcoes.terreno_sob(Terreno.de(k.dados), P)
	perto(faixa.x, 0.0, 0.01, "mais baixo")
	perto(faixa.y, 4.5, 0.01, "mais alto")


func teste_assentar_e_fundacao() -> void:
	var k := _casa_no_morro()
	var r := Construcoes.assentar(k.dados, k.id)
	k.h.exec(r.ops, r.nome)
	var c: Dictionary = Receita.resolver(k.dados, ["construcoes", k.id])
	perto(float(c.pos[1]), 4.5, 0.01, "piso no ponto mais alto do chão")
	var m := Fundacao.malha(c, Terreno.de(k.dados))
	verdade(m != null, "fundação no lado que desce")
	var caixa := m.get_aabb()
	perto(caixa.end.y, 4.5, 0.01, "fundação começa no piso")
	verdade(caixa.position.y < 0.0, "e entra no chão embaixo")
	# casa no plano, no chão: sem fundação
	k.h.desfazer()
	k.h.desfazer()  # tira a rampa
	c = Receita.resolver(k.dados, ["construcoes", k.id])
	verdade(Fundacao.malha(c, Terreno.de(k.dados)) == null, "casa no chão plano: sem fundação")


func teste_aplanar_embaixo() -> void:
	var k := _casa_no_morro()
	var r := Construcoes.mudar_lugar(k.dados, k.id, {"base_m": 2.0})
	k.h.exec(r.ops, r.nome)
	r = Construcoes.aplanar_embaixo(k.dados, k.id)
	verdade(not r.ops.is_empty(), "aplanou")
	k.h.exec(r.ops, r.nome)
	var t := Terreno.de(k.dados)
	perto(t.altura_em(Vector2(12, 12)), 2.0 - Construcoes.FOLGA_PISO, 0.01, "plano embaixo (lado baixo)")
	perto(t.altura_em(Vector2(18, 12)), 2.0 - Construcoes.FOLGA_PISO, 0.01, "plano embaixo (lado alto)")
	perto(t.altura_em(Vector2(25, 12)), 7.5, 0.01, "longe não mexe")
	var c: Dictionary = Receita.resolver(k.dados, ["construcoes", k.id])
	verdade(Fundacao.malha(c, t) == null, "aplanado: sem fundação")
	k.h.desfazer()
	perto(Terreno.de(k.dados).altura_em(Vector2(18, 12)), 4.0, 0.01, "desfazer volta o morro")


func teste_giro_em_volta_do_meio() -> void:
	var k := _casa_no_morro()
	var c: Dictionary = Receita.resolver(k.dados, ["construcoes", k.id])
	var antes := Construcoes.caixa(c, 0.0).get_center()
	var r := Construcoes.mudar_lugar(k.dados, k.id, {"giro": 17.0})
	k.h.exec(r.ops, r.nome)
	c = Receita.resolver(k.dados, ["construcoes", k.id])
	perto(float(c.giro), 17.0, 1e-3, "17 graus")
	var t := Construcoes.xf(c)
	# o meio da casa (local 14.5, 12) continua no mesmo ponto do mundo
	verdade((t * Vector2(14.5, 12.0)).distance_to(antes) < 0.01, "meio parado: %s vs %s" % [t * Vector2(14.5, 12.0), antes])
	# os cantos giraram
	var canto := t * Vector2(10, 10)
	verdade(canto.distance_to(Vector2(10, 10)) > 0.5, "canto saiu do lugar")
	igual(Construcoes.mudar_lugar(k.dados, k.id, {"giro": 17.0}).ops.size(), 0, "mesmo giro: nada")
	k.h.desfazer()
	c = Receita.resolver(k.dados, ["construcoes", k.id])
	perto(float(c.get("giro", 0.0)), 0.0, 1e-6, "desfazer volta")


func teste_construtor_faz_e_refaz_fundacao() -> void:
	var k := _casa_no_morro()
	var r := Construcoes.assentar(k.dados, k.id)
	k.h.exec(r.ops, r.nome)
	var cm := ConstrutorMapa.new()
	cm.receita = ""  # quem monta é o teste
	arvore.root.add_child(cm)
	cm.montar(k.dados)
	verdade(cm.find_children("Fundacao_" + k.id, "", true, false).size() == 1, "fundação montada")
	r = Construcoes.aplanar_embaixo(k.dados, k.id)
	var lote: Dictionary = k.h.exec(r.ops, r.nome)
	cm.atualizar(lote)
	await arvore.process_frame
	verdade(cm.find_children("Fundacao_" + k.id, "", true, false).is_empty(), "aplanado: fundação some")
	lote = k.h.desfazer()
	cm.atualizar(lote, -1)
	verdade(cm.find_children("Fundacao_" + k.id, "", true, false).size() == 1, "desfazer: volta")
	cm.queue_free()
