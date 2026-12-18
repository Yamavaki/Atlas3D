extends TesteBase
## Etapa 5, parte 3: telhado (alas convexas, a mais alta vence), oitões, perfis e telhado automático.


func _ala(contorno: Array, extra := {}) -> Dictionary:
	var a := {"id": "l%d" % randi(), "contorno": contorno, "base_m": 3.0, "tipo": "quatro", "inclinacao_graus": 45.0, "beiral_m": 0.0}
	a.merge(extra, true)
	return a


func _ret(x0: float, z0: float, x1: float, z1: float) -> Array:
	return [[x0, z0], [x1, z0], [x1, z1], [x0, z1]]


func _area(pecas: Array) -> float:
	var s := 0.0
	for pc in pecas:
		s += absf(Vetor2D.area(pc.poli))
	return s


## Área da união dos contornos com beiral (o que o telhado tem que cobrir sem buraco nem sobra).
func _area_uniao(alas: Array) -> float:
	var polis: Array = []
	for A in alas:
		var atual: PackedVector2Array = A.E
		var resto: Array = []
		for P in polis:
			var m := Geometry2D.merge_polygons(atual, P)
			if m.size() == 1:
				atual = m[0]
			else:
				resto.append(P)
		resto.append(atual)
		polis = resto
	var s := 0.0
	for P in polis:
		s += absf(Vetor2D.area(P))
	return s


func teste_quatro_aguas_num_retangulo() -> void:
	var t := {"alas": [_ala(_ret(0, 0, 10, 6))]}
	var pc := Telhado.pecas(t)
	igual(pc.size(), 4, "quatro panos")
	perto(_area(pc), 60.0, 1e-3, "cobre a casa inteira")
	perto(Telhado.altura_em(pc, Vector2(5, 3)), 6.0, 1e-3, "cumeeira 3 m acima da base (45°, meia largura 3)")
	perto(Telhado.altura_em(pc, Vector2(5, 0.001)), 3.0, 0.01, "na beira fica na base")
	perto(Telhado.altura_em(pc, Vector2(1, 3)), 4.0, 1e-3, "espigão: 1 m da ponta = 1 m de altura")
	verdade(is_nan(Telhado.altura_em(pc, Vector2(20, 3))), "fora do telhado: sem altura")
	igual(Telhado.oitoes(Telhado.alas_de(t)).size(), 0, "quatro águas não tem oitão")
	# com beiral: passa da parede e continua descendo
	var tb := {"alas": [_ala(_ret(0, 0, 10, 6), {"beiral_m": 0.5})]}
	var pb := Telhado.pecas(tb)
	perto(_area(pb), 11.0 * 7.0, 1e-3, "beiral de 0,5 m em volta")
	perto(Telhado.altura_em(pb, Vector2(5, -0.45)), 2.55, 0.01, "beiral desce abaixo da base")


func teste_duas_aguas_tem_oitoes() -> void:
	var t := {"alas": [_ala(_ret(0, 0, 10, 6), {"tipo": "duas", "beiral_m": 0.3})]}
	var alas := Telhado.alas_de(t)
	var pc := Telhado.visiveis(alas)
	igual(pc.size(), 2, "dois panos")
	perto(Telhado.altura_em(pc, Vector2(0.5, 3)), 6.0, 1e-3, "cumeeira vai até a ponta (oitão)")
	var oi := Telhado.oitoes(alas)
	igual(oi.size(), 2, "dois oitões nos lados curtos")
	for o in oi:
		perto(absf((o.b - o.a).length()), 6.0, 1e-3, "oitão no lado de 6 m")
		var hmax := 0.0
		for trecho in o.fora:
			hmax = maxf(hmax, maxf(trecho.h0, trecho.h1))
		perto(hmax, 6.0, 0.01, "oitão sobe até a cumeeira")
	perto(_area(pc), 10.6 * 6.6, 1e-3, "beiral de empena também")


func teste_L_sem_buraco_nem_sobra() -> void:
	# ala principal 10 x 6 e ala do L 4 x 10 que entra até o outro lado da principal
	var t := {"alas": [_ala(_ret(0, 0, 10, 6), {"beiral_m": 0.4}), _ala(_ret(0, 0, 4, 12), {"beiral_m": 0.4})]}
	var alas := Telhado.alas_de(t)
	var pc := Telhado.visiveis(alas)
	perto(_area(pc), _area_uniao(alas), 0.01, "a soma dos panos é a área da união (nada sobra, nada falta)")
	# em cada ponto vale a mais alta
	for p in [Vector2(2, 3), Vector2(5, 3), Vector2(2, 9), Vector2(3.5, 5.5), Vector2(8, 1)]:
		var h0 := NAN
		for A in alas:
			var h := Telhado.altura_em(Telhado.visiveis([A]), p)
			if not is_nan(h):
				h0 = h if is_nan(h0) else maxf(h0, h)
		perto(Telhado.altura_em(pc, p), h0, 1e-3, "a mais alta vence em %s" % p)
	# nenhum pano abaixo do beiral
	for x in pc:
		for p in x.poli:
			verdade(Telhado.altura_plano(x.plano, p) >= 3.0 - 0.4 - 1e-3, "nada abaixo do beiral")


func teste_larguras_diferentes_e_empate() -> void:
	# ala estreita (4 m) entrando numa larga (8 m): a cumeeira baixa morre no pano da larga
	var t := {"alas": [_ala(_ret(0, 0, 12, 8)), _ala(_ret(4, 0, 8, 14))]}
	var alas := Telhado.alas_de(t)
	var pc := Telhado.visiveis(alas)
	perto(_area(pc), _area_uniao(alas), 0.01, "sem buraco")
	perto(Telhado.altura_em(pc, Vector2(6, 11)), 5.0, 1e-3, "cumeeira da estreita: 2 m")
	perto(Telhado.altura_em(pc, Vector2(6, 4)), 7.0, 1e-3, "dentro da larga vale a larga (4 m)")
	# duas alas iguais lado a lado no mesmo plano: a primeira fica com o empate
	var t2 := {"alas": [_ala(_ret(0, 0, 10, 6), {"tipo": "duas"}), _ala(_ret(0, 0, 10, 6), {"tipo": "duas"})]}
	var p2 := Telhado.pecas(t2)
	perto(_area(p2), 60.0, 1e-3, "sem pano dobrado")
	verdade(p2.all(func(x): return int(x.ala) == 0), "nada da segunda ala aparece")


