extends TesteBase
## Etapa 5, parte 2: escadas (reta, em L, caracol, de mão), buraco no piso de cima e caminho entre andares.

const Sobrado := preload("res://testes/apoio/sobrado.gd")


func _cima_vazio() -> Dictionary:
	var dados := Receita.nova("X", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(8, 6))
	h.exec(r.ops, r.nome)
	var rn := EdicaoAndares.novo(dados, r.andar)
	h.exec(rn.ops, rn.nome)
	return {"dados": dados, "h": h, "terreo": r.andar, "cima": rn.andar}


func teste_forma_dos_degraus() -> void:
	var reta := {"tipo": "linha", "pontos": [[0, 0], [4.5, 0]], "largura_m": 1.0}
	var d := EdicaoEscadas.degraus(reta, 3.0)
	igual(d.size(), 17, "3 m em degraus de até 18 cm = 17")
	perto(float(d[-1].y1), 3.0, 1e-6, "o último chega no andar de cima")
	perto(float(d[0].y1), 3.0 / 17.0, 1e-6, "degraus iguais")
	var area := 0.0
	for P in EdicaoEscadas.contorno(reta):
		area += absf(Vetor2D.area(P))
	perto(area, 4.5, 1e-3, "contorno = largura x comprimento")
	# em L: 2 lances e um patamar no canto, subindo sempre
	var ele := {"tipo": "linha", "pontos": [[0, 0], [3, 0], [3, 3]], "largura_m": 1.0}
	var dl := EdicaoEscadas.degraus(ele, 3.0)
	var patamares := dl.filter(func(x): return x.has("poligono"))
	igual(patamares.size(), 1, "um patamar")
	igual(dl.size() - patamares.size(), 17, "17 degraus no total")
	var sobe := true
	var ultimo := 0.0
	for x in dl:
		sobe = sobe and float(x.y1) >= ultimo - 1e-6
		ultimo = float(x.y1)
	verdade(sobe, "nunca desce")
	# caracol: 17 fatias em volta do centro; de mão: degraus mais altos
	var car := {"tipo": "caracol", "centro": [5, 5], "raio_m": 1.0, "inicio_graus": 0, "giro_graus": 360}
	igual(EdicaoEscadas.degraus(car, 3.0).size(), 17, "caracol com 17 degraus")
	var mao := {"tipo": "linha", "pontos": [[0, 0], [1, 0]], "largura_m": 0.5, "mao": true}
	igual(EdicaoEscadas.degraus(mao, 3.0).size(), 10, "de mão: 30 cm por degrau")


func teste_por_e_apagar_escada() -> void:
	var s := _cima_vazio()
	var r := EdicaoEscadas.por_linha(s.dados, s.terreo, [Vector2(1, 5), Vector2(1, 1)])
	verdade(not r.ops.is_empty(), "escada posta no térreo")
	s.h.exec(r.ops, r.nome)
	var A: Dictionary = Receita.resolver(s.dados, s.terreo)
	igual(A.escadas.size(), 1)
	igual(EdicaoEscadas.destino(s.dados, s.terreo, A.escadas[0]), Receita.resolver(s.dados, s.cima), "chega no andar de cima")
	verdade(EdicaoEscadas.por_linha(s.dados, s.cima, [Vector2(1, 5), Vector2(1, 1)]).ops.is_empty(), "no último andar não dá (não há para onde subir)")
	igual(EdicaoEscadas.escada_em(A, Vector2(1, 3)).get("id", ""), A.escadas[0].id, "achar a escada pelo ponto")
	s.h.exec(EdicaoEscadas.apagar(s.dados, s.terreo, String(A.escadas[0].id)).ops, "x")
	igual(Receita.resolver(s.dados, s.terreo).escadas.size(), 0, "apagada")
	s.h.desfazer()
	igual(Receita.resolver(s.dados, s.terreo).escadas.size(), 1, "desfazer traz")
	igual(Receita.validar(s.dados).erros.size(), 0)


