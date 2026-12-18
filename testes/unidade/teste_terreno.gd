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
	cm.queue_free()