func teste_patio_e_U() -> void:
	# pátio: quatro alas em volta de um buraco
	var t := {"alas": [_ala(_ret(0, 0, 12, 3)), _ala(_ret(0, 9, 12, 12)), _ala(_ret(0, 0, 3, 12)), _ala(_ret(9, 0, 12, 12))]}
	var alas := Telhado.alas_de(t)
	var pc := Telhado.visiveis(alas)
	perto(_area(pc), 144.0 - 36.0, 0.01, "cobre tudo menos o pátio")
	verdade(is_nan(Telhado.altura_em(pc, Vector2(6, 6))), "o pátio fica aberto")
	perto(Telhado.altura_em(pc, Vector2(1.5, 1.5)), 4.5, 1e-3, "canto: cumeeiras se cruzam")


func teste_cone_cupula_mansarda_e_topo_plano() -> void:
	var oito: Array = []
	for i in 8:
		var ang := TAU * i / 8.0
		oito.append([5 + 3 * cos(ang), 5 + 3 * sin(ang)])
	var cone := Telhado.pecas({"alas": [_ala(oito, {"tipo": "cone", "inclinacao_graus": 70.0})]})
	igual(cone.size(), 8, "cone de 8 lados = 8 panos")
	var apotema := 3.0 * cos(PI / 8.0)
	perto(Telhado.altura_em(cone, Vector2(5, 5)), 3.0 + apotema * tan(deg_to_rad(70.0)), 0.01, "ponta do cone")
	var cup := Telhado.pecas({"alas": [_ala(oito, {"tipo": "cupula"})]}, 6)
	igual(cup.size(), 8 * 6, "cúpula: 6 faixas por lado")
	perto(Telhado.altura_em(cup, Vector2(5, 5)), 3.0 + apotema, 0.01, "cúpula: meia esfera (altura = raio)")
	var man := Telhado.pecas({"alas": [_ala(_ret(0, 0, 10, 10), {"tipo": "mansarda", "inclinacao_graus": 70.0})]})
	igual(man.size(), 8, "mansarda: 2 trechos em cada um dos 4 lados")
	var db := 5.0 * 0.35
	perto(Telhado.altura_em(man, Vector2(5, db)), 3.0 + db * tan(deg_to_rad(70.0)), 0.01, "quebra da mansarda")
	verdade(Telhado.altura_em(man, Vector2(5, 5)) < 3.0 + 5.0 * tan(deg_to_rad(70.0)), "o topo é mais baixo que se fosse todo íngreme")
	var corte := Telhado.pecas({"alas": [_ala(_ret(0, 0, 10, 10), {"altura_max_m": 2.0})]})
	perto(Telhado.altura_em(corte, Vector2(5, 5)), 5.0, 1e-3, "altura máxima: topo plano")
	perto(Telhado.topo(corte), 5.0, 1e-3, "nada passa da altura máxima")
	var pl := Telhado.pecas({"alas": [_ala(_ret(0, 0, 4, 4), {"tipo": "plano"})]})
	perto(Telhado.altura_em(pl, Vector2(2, 2)), 3.0 + Telhado.PLANO_ALTURA, 1e-3, "plano = laje em cima da parede")
	var meia := Telhado.pecas({"alas": [_ala(_ret(0, 0, 6, 3), {"tipo": "meia", "lado": 0})]})
	perto(Telhado.altura_em(meia, Vector2(3, 2.9)), 3.0 + 2.9, 0.01, "meia-água sobe do lado 0 até o outro")
	igual(Telhado.oitoes(Telhado.alas_de({"alas": [_ala(_ret(0, 0, 6, 3), {"tipo": "meia", "lado": 0})]})).size(), 3, "meia-água: 3 lados fechados")


# ------------------------------------------------------------------ automático
func _casa(retangulos: Array, pe := 3.0) -> Dictionary:
	var dados := Receita.nova("T", 1.0)
	var h := Historico.new(dados)
	var cam: Array = []
	for r in retangulos:
		var res := EdicaoParedes.sala(dados, cam, Vector2(r[0], r[1]), Vector2(r[2], r[3]))
		h.exec(res.ops, res.nome)
		if cam.is_empty():
			cam = res.andar
	if absf(pe - 3.0) > 0.01:
		h.exec(EdicaoAndares.mudar(dados, cam, {"pe_direito_m": pe}).ops, "pe")
	return {"dados": dados, "h": h, "cam": cam}


func _auto(retangulos: Array, descobertos := []) -> Dictionary:
	var k := _casa(retangulos)
	for p in descobertos:
		var rd := EdicaoTelhado.alternar_descoberto(k.dados, k.cam, p)
		k.h.exec(rd.ops, rd.nome)
	var r := EdicaoTelhado.automatico(k.dados, k.cam, {"beiral_m": 0.0})
	k.h.exec(r.ops, r.nome)
	var c: Dictionary = Receita.resolver(k.dados, k.cam.slice(0, 2))
	k["c"] = c
	k["alas"] = c.telhados[0].alas if c.has("telhados") else []
	return k