func teste_buraco_no_piso_e_degraus_na_malha() -> void:
	var s: Dictionary = Sobrado.montar()
	var c: Dictionary = s.dados.construcoes[0]
	var com := MalhaEstrutura.construir(c, {}, 8.0)
	var sem_c: Dictionary = c.duplicate(true)
	for a in sem_c.andares:
		a.escadas = []
	var sem := MalhaEstrutura.construir(sem_c, {}, 8.0)
	var nome := "Andar_%s" % s.cima[3]
	var dif := _area_piso((sem.no as Node3D).get_node(nome)) - _area_piso((com.no as Node3D).get_node(nome))
	var buraco := absf(Vetor2D.area(EdicaoEscadas.contorno(Receita.resolver(s.dados, s.terreo + ["escadas", s.caracol]))[0]))
	perto(dif, buraco, 0.02, "o piso de cima perde o buraco do caracol (a reta cai no vazio do salão)")
	var terreo: Node3D = (com.no as Node3D).get_node("Andar_%s" % s.terreo[3])
	var alto := -INF
	for mi in terreo.find_children("Paredes*", "MeshInstance3D", true, false):
		alto = maxf(alto, ((mi as MeshInstance3D).mesh.get_aabb()).end.y)
	perto(alto, 3.0, 1e-3, "os degraus chegam a 3 m")
	(com.no as Node3D).free()
	(sem.no as Node3D).free()


func teste_piso_e_ligacoes_nos_bloqueios() -> void:
	var s: Dictionary = Sobrado.montar()
	var b := Bloqueios.da_receita(s.dados)
	igual(b.ligacoes.size(), 2, "duas escadas = duas ligações")
	igual(b.niveis(), [0.0, 3.0], "dois níveis")
	verdade(b.tem_piso(Vector2(50, 50), 0.0), "chão: anda em qualquer lugar")
	verdade(b.tem_piso(Vector2(8, 2), 3.0), "quarto de cima tem piso")
	verdade(not b.tem_piso(Vector2(3, 5.5), 3.0), "vazio do salão: sem piso")
	verdade(not b.tem_piso(Vector2(9, 6.9), 3.0), "buraco do caracol: sem piso")
	verdade(not b.tem_piso(Vector2(20, 2), 3.0), "fora da casa, no alto: sem piso")
	verdade(b.tem_piso(Vector2(11, 2), 3.0), "varanda tem piso")
	# lateral da escada barra embaixo; o pé fica aberto
	verdade(b.cruza(Vector2(1.6, 5), Vector2(0.4, 5), Bloqueios.MOV, 0.0), "não entra pela lateral da escada")
	verdade(not b.cruza(Vector2(0.65, 7.9), Vector2(0.65, 7.0), Bloqueios.MOV, 0.0), "entra pelo pé")


## Quantas vezes o caminho troca de andar (os degraus no meio não contam).
func _trocas_de_andar(b: Bloqueios, r: Dictionary) -> int:
	var niveis := b.niveis()
	var ultimo := NAN
	var n := 0
	for c in r.cotas:
		if not niveis.any(func(x): return absf(float(x) - float(c)) < 0.01):
			continue
		if not is_nan(ultimo) and absf(float(c) - ultimo) > 0.01:
			n += 1
		ultimo = float(c)
	return n


