extends TesteBase
## Etapa 7.1: núcleo do terreno (alturas em blocos, pincéis, pintura em camadas, geradores, água).


func _receita() -> Dictionary:
	return Receita.nova("Terreno", 1.0)


func teste_sem_terreno_e_plano() -> void:
	var t := Terreno.de(_receita())
	verdade(t.vazio(), "mapa sem terreno")
	perto(t.altura_em(Vector2(12.3, -7.8)), 0.0, 1e-6, "altura 0 em todo lugar")
	perto(t.inclinacao_em(Vector2(3, 3)), 0.0, 1e-3, "plano")


func teste_blocos_e_codigo() -> void:
	var t := Terreno.new()
	t.por_ponto(0, 0, 1.5)
	t.por_ponto(-1, -1, -2.25)
	t.por_ponto(17, 3, 0.37)
	igual(t.tocados.size(), 3, "três blocos (pontos negativos no bloco -1)")
	var dados := _receita()
	var h := Historico.new(dados)
	h.exec(t.ops_para(dados), "teste")
	var t2 := Terreno.de(dados)
	perto(t2.ponto(0, 0), 1.5, 1e-6, "volta da receita (cm)")
	perto(t2.ponto(-1, -1), -2.25, 1e-6, "negativo")
	perto(t2.ponto(17, 3), 0.37, 1e-6, "outro bloco")
	perto(t2.altura_em(Vector2(0.5, 0.0)), 0.75, 1e-6, "interpola no meio")
	igual(Receita.validar(dados).erros, [], "receita válida")
	h.desfazer()
	verdade(typeof(dados.get("terreno")) != TYPE_DICTIONARY or dados.terreno.blocos.is_empty(), "desfazer tira os blocos")


func teste_pinceis() -> void:
	var dados := _receita()
	var h := Historico.new(dados)
	var r := EdicaoTerreno.pincel(dados, "subir", Vector2(10, 10), 4.0, 2.0)
	verdade(not r.ops.is_empty(), "subiu")
	h.exec(r.ops, r.nome)
	var t := Terreno.de(dados)
	perto(t.altura_em(Vector2(10, 10)), 2.0, 0.01, "2 m no centro")
	perto(t.altura_em(Vector2(14.5, 10)), 0.0, 1e-6, "fora do raio não mexe")
	verdade(t.altura_em(Vector2(12, 10)) > 0.5 and t.altura_em(Vector2(12, 10)) < 2.0, "borda suave")
	verdade(t.inclinacao_em(Vector2(12, 10)) > 10.0, "morro tem inclinação")
	r = EdicaoTerreno.pincel(dados, "nivelar", Vector2(10, 10), 3.0, 1.0, 0.5)
	h.exec(r.ops, r.nome)
	perto(Terreno.de(dados).altura_em(Vector2(10, 10)), 0.5, 0.01, "nivelar leva ao alvo no centro")
	var antes := Terreno.de(dados).altura_em(Vector2(11.5, 10))
	r = EdicaoTerreno.pincel(dados, "alisar", Vector2(10, 10), 6.0, 1.0)
	h.exec(r.ops, r.nome)
	verdade(absf(Terreno.de(dados).altura_em(Vector2(11.5, 10)) - antes) > 0.001, "alisar mexe")
	r = EdicaoTerreno.pincel(dados, "descer", Vector2(30, 30), 2.0, 1.0)
	h.exec(r.ops, r.nome)
	perto(Terreno.de(dados).altura_em(Vector2(30, 30)), -1.0, 0.01, "buraco")
	# desfazer tudo volta ao plano
	for i in 5:
		h.desfazer()
	perto(Terreno.de(dados).altura_em(Vector2(10, 10)), 0.0, 1e-6, "desfazer volta")