func teste_automatico_L_T_U_cruz_e_patio() -> void:
	var L := _auto([[0, 0, 10, 6], [0, 6, 4, 12]])
	igual(L.alas.size(), 2, "L: duas alas")
	var cobre := func(alas: Array) -> float:
		return _area(Telhado.pecas({"alas": alas}))
	# as alas se cruzam: a do L entra na principal até o outro lado
	var maior := 0.0
	for a in L.alas:
		var cx := Vetor2D.caixa(EdicaoTelhado._poli(a.contorno))
		maior = maxf(maior, cx.size.y)
	perto(maior, 12.0 + 0.2, 0.01, "ala do L esticada até a outra ponta (12 m + parede)")
	perto(cobre.call(L.alas), 10.2 * 6.2 + 4.2 * 6.0, 0.05, "L coberto inteiro")
	perto(float(L.alas[0].base_m), 3.0, 1e-6, "apoiado no topo das paredes")
	var T := _auto([[0, 0, 12, 4], [4, 4, 8, 10]])
	igual(T.alas.size(), 2, "T: duas alas")
	var U := _auto([[0, 0, 12, 4], [0, 4, 4, 10], [8, 4, 12, 10]])
	igual(U.alas.size(), 3, "U: três alas")
	var cruz := _auto([[4, 0, 8, 4], [0, 4, 12, 8], [4, 8, 8, 12]])
	igual(cruz.alas.size(), 2, "cruz: duas alas")
	var fechado := _auto([[0, 0, 12, 3], [0, 9, 12, 12], [0, 3, 3, 9], [9, 3, 12, 9]])
	igual(fechado.alas.size(), 1, "pátio sem marcar: o miolo fechado conta como cômodo")
	var patio := _auto([[0, 0, 12, 3], [0, 9, 12, 12], [0, 3, 3, 9], [9, 3, 12, 9]], [Vector2(6, 6)])
	igual(patio.alas.size(), 4, "pátio: quatro alas")
	verdade(is_nan(Telhado.altura_em(Telhado.pecas({"alas": patio.alas}), Vector2(6, 6))), "pátio sem telhado")
	# desfazer tira o telhado
	patio.h.desfazer()
	verdade(not Receita.resolver(patio.dados, patio.cam.slice(0, 2)).has("telhados"), "desfazer tira o telhado")
	igual(Receita.validar(L.dados).erros.size(), 0, "receita válida com telhado")


func teste_automatico_planta_torta_e_casa_de_dois_andares() -> void:
	var girada := _casa([[0, 0, 6, 4]])
	var c: Dictionary = Receita.resolver(girada.dados, girada.cam.slice(0, 2))
	# gira a planta 30° dentro da construção: continua um retângulo (uma ala só)
	var A: Dictionary = c.andares[0]
	for n in A.nos:
		var v := Vector2(float(n.p[0]), float(n.p[1])).rotated(deg_to_rad(30))
		n.p = [v.x, v.y]
	var alas := EdicaoTelhado.alas_automaticas(c)
	igual(alas.size(), 1, "retângulo girado: uma ala")
	# sobrado: o telhado vai em cima do andar de cima, sem cobrir a varanda
	var Sob := preload("res://testes/apoio/sobrado.gd")
	var s := Sob.montar()
	var ra := EdicaoTelhado.automatico(s.dados, s.terreo)
	s.h.exec(ra.ops, ra.nome)
	var cs: Dictionary = Receita.resolver(s.dados, s.terreo.slice(0, 2))
	igual(cs.telhados[0].alas.size(), 1, "sobrado: uma ala")
	perto(float(cs.telhados[0].alas[0].base_m), 6.0, 1e-6, "em cima do segundo andar")
	var pc := Telhado.pecas(cs.telhados[0])
	verdade(is_nan(Telhado.altura_em(pc, Vector2(11.5, 2))), "varanda (guarda-corpo) sem telhado")
	verdade(not is_nan(Telhado.altura_em(pc, Vector2(3, 5.5))), "mezanino fica coberto")
	# casa com ala térrea: o térreo que sobra ganha telhado mais baixo
	var k := _casa([[0, 0, 6, 6], [6, 0, 10, 6]])
	var rn := EdicaoAndares.novo(k.dados, k.cam, false)
	k.h.exec(rn.ops, rn.nome)
	k.h.exec(EdicaoParedes.sala(k.dados, rn.andar, Vector2(0, 0), Vector2(6, 6)).ops, "sala")
	var al := EdicaoTelhado.alas_automaticas(Receita.resolver(k.dados, k.cam.slice(0, 2)))
	igual(al.size(), 2, "um telhado alto e um baixo")
	perto(float(al[0].base_m), 6.0, 1e-6, "o alto primeiro")
	perto(float(al[1].base_m), 3.0, 1e-6, "o baixo em cima do térreo")
	var cx := Vetor2D.caixa(EdicaoTelhado._poli(al[1].contorno))
	verdade(cx.position.x > 5.0, "o baixo só na parte sem andar em cima")


func teste_telhado_na_malha_no_corte_e_na_visao() -> void:
	var k := _auto([[0, 0, 10, 6], [0, 6, 4, 12]])
	var c: Dictionary = k.c
	var r := MalhaEstrutura.construir(c, {}, 8.0)
	var no: Node3D = r.no
	var tel := no.find_children("Telhado_*", "Node3D", false, false)
	igual(tel.size(), 1, "um nó de telhado")
	if tel.is_empty():
		no.free()
		return
	perto(float(tel[0].get_meta("cota")), 3.0, 1e-6, "cota do telhado = base (topo das paredes)")
	verdade(tel[0].find_children("*", "MeshInstance3D", true, false).size() >= 1, "tem malha")
	no.free()
	# corte: olhando o andar (cota 0) o telhado some; sem corte, aparece
	var cm := ConstrutorMapa.new()
	arvore.root.add_child(cm)
	cm.montar(k.dados)
	var cid := String(c.id)
	cm.cortes = {cid: 0.0}
	var tn: Node3D = cm.find_children("Telhado_*", "Node3D", true, false)[0]
	verdade(bool(tn.get_meta("cortado")), "cortado olhando de dentro")
	var cam_tel := int(tn.get_meta("camada", 0))
	verdade(cam_tel > 0 and cm.lotes.cortada(cam_tel), "a camada do telhado nos lotes some (o shader deixa só a sombra)")
	cm.cortes = {}
	verdade(not bool(tn.get_meta("cortado")), "sem corte aparece")
	verdade(not cm.lotes.cortada(cam_tel), "e volta nos lotes")
	cm.queue_free()
	# visão 3D: de dentro (olho a 1,6 m) até um ponto alto lá fora atravessa o telhado; pela janela, não
	var b := Bloqueios.da_receita(k.dados)
	igual(b.telhados.size(), 1, "telhado nos bloqueios")
	verdade(b.cruza_3d(Vector3(5, 1.6, 3), Vector3(5, 20, 3)), "para cima: o telhado barra")
	verdade(not b.cruza_3d(Vector3(20, 1.6, 3), Vector3(20, 20, 3)), "fora da casa: nada barra")
	verdade(b.cruza_3d(Vector3(5, 10, 3), Vector3(5, 1.6, 3)), "de cima para dentro: barra")