func teste_escada_degrau_por_degrau() -> void:
	var s: Dictionary = Sobrado.montar()
	var b := Bloqueios.da_receita(s.dados)
	var g := Grade.de_receita(s.dados)
	var r := Caminho.achar_andares(b, g, Vector2i(3, 6), 0.0, Vector2i(3, 1), 3.0)
	verdade(not r.is_empty(), "há caminho")
	if r.is_empty():
		return
	# na escada: cada passo vai para uma casa vizinha e a altura sobe aos poucos (nunca um pulo de andar)
	var no_meio := 0
	var ok_viz := true
	var ok_sobe := true
	for i in range(1, r.casas.size()):
		var d: Vector2i = r.casas[i] - r.casas[i - 1]
		ok_viz = ok_viz and maxi(absi(d.x), absi(d.y)) <= 1
		var dc := float(r.cotas[i]) - float(r.cotas[i - 1])
		ok_sobe = ok_sobe and dc > -0.01 and dc < 1.5
		if float(r.cotas[i]) > 0.01 and float(r.cotas[i]) < 2.99:
			no_meio += 1
	verdade(ok_viz, "cada passo é uma casa vizinha")
	verdade(ok_sobe, "a altura sobe degrau por degrau")
	verdade(no_meio >= 2, "passa por casas no meio da escada (%d)" % no_meio)
	# parar num degrau no meio e continuar dali
	var meio := -1
	for i in r.cotas.size():
		if float(r.cotas[i]) > 0.5 and float(r.cotas[i]) < 2.5:
			meio = i
			break
	verdade(meio > 0, "achou um degrau no meio")
	if meio <= 0:
		return
	var r1 := Caminho.achar_andares(b, g, Vector2i(3, 6), 0.0, r.casas[meio], float(r.cotas[meio]))
	verdade(not r1.is_empty(), "pode parar num degrau")
	if not r1.is_empty():
		perto(float(r1.cotas[-1]), float(r.cotas[meio]), 1e-6, "fica na altura do degrau")
		igual(r1.casas[-1], r.casas[meio], "na casa do degrau")
	var r2 := Caminho.achar_andares(b, g, r.casas[meio], float(r.cotas[meio]), Vector2i(3, 1), 3.0)
	verdade(not r2.is_empty(), "do degrau continua até em cima")
	var r3 := Caminho.achar_andares(b, g, r.casas[meio], float(r.cotas[meio]), Vector2i(3, 6), 0.0)
	verdade(not r3.is_empty(), "do degrau volta para baixo")
	# do degrau não se sai pelo lado da escada
	var lado := Caminho.achar_andares(b, g, r.casas[meio], float(r.cotas[meio]), r.casas[meio] + Vector2i(2, 0), float(r.cotas[meio]))
	verdade(lado.is_empty(), "não para no ar ao lado da escada")
	# clicar no chão embaixo da escada: não entra por baixo, vai ao degrau que fica em cima da casa
	var baixo := Caminho.achar_andares(b, g, Vector2i(3, 6), 0.0, r.casas[meio], 0.0)
	verdade(not baixo.is_empty(), "chão embaixo da escada leva ao degrau")
	if not baixo.is_empty():
		verdade(float(baixo.cotas[-1]) > 0.3, "termina num degrau, não no chão (%s)" % baixo.cotas[-1])
		var por_baixo := false
		for i in baixo.casas.size():
			por_baixo = por_baixo or (float(baixo.cotas[i]) < 0.01 and b.na_escada(g.centro(baixo.casas[i]), 0.0))
		verdade(not por_baixo, "nenhum passo no chão debaixo da escada")
	# de cima, clicar no buraco da escada: desce até o degrau dali
	var buraco := Vector2i(-1, -1)
	for i in r.casas.size():
		if float(r.cotas[i]) > 2.0 and float(r.cotas[i]) < 2.99 and b.na_escada(g.centro(r.casas[i]), 3.0, true):
			buraco = r.casas[i]
	verdade(buraco != Vector2i(-1, -1), "há casa da escada no buraco de cima")
	if buraco != Vector2i(-1, -1):
		var desce := Caminho.achar_andares(b, g, Vector2i(3, 1), 3.0, buraco, 3.0)
		verdade(not desce.is_empty(), "de cima, clicar no buraco desce para o degrau")
		if not desce.is_empty():
			verdade(float(desce.cotas[-1]) < 2.99 and float(desce.cotas[-1]) > 0.5, "para no degrau (%s)" % desce.cotas[-1])
	perto(b.andar_de(float(r.cotas[meio])), 0.0 if float(r.cotas[meio]) <= 1.5 else 3.0, 1e-6, "conta como o andar mais perto")