func teste_pintura_em_camadas() -> void:
	var dados := _receita()
	var h := Historico.new(dados)
	var t := Terreno.de(dados)
	igual(t.camada_visivel(5, 5), "cm1", "fundo = primeira camada")
	verdade(EdicaoTerreno.pintar(dados, "cm1", Vector2(5, 5), 2.0).ops.is_empty(), "o fundo não se pinta")
	var r := EdicaoTerreno.pintar(dados, "cm2", Vector2(5, 5), 3.0, 1.0)
	h.exec(r.ops, r.nome)
	t = Terreno.de(dados)
	igual(t.camada_visivel(5, 5), "cm2", "terra pintada por cima")
	igual(t.camada_visivel(20, 20), "cm1", "longe continua grama")
	r = EdicaoTerreno.pintar(dados, "cm3", Vector2(5, 5), 1.5, 1.0)
	h.exec(r.ops, r.nome)
	igual(Terreno.de(dados).camada_visivel(5, 5), "cm3", "pedra por cima da terra")
	# camada de baixo sobe: a terra passa a cobrir a pedra
	r = EdicaoTerreno.mover_camada(dados, "cm2", 1)
	h.exec(r.ops, r.nome)
	igual(Terreno.de(dados).camada_visivel(5, 5), "cm2", "ordem das camadas manda")
	r = EdicaoTerreno.mudar_camada(dados, "cm2", {"cor": "#a08060", "cor2": "#604020"})
	h.exec(r.ops, r.nome)
	igual(String(Terreno.de(dados).camadas[2].cor), "#a08060", "cor da camada")
	r = EdicaoTerreno.pintar(dados, "cm2", Vector2(5, 5), 3.0, 1.0, true)
	h.exec(r.ops, r.nome)
	igual(Terreno.de(dados).camada_visivel(5, 5), "cm3", "apagar a terra mostra a pedra")
	r = EdicaoTerreno.apagar_camada(dados, "cm3")
	h.exec(r.ops, r.nome)
	igual(Terreno.de(dados).camada_visivel(5, 5), "cm1", "sem a pedra, volta o fundo")
	igual(Receita.validar(dados).erros, [], "receita válida")
	r = EdicaoTerreno.nova_camada(dados, "Areia", "areia", "#e0d0a0")
	h.exec(r.ops, r.nome)
	igual(Terreno.de(dados).camadas.size(), 3, "camada nova")


func teste_geradores_e_agua() -> void:
	var dados := _receita()
	var h := Historico.new(dados)
	var r := EdicaoTerreno.gerar(dados, "acidentado", Rect2(0, 0, 64, 64), {"semente": 7, "amplitude_m": 5.0})
	h.exec(r.ops, r.nome)
	var t := Terreno.de(dados)
	var mn := INF
	var mx := -INF
	for j in range(0, 65, 4):
		for i in range(0, 65, 4):
			mn = minf(mn, t.ponto(i, j))
			mx = maxf(mx, t.ponto(i, j))
	verdade(mx - mn > 1.0 and mx <= 5.01 and mn >= -5.01, "relevo entre -5 e 5 m (%.2f..%.2f)" % [mn, mx])
	var lago := PackedVector2Array([Vector2(20, 20), Vector2(34, 20), Vector2(34, 32), Vector2(20, 32)])
	r = EdicaoTerreno.lago(dados, lago, 1.5)
	h.exec(r.ops, r.nome)
	t = Terreno.de(dados)
	var nivel := t.agua_em(Vector2(27, 26))
	verdade(not is_nan(nivel), "água no lago")
	verdade(t.altura_em(Vector2(27, 26)) < nivel - 1.0, "fundo do lago abaixo da água")
	verdade(is_nan(t.agua_em(Vector2(50, 50))), "sem água fora")
	r = EdicaoTerreno.rio(dados, PackedVector2Array([Vector2(0, 50), Vector2(60, 55)]), 4.0)
	h.exec(r.ops, r.nome)
	t = Terreno.de(dados)
	verdade(not is_nan(t.agua_em(Vector2(30, 52.5))), "água no rio")
	verdade(t.altura_em(Vector2(30, 52.5)) < t.agua_em(Vector2(30, 52.5)), "leito abaixo da água")
	igual(Receita.validar(dados).erros, [], "receita válida")