func _cumeeiras(k: Dictionary) -> Array[float]:
	var alturas: Array[float] = []
	for A in Telhado.alas_de(k.c.telhados[0]):
		var h := 0.0
		for no: Vector2 in A.nos:
			h = maxf(h, no.y)
		alturas.append(A.base + h)
	return alturas


func teste_automatico_cumeeira_na_mesma_altura() -> void:
	# T com a ala estreita (4 m) no meio da larga (6 m): a estreita fica mais inclinada e as cumeeiras se encontram
	var k := _auto([[0, 0, 10, 6], [3, 6, 7, 12]])
	igual(k.alas.size(), 2, "duas alas")
	if k.alas.size() < 2:
		return
	var alturas := _cumeeiras(k)
	perto(alturas[0], alturas[1], 0.02, "cumeeiras na mesma altura")
	var incl: Array = k.alas.map(func(a): return float(a.get("inclinacao_graus", Telhado.INCLINACAO)))
	verdade(absf(float(incl[0]) - float(incl[1])) > 1.0, "inclinações diferentes (%s)" % str(incl))


func teste_automatico_L_rente_um_plano_so() -> void:
	# L com a parede de fora reta (x = 0 nas duas alas): aquele lado do telhado é um plano só. Pedido do
	# Gustavo (22:55): a cumeeira da ala fica no centro dela; o lado de ponta da ala grande na mesma linha
	# ganha a inclinação da ala estreita.
	var k := _auto([[0, 0, 10, 6], [0, 6, 4, 12]])
	igual(k.alas.size(), 2, "duas alas")
	if k.alas.size() < 2:
		return
	verdade(not k.alas[1].has("inclinacoes"), "ala estreita igual dos dois lados (cumeeira no centro)")
	var t_ala := float(k.alas[1].get("inclinacao_graus", Telhado.INCLINACAO))
	var por_lado: Dictionary = k.alas[0].get("inclinacoes", {})
	igual(por_lado.size(), 1, "só a ponta da ala grande muda")
	if por_lado.size() == 1:
		perto(float(por_lado.values()[0]), t_ala, 0.01, "ponta da ala grande com a inclinação da ala estreita")
	# o lado de fora (x = 0.5) tem a mesma altura subindo a parede inteira
	var vis := Telhado.visiveis(Telhado.alas_de(k.c.telhados[0]))
	var h1 := Telhado.altura_em(vis, Vector2(0.5, 3.0))
	var h2 := Telhado.altura_em(vis, Vector2(0.5, 9.0))
	perto(h1, h2, 0.02, "mesmo plano do lado da parede reta")
	# e as cumeeiras se encontram
	var alturas := _cumeeiras(k)
	perto(alturas[0], alturas[1], 0.02, "cumeeiras na mesma altura")
	# cumeeira da ala estreita no centro dela (x = 2): ponto mais alto da seção em z = 10
	var melhor := 0.0
	var x_alto := 0.0
	for i in 41:
		var x := 0.1 * i
		var hx := Telhado.altura_em(vis, Vector2(x, 10.0))
		if hx > melhor + 0.001:
			melhor = hx
			x_alto = x
	perto(x_alto, 2.0, 0.11, "cumeeira no centro da ala")
	# sem degrau: subindo pela parede reta, o telhado é um plano só até a cumeeira
	var h3 := Telhado.altura_em(vis, Vector2(1.5, 9.0))
	var h4 := Telhado.altura_em(vis, Vector2(1.5, 3.0))
	perto(h3, h4, 0.02, "plano único também mais para dentro")


func teste_telhado_sem_buraco() -> void:
	# L do mapa do Gustavo que abria um buraco triangular no telhado
	var k := _auto([[-13, -16, -4, -11], [-10, -11, -4, -7]])
	var vis := Telhado.visiveis(Telhado.alas_de(k.c.telhados[0]))
	var buracos := 0
	var x := -12.9
	while x < -4.0:
		var z := -15.9
		while z < -7.0:
			var dentro := z < -11.0 or x > -10.0
			if dentro and is_nan(Telhado.altura_em(vis, Vector2(x, z))):
				buracos += 1
			z += 0.25
		x += 0.25
	igual(buracos, 0, "nenhum ponto descoberto dentro da casa")



## Pedido do Gustavo: o telhado é um andar a mais; o token anda em cima dele.
func teste_token_anda_no_telhado() -> void:
	var k := _auto([[0, 0, 8, 6]])
	var bl := Bloqueios.da_receita(k.dados)
	var g := Grade.de_receita(k.dados)
	var a := Vector2i(1, 1)
	var b := Vector2i(6, 4)
	var ha := bl.telhado_em(g.centro(a))
	var hb := bl.telhado_em(g.centro(b))
	verdade(not is_nan(ha) and ha > 3.0, "telhado tem altura (%s)" % ha)
	verdade(bl.no_telhado(g.centro(a), ha), "quem está nessa altura está no telhado")
	perto(bl.andar_do_token(g.centro(a), ha), 0.0, 0.01, "andar de quem está no telhado: o de baixo")
	# olhando o andar de dentro (casa cortada), o token em cima do telhado não aparece
	var dd: Dictionary = k.dados.duplicate(true)
	dd["tokens_iniciais"] = [{"id": "k1", "casa": [a.x, a.y], "tamanho": 1, "cota_m": ha}]
	var cm := ConstrutorMapa.new()
	cm.estado = EstadoMesa.da_receita(dd)
	arvore.root.add_child(cm)
	cm.montar(dd)
	verdade(cm.token_no_corte("k1"), "casa inteira: token no telhado aparece")
	cm.cortes = {String(k.c.id): 0.0}
	verdade(not cm.token_no_corte("k1"), "vendo o andar de dentro: token no telhado some")
	cm.queue_free()
	var r := Caminho.achar_andares(bl, g, a, ha, b, hb)
	verdade(not r.is_empty(), "anda de um lado ao outro do telhado")
	if not r.is_empty():
		var certo := true
		for i in r.casas.size():
			certo = certo and absf(float(r.cotas[i]) - bl.telhado_em(g.centro(r.casas[i]))) < 0.01
		verdade(certo, "cada passo na altura do telhado")
	# alto demais para pular para o chão, e do chão não se sobe
	verdade(Caminho.achar_andares(bl, g, a, ha, Vector2i(-3, 2), 0.0).is_empty(), "não pula do telhado para o chão")
	verdade(Caminho.achar_andares(bl, g, Vector2i(-3, 2), 0.0, a, ha).is_empty(), "do chão não sobe no telhado alto")
	# puxado baixo (parede de 0,2 m): do chão se passa para o telhado e volta
	var k2 := _casa([[0, 0, 6, 4]], 0.2)
	var r2 := EdicaoTelhado.automatico(k2.dados, k2.cam, {"beiral_m": 0.0})
	k2.h.exec(r2.ops, r2.nome)
	var bl2 := Bloqueios.da_receita(k2.dados)
	var c := Vector2i(0, 2)
	var hc := bl2.telhado_em(g.centro(c))
	verdade(hc < 0.7, "beira do puxado baixa (%s)" % hc)
	var sobe := Caminho.achar_andares(bl2, g, Vector2i(-2, 2), 0.0, c, hc)
	verdade(not sobe.is_empty(), "sobe do chão no telhado baixo")
	verdade(not Caminho.achar_andares(bl2, g, c, hc, Vector2i(-2, 2), 0.0).is_empty(), "desce do telhado baixo")