func teste_caminho_sobe_e_desce_escadas() -> void:
	var s: Dictionary = Sobrado.montar()
	var b := Bloqueios.da_receita(s.dados)
	var g := Grade.de_receita(s.dados)
	# do salão (térreo) ao mezanino: sobe a escada reta
	var r := Caminho.achar_andares(b, g, Vector2i(3, 6), 0.0, Vector2i(3, 1), 3.0)
	verdade(not r.is_empty(), "há caminho do salão ao mezanino")
	if r.is_empty():
		return
	perto(float(r.cotas[0]), 0.0, 1e-6)
	perto(float(r.cotas[-1]), 3.0, 1e-6, "chega no andar de cima")
	igual(_trocas_de_andar(b, r), 1, "uma escada")
	# todo passo no mesmo andar tem piso e não cruza parede
	var ok := true
	for i in range(1, r.casas.size()):
		if absf(float(r.cotas[i]) - float(r.cotas[i - 1])) > 0.01:
			continue
		ok = ok and Caminho.pode_passo(b, g, r.casas[i - 1], r.casas[i], 1, float(r.cotas[i])) and b.tem_piso(g.centro(r.casas[i]), float(r.cotas[i]))
	verdade(ok, "passos válidos")
	verdade(Caminho.casas_andares(g, r) >= r.casas.size() - 1, "custo conta a escada")
	# do mezanino ao quarto de cima: parede cheia no meio; desce a reta, passa a porta, sobe o caracol
	verdade(Caminho.achar_andares(b, g, Vector2i(3, 1), 3.0, Vector2i(8, 2), 3.0).is_empty(), "com as portas fechadas não dá")
	var abertas := {}
	for a in s.dados.construcoes[0].andares:
		for ab in a.aberturas:
			abertas[String(ab.id)] = true
	b = Bloqueios.da_receita(s.dados, abertas)
	var r2 := Caminho.achar_andares(b, g, Vector2i(3, 1), 3.0, Vector2i(8, 2), 3.0)
	verdade(not r2.is_empty(), "há caminho do mezanino ao quarto (por baixo)")
	if not r2.is_empty():
		igual(_trocas_de_andar(b, r2), 2, "desce uma escada e sobe a outra")
	# no vazio não se para; fora da casa no alto também não
	verdade(Caminho.achar_andares(b, g, Vector2i(3, 6), 0.0, Vector2i(3, 5), 3.0).is_empty(), "não para no ar (vazio)")