func teste_aplanar() -> void:
	var dados := _receita()
	var h := Historico.new(dados)
	var r := EdicaoTerreno.gerar(dados, "acidentado", Rect2(0, 0, 40, 40), {"semente": 3})
	h.exec(r.ops, r.nome)
	var casa := PackedVector2Array([Vector2(10, 10), Vector2(18, 10), Vector2(18, 16), Vector2(10, 16)])
	r = EdicaoTerreno.aplanar(dados, casa, 1.2, 2.0)
	h.exec(r.ops, r.nome)
	var t := Terreno.de(dados)
	for p in [Vector2(10, 10), Vector2(14, 13), Vector2(18, 16)]:
		perto(t.altura_em(p), 1.2, 0.011, "plano embaixo da casa em %s" % p)


func teste_malha_e_atualizacao_por_pedaco() -> void:
	var dados := _receita()
	var h := Historico.new(dados)
	var r := EdicaoTerreno.gerar(dados, "acidentado", Rect2(0, 0, 128, 128), {"semente": 5})
	h.exec(r.ops, r.nome)
	h.exec([Operacoes.muda(dados, ["terreno"], {"area_m": [0, 0, 128, 128]})], "área")
	var cm := ConstrutorMapa.new()
	cm.receita = ""
	arvore.root.add_child(cm)
	cm.montar(dados)
	var no: Node3D = cm.find_child("Terreno", true, false)
	verdade(no != null, "nó do terreno")
	igual(no.get_child_count(), 4, "128 m = 2 × 2 pedaços de 64 m")
	var longe: Node = no.get_node("TP_1_1")
	var perto_no: Node = no.get_node("TP_0_0")
	r = EdicaoTerreno.pincel(dados, "subir", Vector2(10, 10), 3.0, 2.0)
	var lote := h.exec(r.ops, r.nome)
	cm.atualizar(lote)
	verdade(is_instance_valid(longe) and not longe.is_queued_for_deletion(), "pedaço longe não é refeito")
	verdade(not is_instance_valid(perto_no) or perto_no.is_queued_for_deletion(), "pedaço da pincelada é refeito")
	# água e cor da camada não refazem o relevo
	longe = no.get_node("TP_1_1")
	r = EdicaoTerreno.lago(dados, PackedVector2Array([Vector2(80, 80), Vector2(95, 80), Vector2(95, 95), Vector2(80, 95)]))
	cm.atualizar(h.exec(r.ops, r.nome))
	verdade(no.get_node_or_null("Agua") != null, "água montada")
	longe = no.get_node("TP_0_0")
	r = EdicaoTerreno.mudar_camada(dados, "cm2", {"cor": "#ff0000"})
	cm.atualizar(h.exec(r.ops, r.nome))
	verdade(is_instance_valid(longe) and not longe.is_queued_for_deletion(), "mudar cor só troca o material")
	# pintar só muda a textura da pintura: nenhum pedaço é refeito
	var pedacos := no.get_children().filter(func(x): return String(x.name).begins_with("TP_"))
	r = EdicaoTerreno.pintar(dados, "cm2", Vector2(30, 30), 3.0, 1.0)
	cm.atualizar(h.exec(r.ops, r.nome))
	verdade(pedacos.all(func(x): return is_instance_valid(x) and not x.is_queued_for_deletion()), "pintar não refaz malha")
	var masc: MascarasTerreno = cm._terreno_m._mascaras
	verdade(masc.valor(1, 30, 30) > 0.9, "pintura no pixel do ponto (%.2f)" % masc.valor(1, 30, 30))
	verdade(masc.valor(1, 100, 100) < 0.01, "longe sem pintura")
	verdade(cm.material_terreno().get_shader_parameter("mascaras_a") is ImageTexture, "textura no material")
	# subir no meio de um bloco refaz só o pedaço dele
	pedacos = no.get_children().filter(func(x): return String(x.name).begins_with("TP_"))
	r = EdicaoTerreno.pincel(dados, "subir", Vector2(24, 24), 2.0, 1.0)
	cm.atualizar(h.exec(r.ops, r.nome))
	igual(pedacos.filter(func(x): return x.is_queued_for_deletion()).size(), 1, "relevo no meio do pedaço refaz só ele")
	igual(MalhaTerreno.pedacos_do_bloco(Vector2i(3, 0)), [Vector2i(0, -1), Vector2i(1, -1), Vector2i(0, 0), Vector2i(1, 0)], "bloco na borda do pedaço (o vizinho lê a borda)")
	igual(MalhaTerreno.pedacos_do_bloco(Vector2i(1, 1)), [Vector2i(0, 0)], "bloco no meio")
	cm.queue_free()