## Parte 4: telhado à mão. Ala nova num andar do meio, mudar ala, oitão por lado, apagar; tudo desfaz.
func teste_telhado_a_mao() -> void:
	var k := _casa([[0, 0, 8, 6]])
	var rn := EdicaoAndares.novo(k.dados, k.cam)
	k.h.exec(rn.ops, rn.nome)
	var cima: Array = rn.andar
	# ala à mão em cima do térreo (andar do meio): apoia no topo das paredes dele (3 m)
	var r := EdicaoTelhado.nova_ala(k.dados, k.cam, Vector2(0, 0), Vector2(8, 3))
	verdade(not r.ops.is_empty(), "cria a ala")
	k.h.exec(r.ops, r.nome)
	var c: Dictionary = Receita.resolver(k.dados, k.cam.slice(0, 2))
	igual(c.telhados.size(), 1, "um telhado")
	var ala: Dictionary = c.telhados[0].alas[0]
	perto(float(ala.base_m), 3.0, 0.001, "base no topo do térreo")
	# a ala nova em cima do andar de cima
	var r2 := EdicaoTelhado.nova_ala(k.dados, cima, Vector2(0, 0), Vector2(8, 6))
	k.h.exec(r2.ops, r2.nome)
	c = Receita.resolver(k.dados, k.cam.slice(0, 2))
	igual(c.telhados[0].alas.size(), 2, "segunda ala no mesmo telhado")
	perto(float(c.telhados[0].alas[1].base_m), 6.0, 0.001, "base no topo do andar de cima")
	# achar a ala pelo ponto: a mais alta vence
	var em := EdicaoTelhado.ala_em(c, Vector2(4, 1.5))
	igual(String(em.get("ala", "")), String(r2.ala), "no ponto, a ala de cima")
	# mudar a inclinação à mão
	var rm := EdicaoTelhado.mudar_ala_a_mao(k.dados, k.cam, String(r.telhado), String(r.ala), {"inclinacao_graus": 20.0})
	k.h.exec(rm.ops, rm.nome)
	c = Receita.resolver(k.dados, k.cam.slice(0, 2))
	perto(float(c.telhados[0].alas[0].inclinacao_graus), 20.0, 0.001, "inclinação mudou")
	# oitão no lado mais perto de (0, 1.5) (o lado x = 0)
	var P: PackedVector2Array = Telhado._ala(c.telhados[0].alas[0], 1, "").P
	var lado := EdicaoTelhado.lado_perto(P, Vector2(0.05, 1.5), 0.5)
	verdade(lado >= 0, "achou o lado")
	var ro := EdicaoTelhado.alternar_oitao(k.dados, k.cam, String(r.telhado), String(r.ala), lado)
	k.h.exec(ro.ops, ro.nome)
	c = Receita.resolver(k.dados, k.cam.slice(0, 2))
	verdade(lado in c.telhados[0].alas[0].oitoes or float(lado) in c.telhados[0].alas[0].oitoes, "lado virou oitão")
	igual(Telhado.oitoes(Telhado.alas_de(c.telhados[0])).size() >= 1, true, "aparece um oitão")
	# apagar a ala
	var ra := EdicaoTelhado.apagar_ala(k.dados, k.cam, String(r.telhado), String(r.ala))
	k.h.exec(ra.ops, ra.nome)
	c = Receita.resolver(k.dados, k.cam.slice(0, 2))
	igual(c.telhados[0].alas.size(), 1, "sobrou uma ala")
	# desfaz tudo até não ter telhado
	for i in 5:
		k.h.desfazer()
	c = Receita.resolver(k.dados, k.cam.slice(0, 2))
	verdade(c.get("telhados", []).is_empty(), "desfazer tira o telhado à mão")