func teste_token_sobe_pelo_modo_jogar() -> void:
	var s: Dictionary = Sobrado.montar()
	var arq := "user://teste_escadas.json"
	Receita.gravar(arq, s.dados)
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = arq
	arvore.root.add_child(cena)
	ed.abrir()
	var fj: FerramentaJogo = cena.get_node("Jogo")
	var cm: ConstrutorMapa = cena.get_node("Construtor")
	ed.trocar_andar(-1)
	ed.trocar_modo("jogar")
	var id := fj.por_token(Vector2i(3, 6))
	verdade(id != "", "token no salão")
	perto(float(ed.estado.tokens[id].cota), 0.0, 1e-6, "no térreo")
	verdade(not ed.bloqueios().vazios_em(3.0).is_empty(), "vão do mezanino conhecido (sem piso: a grade no chão não passa ali)")
	# prévia: cópia transparente do token no fim do caminho, na altura de lá (andar de cima)
	var prev := Caminho.achar_andares(ed.bloqueios(), ed.grade, Vector2i(3, 6), 0.0, Vector2i(3, 1), 3.0)
	fj.caminho.assign(prev.casas)
	fj.cotas.assign(prev.cotas)
	fj._refazer_previa()
	verdade(fj.fantasma != null and fj.fantasma.visible, "cópia transparente do token no destino")
	if fj.fantasma:
		perto(fj.fantasma.global_position.y, 3.0, 0.01, "na altura do andar de cima")
	fj.caminho = []
	fj.cotas = []
	fj._refazer_previa()
	verdade(fj.fantasma == null or not fj.fantasma.visible, "sem caminho: some")
	verdade(fj.andar_ate(Vector2i(3, 1), 3.0), "anda até o mezanino")
	perto(float(ed.estado.tokens[id].cota), 3.0, 1e-6, "subiu")
	perto(ed.altura_ativa(), 3.0, 1e-6, "a vista foi para o andar de cima junto")
	verdade(cm.token_no(id).visible, "token aparece no andar de cima")
	verdade(fj.andar_ate(Vector2i(3, 6), 0.0), "e desce de volta")
	perto(ed.altura_ativa(), 0.0, 1e-6, "vista desce junto")
	# parado num degrau no meio: aparece vendo o térreo e vendo o andar de cima, e dá para escolher
	var bl := ed.bloqueios()
	var rr := Caminho.achar_andares(bl, ed.grade, Vector2i(3, 6), 0.0, Vector2i(3, 1), 3.0)
	var meio := -1
	for i in rr.cotas.size():
		if float(rr.cotas[i]) > 1.6 and float(rr.cotas[i]) < 2.9:
			meio = i
	if meio > 0:
		verdade(fj.andar_ate(rr.casas[meio], float(rr.cotas[meio])), "para num degrau alto")
		perto(ed.altura_ativa(), 0.0, 1e-6, "parado no meio da escada: a vista fica no andar de baixo")
		# PageUp/PageDown no Jogar não soltam o token; a vista fica no andar escolhido
		verdade(ed.trocar_andar(1), "PageUp com token escolhido")
		igual(fj.escolhido, id, "token continua escolhido depois do PageUp")
		perto(ed.altura_ativa(), 3.0, 1e-6, "vê o andar de cima")
		igual(cm.andares_visiveis().size(), 2, "andar de cima aparece (corte segue a vista escolhida)")
		verdade(ed.trocar_andar(-1), "PageDown")
		igual(fj.escolhido, id, "continua escolhido depois do PageDown")
		ed.ver_como_token("")
		cm.cortes = {}
		cm.corte_m = 0.0
		verdade(cm.token_no_corte(id), "no degrau: aparece para quem olha o térreo")
		cm.corte_m = 3.0
		verdade(cm.token_no_corte(id), "e para quem olha o andar de cima")
		cm.corte_m = INF
		igual(ed.estado.token_na_casa(ed.grade, rr.casas[meio], float(rr.cotas[meio])), id, "achado no degrau (para escolher)")
		verdade(fj.andar_ate(Vector2i(3, 6), 0.0), "desce do degrau")
		ed.ver_como_token(id)
	# dentro de casa no térreo: o andar de cima sai da tela, mas continua fazendo sombra do sol
	igual(cm.andares_visiveis().size(), 1, "dentro de casa: só o térreo aparece")
	var cima: Node3D = cm.find_child("Andar_%s" % s.cima[3], true, false)
	var so_sombra := 0
	for g in cima.find_children("*", "GeometryInstance3D", true, false):
		if (g as GeometryInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			so_sombra += 1
	verdade(so_sombra > 0, "andar de cima cortado ainda faz sombra (%d malhas só de sombra)" % so_sombra)
	# saiu de casa pela porta da frente: a casa aparece inteira
	ed.estado.abrir_porta("b1", true)
	ed._bloqueios = null
	verdade(fj.andar_ate(Vector2i(3, -2), 0.0), "sai pela porta da frente")
	igual(cm.andares_visiveis().size(), 2, "de fora: todos os andares aparecem")
	verdade(fj.andar_ate(Vector2i(3, 6), 0.0), "volta para dentro")
	igual(cm.andares_visiveis().size(), 1, "dentro de novo: corte volta")
	# mestre no Jogar (sem token seguido): o corte segue o mouse; fora da casa ela aparece inteira
	ed.ver_como_token("")
	ed.mouse_no_chao(Vector2(-50, -50))
	igual(cm.andares_visiveis().size(), 2, "mestre com o mouse fora: casa inteira")
	ed.mouse_no_chao(ed.grade.centro(Vector2i(3, 6)))
	igual(cm.andares_visiveis().size(), 1, "mouse dentro: só o andar que se vê")
	ed.ver_como_token(id)
	# escada pelo modo H: reta com dois cliques do painel (pedido direto)
	ed.trocar_modo("escada")
	var fa: FerramentaAndar = cena.get_node("Andar")
	fa._pontos = [Vector2(4.5, 7.5), Vector2(4.5, 4)]
	fa._terminar_escada()
	igual(Receita.resolver(ed.dados, ed.andar).escadas.size(), 3, "terceira escada posta pelo editor")
	cena.queue_free()


func _area_piso(no: Node) -> float:
	var area := 0.0
	for mi in no.find_children("Piso*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh
		for si in m.get_surface_count():
			var arr := m.surface_get_arrays(si)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in range(0, v.size(), 3):
				if n[i].y > 0.9 and absf(v[i].y) < 1e-4:
					area += (v[i + 1] - v[i]).cross(v[i + 2] - v[i]).length() * 0.5
	return area


func teste_visao_3d_entre_andares() -> void:
	var s: Dictionary = Sobrado.montar()
	var b := Bloqueios.da_receita(s.dados)
	# da varanda (andar de cima) vê quem está longe no chão, por cima do guarda-corpo
	verdade(Visao.ve_entre(b, Vector2(11, 2), 3.0, Vector2(20, 2), 0.0), "varanda vê o chão lá fora")
	# do chão lá fora não se vê dentro do quarto de cima (parede e porta fechada)
	verdade(not Visao.ve_entre(b, Vector2(20, 2), 0.0, Vector2(8, 2), 3.0), "não vê dentro do quarto fechado")
	# do mezanino, junto do guarda-corpo, vê o salão lá embaixo pelo vazio
	verdade(Visao.ve_entre(b, Vector2(3, 2.8), 3.0, Vector2(3, 6), 0.0), "mezanino vê o salão pelo vazio")
	# do quarto de cima não se vê o cômodo de baixo: a laje está no meio
	verdade(not Visao.ve_entre(b, Vector2(8, 2), 3.0, Vector2(8, 6), 0.0), "laje barra a visão")
	# janela deixa ver (vidro); a parede embaixo dela não
	verdade(Visao.ve_entre(b, Vector2(1, 5.5), 0.0, Vector2(-6, 5.5), 0.0), "pela janela do salão se vê lá fora")
	verdade(not Visao.ve_entre(b, Vector2(1, 5.5), 0.0, Vector2(-6, 5.5), 0.0, 0.5), "agachado, abaixo do peitoril, não")
	# as perguntas 2D por andar continuam iguais (o pedaço de parede embaixo da janela não fecha a janela)
	verdade(not b.cruza(Vector2(1, 5.5), Vector2(-1, 5.5), Bloqueios.VISAO, 0.0), "2D: janela deixa ver")
	verdade(b.cruza(Vector2(1, 5.5), Vector2(-1, 5.5), Bloqueios.MOV, 0.0), "2D: janela barra o movimento")


## Pedido do Gustavo: escada desenhada até bater na parede do fundo; o token tem que subir e andar em cima.
func teste_escada_que_bate_na_parede_sai_de_lado() -> void:
	var dados := Receita.nova("T", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(8, 6))
	h.exec(r.ops, r.nome)
	var terreo: Array = r.andar
	var rn := EdicaoAndares.novo(dados, terreo)
	h.exec(rn.ops, rn.nome)
	# junto da parede da esquerda, do meio da sala até a parede do fundo
	var re := EdicaoEscadas.por_linha(dados, terreo, [Vector2(0.6, 0.8), Vector2(0.6, 5.85)])
	h.exec(re.ops, re.nome)
	var b := Bloqueios.da_receita(dados)
	var g := Grade.de_receita(dados)
	var lg: Dictionary = b.ligacoes[0]
	var topo := Caminho.saida_da_escada(b, g, lg, true)
	verdade(b.tem_piso(g.centro(topo), 3.0), "a saída de cima tem piso (não fica fora da casa)")
	verdade(not b.cruza_sem(lg.dentro_topo, g.centro(topo), String(lg.id), Bloqueios.MOV, 3.0), "sem parede entre a escada e a saída")
	var sobe := Caminho.achar_andares(b, g, Vector2i(5, 3), 0.0, Vector2i(5, 3), 3.0)
	verdade(not sobe.is_empty(), "sobe do térreo ao andar de cima")
	var anda := Caminho.achar_andares(b, g, topo, 3.0, Vector2i(6, 1), 3.0)
	verdade(not anda.is_empty(), "anda no andar de cima depois de subir")
	var desce := Caminho.achar_andares(b, g, Vector2i(6, 1), 3.0, Vector2i(6, 1), 0.0)
	verdade(not desce.is_empty(), "e desce de volta")


func _em_algum(polis: Array, p: Vector2) -> bool:
	for P in polis:
		if Geometry2D.is_point_in_polygon(p, P):
			return true
	return false


## Pedido do Gustavo: do andar de cima se vê o de baixo pelo vão (escada, mezanino), sem apagar tudo.
func teste_nevoa_entre_andares_pelo_vao() -> void:
	var s: Dictionary = Sobrado.montar()
	var b := Bloqueios.da_receita(s.dados)
	# no mezanino, olhando para o vazio: vê o salão embaixo, não o que está debaixo do próprio piso
	var o := Vector2(3, 2.5)
	var vis := Visao.poligono(b, o, 24.0, Bloqueios.VISAO, 3.0)
	var r := Visao.entre_andares(b, o, 3.0, 24.0, vis, [0.0])
	var baixo: Array = r.get(0.0, [])
	verdade(_em_algum(baixo, Vector2(3, 6)), "do mezanino vê o salão pelo vazio")
	verdade(not _em_algum(baixo, Vector2(3, 1)), "não vê debaixo do próprio piso")
	verdade(not _em_algum(baixo, Vector2(8, 6)), "não vê o cômodo fechado de baixo")
	# do salão, olhando para cima pelo vazio: vê o ar do vazio, não o quarto fechado de cima
	var o2 := Vector2(3, 6)
	var vis2 := Visao.poligono(b, o2, 24.0, Bloqueios.VISAO, 0.0)
	var cima: Array = Visao.entre_andares(b, o2, 0.0, 24.0, vis2, [3.0]).get(3.0, [])
	verdade(_em_algum(cima, Vector2(3, 4)), "do salão vê o vazio de cima")
	verdade(not _em_algum(cima, Vector2(8, 2)), "não vê o quarto fechado de cima")
	# no chão (andar mais baixo) não há nada embaixo
	verdade(Visao.entre_andares(b, o2, 0.0, 24.0, vis2, [-3.0]).get(-3.0, []).is_empty(), "chão não tem vão")


## Pedido do Gustavo (18/12): casas em alturas diferentes. No Jogar cada casa tem o seu andar à vista (como
## no BG3): o mouse numa casa mais baixa mostra o térreo DELA; PageUp/PageDown sobe e desce só nela.
func teste_andar_visto_por_casa() -> void:
	var s: Dictionary = Sobrado.montar()
	var arq := "user://teste_andar_por_casa.json"
	Receita.gravar(arq, s.dados)
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	var cm: ConstrutorMapa = cena.get_node("Construtor")
	ed.arquivo = arq
	arvore.root.add_child(cena)
	ed.abrir()
	await arvore.process_frame
	var alta := String(ed.dados.construcoes[0].id)
	var base := Construcoes.base(ed.dados.construcoes[0])
	verdade(ed.aplicar(Grupos.duplicar(ed.dados, [alta], Vector3(40, -1.4, 0))), "cópia 40 m ao lado, 1,4 m mais baixa")
	var baixa := String(ed.dados.construcoes.back().id)
	var y := base - 1.4
	ed.trocar_modo("jogar")
	ed.mouse_na_casa(baixa)
	perto(float(cm.cortes.get(baixa, NAN)), y, 1e-3, "mouse na casa baixa: o térreo dela")
	verdade(not cm.cortes.has(alta), "a outra fica inteira")
	verdade(ed.trocar_andar(1), "PageUp na casa do mouse")
	perto(float(cm.cortes.get(baixa, NAN)), y + 3.0, 1e-3, "andar de cima da casa baixa")
	verdade(ed.andar_visto_texto().contains("andar 2 de 2"), "rodapé: %s" % ed.andar_visto_texto())
	ed.trocar_andar(1)
	verdade(not cm.cortes.has(baixa), "acima do último: casa inteira")
	ed.mouse_na_casa(alta)
	perto(float(cm.cortes.get(alta, NAN)), base, 1e-3, "mouse na outra: o térreo dela (não o andar visto da baixa)")
	ed.mouse_na_casa(baixa)
	verdade(not cm.cortes.has(baixa), "a casa baixa lembra a escolha (inteira)")
	ed.trocar_andar(-1)
	ed.trocar_andar(-1)
	perto(float(cm.cortes.get(baixa, NAN)), y, 1e-3, "PageDown volta ao térreo dela")
	cena.queue_free()