func teste_rio_desce_com_o_terreno() -> void:
	var dados := _receita()
	var h := Historico.new(dados)
	# morro em 0..20, vale fundo no meio (x 40), morro de novo em 80: o rio clicado só nas pontas
	var r := EdicaoTerreno.pincel(dados, "subir", Vector2(5, 20), 12.0, 4.0)
	h.exec(r.ops, r.nome)
	r = EdicaoTerreno.pincel(dados, "descer", Vector2(40, 20), 10.0, 3.0)
	h.exec(r.ops, r.nome)
	r = EdicaoTerreno.pincel(dados, "subir", Vector2(80, 20), 8.0, 1.0)
	h.exec(r.ops, r.nome)
	var antes := Terreno.de(dados)
	var chao_vale := antes.altura_em(Vector2(40, 20))
	r = EdicaoTerreno.rio(dados, PackedVector2Array([Vector2(0, 20), Vector2(80, 20)]), 4.0)
	h.exec(r.ops, r.nome)
	var t := Terreno.de(dados)
	var a: Dictionary = t.aguas[0]
	var niv: Array = a.niveis
	igual(niv.size(), a.linha.size(), "um nível por ponto da linha")
	verdade(float(niv[0]) > float(niv[-1]), "desce do morro para o vale")
	var sobe := false
	for i in niv.size() - 1:
		sobe = sobe or float(niv[i + 1]) > float(niv[i]) + 1e-4
	verdade(not sobe, "nunca sobe")
	verdade(t.agua_em(Vector2(40, 20)) <= chao_vale - 0.19, "no vale a água fica abaixo do chão de antes (%.2f, chão %.2f)" % [t.agua_em(Vector2(40, 20)), chao_vale])
	var seca := 0
	for x in range(0, 81, 2):
		var p := Vector2(x, 20)
		if t.altura_em(p) >= t.agua_em(p):
			seca += 1
	igual(seca, 0, "leito sempre abaixo da água")
	verdade(t.agua_em(Vector2(5, 20)) > t.agua_em(Vector2(40, 20)) + 1.0, "no morro a água é mais alta")
	var m := MalhaTerreno.agua(t)
	var V: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	verdade(V[0].y > V[V.size() - 1].y + 0.5 or V[V.size() - 1].y > V[0].y + 0.5, "malha da água em rampa")
	# rio descendo pela encosta (morro de um lado só): nas duas margens o chão fica acima da água
	dados = _receita()
	h = Historico.new(dados)
	r = EdicaoTerreno.pincel(dados, "subir", Vector2(30, 0), 30.0, 6.0)
	h.exec(r.ops, r.nome)
	r = EdicaoTerreno.rio(dados, PackedVector2Array([Vector2(0, 18), Vector2(60, 18)]), 6.0)
	h.exec(r.ops, r.nome)
	t = Terreno.de(dados)
	var acima := 0
	for x in range(2, 59, 2):
		var nv := t.agua_em(Vector2(x, 18))
		for z in [14.5, 21.5]:
			if t.altura_em(Vector2(x, z)) < nv:
				acima += 1
	igual(acima, 0, "água não passa por cima das margens na encosta")