## Modo Telhado (Y) pelo mouse: arrastar faz a ala em cima do andar ativo, o painel muda, clique no lado
## troca água/oitão, Delete tira, Ctrl+Z volta.
func teste_modo_telhado_pelo_mouse() -> void:
	const ARQ := "user://teste_modo_telhado.json"
	if FileAccess.file_exists(ARQ):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ARQ))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = ARQ
	arvore.root.add_child(cena)
	ed.abrir()
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(5, 0, 4))
	cam.giro = 0.0
	cam.inclinacao = 70.0
	cam.distancia = 24.0
	cam._atualizar(1.0)
	var m := MouseSimulado.new(arvore.root)
	ed.mudar_grade(1.0)
	m.tecla(KEY_R)
	m.arrastar(Vector3(0, 0, 0), Vector3(10, 0, 8))
	m.tecla(KEY_Y)
	igual(ed.modo, "telhado", "tecla Y = telhado")
	var ft: FerramentaTelhado = cena.get_node("Telhado")
	m.arrastar(Vector3(0, 0, 0), Vector3(10, 0, 8))
	var c: Dictionary = Receita.resolver(ed.dados, ed.andar.slice(0, 2))
	igual(c.get("telhados", []).size(), 1, "arrastar fez o telhado")
	if c.get("telhados", []).is_empty():
		cena.queue_free()
		return
	igual(c.telhados[0].alas.size(), 1, "uma ala")
	verdade(not ft.selecionado.is_empty(), "a ala nova fica escolhida")
	# o painel (pela ferramenta) muda a inclinação
	verdade(ft.mudar({"inclinacao_graus": 25.0}), "muda a inclinação")
	c = Receita.resolver(ed.dados, ed.andar.slice(0, 2))
	perto(float(c.telhados[0].alas[0].inclinacao_graus), 25.0, 1e-3, "inclinação 25°")
	# clique perto do lado x = 0, em cima do telhado: vira oitão
	var pecas := Telhado.pecas(c.telhados[0], 4)
	var h := Telhado.altura_em(pecas, Vector2(0.15, 4))
	m.clicar(Vector3(0.15, h, 4))
	c = Receita.resolver(ed.dados, ed.andar.slice(0, 2))
	igual(c.telhados[0].alas[0].get("oitoes", []).size(), 1, "clique no lado: oitão")
	# Delete tira a ala (e o telhado, que só tinha ela); Ctrl+Z põe de volta
	m.tecla(KEY_DELETE)
	c = Receita.resolver(ed.dados, ed.andar.slice(0, 2))
	verdade(c.get("telhados", []).is_empty(), "Delete tira a ala")
	m.tecla(KEY_Z, true)
	c = Receita.resolver(ed.dados, ed.andar.slice(0, 2))
	igual(c.get("telhados", []).size(), 1, "Ctrl+Z põe de volta")
	cena.queue_free()


## Detalhes: água-furtada (sai do lado), lanternim (em cima da cumeeira, saia de vidro), chaminé (barra quem anda).
func teste_agua_furtada_lanternim_e_chamine() -> void:
	var k := _auto([[0, 0, 10, 6]])
	var c: Dictionary = k.c
	var t: Dictionary = c.telhados[0]
	var tid := String(t.id)
	var aid := String(t.alas[0].id)
	var A := Telhado._ala(t.alas[0], 1, "")
	var lado := EdicaoTelhado.lado_perto(A.P, Vector2(5, 0), 0.5)
	verdade(lado >= 0, "lado de baixo (z = 0)")
	var antes := Telhado.altura_em(Telhado.pecas(t, 4), Vector2(5, 0.3))
	var r := EdicaoTelhado.agua_furtada(k.dados, k.cam, tid, aid, lado, 0.5)
	k.h.exec(r.ops, r.nome)
	c = Receita.resolver(k.dados, k.cam.slice(0, 2))
	igual(c.telhados[0].alas.size(), 2, "água-furtada é uma ala nova")
	var vis := Telhado.pecas(c.telhados[0], 4)
	var agora := Telhado.altura_em(vis, Vector2(5, 0.3))
	verdade(agora > antes + 0.5, "na beira, a água-furtada fica acima do telhado (%.2f > %.2f)" % [agora, antes])
	perto(Telhado.altura_em(vis, Vector2(1, 0.3)), antes, 0.01, "fora dela o telhado continua igual")
	verdade(Telhado.oitoes(Telhado.alas_de(c.telhados[0])).size() >= 1, "frente em oitão")
	igual(Telhado.saias(c.telhados[0]).size(), 4, "bochechas (saia) da água-furtada")
	var jan := Telhado.janelas(c.telhados[0])
	igual(jan.size(), 1, "água-furtada com janela na frente")
	if jan.size() == 1:
		perto((jan[0].centro as Vector2).y, 0.0, 0.25, "janela no lado da parede (z = 0)")
		verdade(float(jan[0].y1) > float(jan[0].y0) + 0.5, "janela com altura")
	# lanternim na ala principal
	var topo_antes := Telhado.altura_em(vis, Vector2(5, 3))
	var rl := EdicaoTelhado.lanternim(k.dados, k.cam, tid, aid)
	k.h.exec(rl.ops, rl.nome)
	c = Receita.resolver(k.dados, k.cam.slice(0, 2))
	var topo := Telhado.altura_em(Telhado.pecas(c.telhados[0], 4), Vector2(5, 3))
	verdade(topo > topo_antes + 0.4, "lanternim acima da cumeeira (%.2f > %.2f)" % [topo, topo_antes])
	var saia_vidro := Telhado.saias(c.telhados[0]).filter(func(s): return s.material == "vidro")
	igual(saia_vidro.size(), 4, "saia de vidro do lanternim")
	# o pé da saia fica no telhado de baixo, e o vidro começa numa mureta acima dele
	var vis_l := Telhado.pecas(c.telhados[0], 4)
	for sv: Dictionary in saia_vidro:
		var pe: PackedVector2Array = sv.pe
		var meio_pe: Vector2 = (sv.a as Vector2).lerp(sv.b, pe[1].x * 0.5)
		verdade(float(sv.vidro_de) > pe[0].y + 0.1, "mureta embaixo do vidro")
		verdade(float(sv.vidro_de) < float(sv.y1) - 0.2, "vidro com altura")
		var y_pe := lerpf(pe[0].y, pe[1].y, 0.5)
		var sem_lanternim: Dictionary = c.telhados[0].duplicate(true)
		sem_lanternim.alas = sem_lanternim.alas.filter(func(a): return String(a.id) != String(rl.ala))
		perto(y_pe, Telhado.altura_em(Telhado.pecas(sem_lanternim, 4), meio_pe), 0.02, "pé da saia no telhado de baixo")
	# o beiral do lanternim não esconde o telhado de baixo (sem buraco em volta dele)
	var A_l: Dictionary = c.telhados[0].alas.filter(func(a): return String(a.id) == String(rl.ala))[0]
	var p0 := Vector2(float(A_l.contorno[0][0]), float(A_l.contorno[0][1]))
	var p1 := Vector2(float(A_l.contorno[1][0]), float(A_l.contorno[1][1]))
	var centro_l := Vector2.ZERO
	for q in A_l.contorno:
		centro_l += Vector2(float(q[0]), float(q[1])) / A_l.contorno.size()
	var fora_l := (p0 + p1) * 0.5 + ((p0 + p1) * 0.5 - centro_l).normalized() * 0.12
	var embaixo := 0
	for pc: Dictionary in vis_l:
		if String(pc.get("material", "")) != "" and int(pc.ala) != c.telhados[0].alas.size() - 1 and Geometry2D.is_point_in_polygon(fora_l, pc.poli):
			embaixo += 1
	verdade(embaixo >= 1, "telhado de baixo continua embaixo do beiral do lanternim")
	# chaminé: aparece e barra quem anda no telhado
	var rc := EdicaoTelhado.chamine(k.dados, k.cam, tid, Vector2(2.5, 2.0))
	k.h.exec(rc.ops, rc.nome)
	c = Receita.resolver(k.dados, k.cam.slice(0, 2))
	var chs := Telhado.chamines(c.telhados[0], Telhado.pecas(c.telhados[0], 4))
	igual(chs.size(), 1, "uma chaminé")
	if chs.size() == 1:
		verdade(float(chs[0].y1) > Telhado.altura_em(Telhado.pecas(c.telhados[0], 4), Vector2(2.5, 2.0)) + 0.9, "passa do telhado")
	var bl := Bloqueios.da_receita(k.dados)
	verdade(is_nan(bl.telhado_em(Vector2(2.5, 2.0))), "em cima da chaminé não se anda")
	verdade(not is_nan(bl.telhado_em(Vector2(4.5, 2.0))), "ao lado dela sim")
	igual(EdicaoTelhado.chamine_em(c, Vector2(2.6, 2.1)).get("chamine", ""), String(rc.chamine), "acha a chaminé pelo ponto")
	# furo no telhado: some o pano ali, dá para ver através e não se anda nele; Delete pelo ponto
	var rf := EdicaoTelhado.furo(k.dados, k.cam, tid, Vector2(7.0, 2.0), 1.0)
	k.h.exec(rf.ops, rf.nome)
	c = Receita.resolver(k.dados, k.cam.slice(0, 2))
	verdade(is_nan(Telhado.altura_em(Telhado.pecas(c.telhados[0], 4), Vector2(7.0, 2.0))), "no furo não há telhado")
	verdade(not is_nan(Telhado.altura_em(Telhado.pecas(c.telhados[0], 4), Vector2(8.0, 2.0))), "em volta continua")
	var bl2 := Bloqueios.da_receita(k.dados)
	verdade(is_nan(bl2.telhado_em(Vector2(7.0, 2.0))), "não se pisa no furo")
	igual(EdicaoTelhado.furo_em(c, Vector2(7.1, 2.1)).get("furo", ""), String(rf.furo), "acha o furo pelo ponto")
	# a malha monta com saia, vidro, chaminé, furo e janela
	var m := MalhaEstrutura.construir(c, {}, 8.0, StandardMaterial3D.new())
	var no: Node3D = m.get("no")
	verdade(no != null and not no.find_children("Telhado_*", "Node3D", true, false).is_empty(), "malha do telhado montada")
	verdade(no != null and not no.find_children("JanelaTelhado", "Node3D", true, false).is_empty(), "janela da água-furtada na malha")
	if no:
		no.free()


## Pedido do Gustavo: o telhado é o último andar da casa. Subir (PageUp) no andar mais alto vai para o
## telhado (aparece, modo Telhado); Descer volta e o telhado some de novo.
func teste_subir_para_o_telhado() -> void:
	const ARQ := "user://teste_subir_telhado.json"
	if FileAccess.file_exists(ARQ):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ARQ))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = ARQ
	arvore.root.add_child(cena)
	ed.abrir()
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(5, 0, 4))
	cam._atualizar(1.0)
	var m := MouseSimulado.new(arvore.root)
	ed.mudar_grade(1.0)
	m.tecla(KEY_R)
	m.arrastar(Vector3(0, 0, 0), Vector3(10, 0, 8))
	verdade(ed.telhado_automatico(), "telhado automático")
	ed.ver_tudo = false
	var cm: ConstrutorMapa = cena.get_node("Construtor")
	var tel := func() -> Node3D:
		var lista := cm.find_children("Telhado_*", "Node3D", true, false)
		return lista[0] if not lista.is_empty() else null
	verdade(tel.call() != null and bool((tel.call() as Node3D).get_meta("cortado", false)), "no térreo o telhado não aparece")
	m.tecla(KEY_PAGEUP)
	verdade(ed.vendo_telhado, "PageUp no último andar: telhado")
	igual(ed.modo, "telhado", "passa para o modo Telhado")
	perto(ed.altura_ativa(), 3.0, 1e-3, "altura ativa no topo das paredes")
	verdade(not bool((tel.call() as Node3D).get_meta("cortado", true)), "no telhado ele aparece")
	verdade(not ed.trocar_andar(1), "acima do telhado não há nada")
	m.tecla(KEY_PAGEDOWN)
	verdade(not ed.vendo_telhado, "PageDown volta ao andar")
	perto(ed.altura_ativa(), 0.0, 1e-3, "altura do térreo")
	verdade(bool((tel.call() as Node3D).get_meta("cortado", false)), "o telhado some de novo")
	cena.queue_free()


## Em cima do telhado, a visão passa por cima das paredes baixas, mas um prédio mais alto tapa.
func teste_visao_no_telhado_tapada_por_predio_alto() -> void:
	var k := _auto([[0, 0, 8, 6]])
	var bl := Bloqueios.da_receita(k.dados)
	var o := Vector2(4, 3)
	var h := bl.telhado_em(o)
	bl._altura = Vector2(0, 20)
	bl._poe(Vector2(12, -4), Vector2(12, 10), "parede", "torre", 0.0)
	var P := Visao.poligono(bl, o, 25.0, Bloqueios.VISAO, 0.0, h + 1.6)
	verdade(Geometry2D.is_point_in_polygon(Vector2(-6, 3), P), "vê por cima das paredes da própria casa")
	verdade(Geometry2D.is_point_in_polygon(Vector2(10, 3), P), "vê até a torre")
	verdade(not Geometry2D.is_point_in_polygon(Vector2(16, 3), P), "atrás da torre não vê")


## O pé de cada saia acompanha o telhado de baixo também entre as amostras (encontro de duas alas).
func _pe_colado(t: Dictionary, msg: String) -> void:
	var alas := Telhado.alas_de(t)
	var pior := 0.0
	for sv: Dictionary in Telhado.saias(t):
		var pe: PackedVector2Array = sv.pe
		var A: Telhado.Ala = null
		for B: Telhado.Ala in alas:
			if B.P.has(sv.a) and B.P.has(sv.b):
				A = B
		if A == null:
			continue
		for k in pe.size() - 1:
			for f in [0.25, 0.5, 0.75]:
				var tt: float = lerpf(pe[k].x, pe[k + 1].x, f)
				var h := Telhado._altura_das_outras(alas, A, (sv.a as Vector2).lerp(sv.b, tt))
				if is_nan(h):
					continue
				h = clampf(h, float(sv.y0), float(sv.y1))
				pior = maxf(pior, absf(lerpf(pe[k].y, pe[k + 1].y, f) - h))
	perto(pior, 0.0, 0.01, msg)


func teste_lanternim_no_encontro_de_duas_alas() -> void:
	# o L do mapa do Gustavo: duas alas de quatro águas que se cruzam; o lanternim pega o encontro
	var k := _auto([[-10.1, -16.1, -3.9, -6.9], [-13.1, -16.1, -10.1, -10.9]])
	var c: Dictionary = k.c
	var tid := String(c.telhados[0].id)
	for a in c.telhados[0].alas:
		var rl := EdicaoTelhado.lanternim(k.dados, k.cam, tid, String(a.id))
		k.h.exec(rl.ops, rl.nome)
		var t: Dictionary = Receita.resolver(k.dados, k.cam.slice(0, 2)).telhados[0]
		_pe_colado(t, "lanternim em %s: pé da saia colado no telhado" % a.id)
		k.h.desfazer()


## Prévia do detalhe armado e arrastar chaminé, furo e água-furtada para outro lugar (com desfazer).
func teste_previa_e_mover_detalhes_pelo_mouse() -> void:
	const ARQ := "user://teste_mover_detalhes.json"
	if FileAccess.file_exists(ARQ):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ARQ))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = ARQ
	arvore.root.add_child(cena)
	ed.abrir()
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(6, 3, 4))
	cam.giro = 0.0
	cam.inclinacao = 70.0
	cam.distancia = 22.0
	cam._atualizar(1.0)
	var m := MouseSimulado.new(arvore.root)
	ed.mudar_grade(1.0)
	m.tecla(KEY_R)
	m.arrastar(Vector3(0, 0, 0), Vector3(12, 0, 8))
	ed.aplicar(EdicaoTelhado.automatico(ed.dados, ed.andar))
	m.tecla(KEY_Y)
	var ft: FerramentaTelhado = cena.get_node("Telhado")
	var tel := func() -> Dictionary: return Receita.resolver(ed.dados, ed.andar.slice(0, 2)).telhados[0]
	var alt := func(p: Vector2) -> float: return Telhado.altura_em(Telhado.pecas(tel.call(), 4), p)
	# chaminé: armada, a prévia aparece onde o mouse está; o clique põe
	ft.armado = "chamine"
	m.mover(Vector3(3, alt.call(Vector2(3, 2)), 2))
	verdade(ft._tem_linha, "prévia da chaminé no mouse")
	m.clicar(Vector3(3, alt.call(Vector2(3, 2)), 2))
	igual(tel.call().get("chamines", []).size(), 1, "chaminé posta")
	# arrastar a chaminé para x = 8
	var y_ch: float = alt.call(Vector2(3, 2))
	m.botao(Vector3(3, y_ch, 2), true)
	m.mover(Vector3(8, y_ch, 2))
	verdade(not ft._movendo.is_empty(), "arrastando a chaminé")
	m.botao(Vector3(8, y_ch, 2), false)
	var ch: Dictionary = tel.call().chamines[0]
	perto(float(ch.p[0]), 8.0, 0.05, "chaminé foi para x = 8")
	perto(float(ch.p[1]), 2.0, 0.05)
	m.tecla(KEY_Z, true)
	perto(float(tel.call().chamines[0].p[0]), 3.0, 0.05, "Ctrl+Z volta a chaminé")
	# furo: arrastar
	ed.aplicar(EdicaoTelhado.furo(ed.dados, ed.andar, String(tel.call().id), Vector2(9, 6), 1.0))
	var y_f: float = alt.call(Vector2(9.6, 6))
	m.botao(Vector3(9, y_f, 6), true)
	m.mover(Vector3(7, y_f, 6))
	m.botao(Vector3(7, y_f, 6), false)
	var F: PackedVector2Array = Telhado.furos_de(tel.call())[0]
	perto(Vetor2D.caixa(F).get_center().x, 7.0, 0.1, "furo arrastado")
	# água-furtada: corre só ao longo da parede (z não muda)
	var c0: Dictionary = tel.call()
	var A := Telhado._ala(c0.alas[0], 1, "")
	var lado := EdicaoTelhado.lado_perto(A.P, Vector2(4, 8), 0.5)
	ed.aplicar(EdicaoTelhado.agua_furtada(ed.dados, ed.andar, String(c0.id), String(c0.alas[0].id), lado, 0.3))
	var af: Dictionary = tel.call().alas[-1]
	var cont0: Array = af.contorno.duplicate(true)
	var meio0 := Vector2.ZERO
	for q in cont0:
		meio0 += Vector2(float(q[0]), float(q[1])) / cont0.size()
	var y_af: float = alt.call(meio0)
	m.botao(Vector3(meio0.x, y_af, meio0.y), true)
	m.mover(Vector3(meio0.x + 3, y_af, meio0.y - 1.5))
	verdade(ft._movendo.get("tipo", "") == "ala", "arrastando a água-furtada")
	m.botao(Vector3(meio0.x + 3, y_af, meio0.y - 1.5), false)
	var cont1: Array = tel.call().alas[-1].contorno
	var meio1 := Vector2.ZERO
	for q in cont1:
		meio1 += Vector2(float(q[0]), float(q[1])) / cont1.size()
	perto(meio1.x - meio0.x, 3.0, 0.1, "andou 3 m ao longo da parede")
	perto(meio1.y - meio0.y, 0.0, 1e-3, "não saiu da parede")
	cena.queue_free()
