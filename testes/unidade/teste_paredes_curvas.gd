extends TesteBase
## Etapa 6.2: parede curva no jogo (cômodo, caminho, visão, porta na curva, malha).


## Sala 4 x 4 com a parede de baixo (y = 0) curvada para fora até y = -1. Devolve {dados, h, andar, trecho}.
func _sala_curva() -> Dictionary:
	var dados := Receita.nova("Curva", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(4, 4))
	h.exec(r.ops, r.nome)
	var cam: Array = r.andar
	var A: Dictionary = Receita.resolver(dados, cam)
	var nos := Planta.pontos(A)
	var tid := ""
	var f := 0.0
	for t in A.trechos:
		var a: Vector2 = nos[String(t.de)]
		var b: Vector2 = nos[String(t.para)]
		if absf(a.y) < 1e-4 and absf(b.y) < 1e-4:
			tid = String(t.id)
			f = Arco.flecha_pela_alca(a, b, Vector2(2, -1))
	var rc := EdicaoParedes.mudar_trecho(dados, cam, tid, {"curva_m": f})
	h.exec(rc.ops, rc.nome)
	return {"dados": dados, "h": h, "andar": cam, "trecho": tid}


func teste_comodo_segue_a_curva() -> void:
	var s := _sala_curva()
	var A: Dictionary = Receita.resolver(s.dados, s.andar)
	var pl := Planta.do_andar(A)
	igual(pl.comodos.size(), 1, "um cômodo")
	if pl.comodos.size() != 1:
		return
	# 16 m² do quadrado + segmento de círculo (corda 4, flecha 1: R = 2,5)
	var th := atan2(2.0, 1.5)
	var seg := 2.5 * 2.5 * (2.0 * th - sin(2.0 * th)) * 0.5
	perto(float(pl.comodos[0].area), 16.0 + seg, 0.12, "área com a barriga da curva")
	var menor_y := INF
	for p: Vector2 in pl.comodos[0].contorno:
		menor_y = minf(menor_y, p.y)
	perto(menor_y, -1.0, 0.02, "o contorno chega no meio do arco")
	igual(pl.comodos[0].nos.size(), 4, "nós do cômodo: só os da receita")
	verdade(pl.trechos.size() > 4, "pedacinhos da curva")
	# a receita guarda só um número
	var t: Dictionary = EdicaoParedes._trecho(A, s.trecho)
	verdade(absf(float(t.curva_m)) > 0.99, "curva_m na receita")
	igual(A.trechos.size(), 4, "a receita continua com 4 paredes")
	igual(Receita.validar(s.dados).erros.size(), 0, "receita válida")
	# desfazer volta a parede reta
	s.h.desfazer()
	perto(float(Planta.do_andar(Receita.resolver(s.dados, s.andar)).comodos[0].area), 16.0, 1e-4, "desfazer: reta de novo")


func teste_curva_barra_caminho_e_visao() -> void:
	var s := _sala_curva()
	var bl := Bloqueios.da_receita(s.dados)
	verdade(bl.cruza(Vector2(2, 1), Vector2(2, -2)), "não sai atravessando a curva")
	verdade(not bl.cruza(Vector2(2, 1), Vector2(2, -0.6)), "dentro da barriga da curva anda (a corda não barra)")
	verdade(bl.cruza(Vector2(2, 1), Vector2(2, -2), Bloqueios.VISAO), "a curva tapa a visão")


func teste_porta_na_curva() -> void:
	var s := _sala_curva()
	var A: Dictionary = Receita.resolver(s.dados, s.andar)
	var nos := Planta.pontos(A)
	var t: Dictionary = EdicaoParedes._trecho(A, s.trecho)
	var L := Arco.comprimento(nos[String(t.de)], nos[String(t.para)], float(t.curva_m))
	var rp := EdicaoParedes.por_abertura(s.dados, s.andar, s.trecho, L * 0.5, "porta")
	verdade(not rp.ops.is_empty(), "porta cabe na curva")
	s.h.exec(rp.ops, rp.nome)
	var id_porta := String(rp.ops[0].item.id)
	var bl := Bloqueios.da_receita(s.dados)
	verdade(bl.cruza(Vector2(2, 1), Vector2(2, -2)), "porta fechada barra")
	var bl2 := Bloqueios.da_receita(s.dados, {id_porta: true})
	verdade(not bl2.cruza(Vector2(2, 1), Vector2(2, -2)), "porta aberta deixa passar pelo meio da curva")
	verdade(bl2.cruza(Vector2(0.6, 1), Vector2(0.6, -2)), "do lado da porta a curva continua barrando")
	# a porta fica num trecho reto só dela, no meio do arco
	var E := Planta.expandir(A)
	var ab: Dictionary = E.aberturas.filter(func(x): return String(x.id) == id_porta)[0]
	var sub: Dictionary = E.trechos.filter(func(x): return String(x.id) == String(ab.trecho))[0]
	igual(String(sub.pai), s.trecho, "pedacinho da parede curva")
	var ne := Planta.pontos(E)
	var meio: Vector2 = (ne[String(sub.de)] + ne[String(sub.para)]) * 0.5
	perto(meio.x, 2.0, 0.01, "porta no meio do arco")
	perto(ne[String(sub.de)].distance_to(ne[String(sub.para)]), 1.0 + Planta.FOLGA_ABERTURA, 1e-3, "corda da largura da porta")
	# malha: a porta aparece (folha) e a parede curva sai
	var c: Dictionary = Receita.resolver(s.dados, s.andar.slice(0, 2))
	var r := MalhaEstrutura.construir(c, {}, 8.0)
	verdade((r.folhas as Dictionary).has(id_porta), "folha da porta na malha")
	verdade(int(r.pecas) > 0, "malha montada")
	(r.no as Node).free()


func teste_pedacinhos_da_malha_pelo_nivel() -> void:
	var s := _sala_curva()
	var A: Dictionary = Receita.resolver(s.dados, s.andar)
	var baixo := Planta.expandir(A, 6, INF)
	var alto := Planta.expandir(A, 24, INF)
	verdade(alto.trechos.size() > baixo.trechos.size() * 2, "nível alto com mais pedacinhos (%d > %d)" % [alto.trechos.size(), baixo.trechos.size()])
	# o jogo usa sempre a mesma divisão, qualquer que seja o nível gráfico
	igual(Planta.expandir(A).trechos.size(), Planta.expandir(A).trechos.size())
	var sem_curva := {"trechos": [], "nos": []}
	verdade(is_same(Planta.expandir(sem_curva), sem_curva), "andar sem curva volta o mesmo")


func teste_sala_redonda_e_parede_que_corta_a_curva() -> void:
	var dados := Receita.nova("Redonda", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala_redonda(dados, [], Vector2(5, 5), 3.0)
	verdade(not r.ops.is_empty(), "sala redonda")
	h.exec(r.ops, r.nome)
	var cam: Array = r.andar
	var A: Dictionary = Receita.resolver(dados, cam)
	igual(A.trechos.size(), 4, "4 quartos de círculo")
	var pl := Planta.do_andar(A)
	igual(pl.comodos.size(), 1, "um cômodo")
	perto(float(pl.comodos[0].area), PI * 9.0, 0.35, "área de um círculo de raio 3")
	for p: Vector2 in pl.comodos[0].contorno:
		perto(p.distance_to(Vector2(5, 5)), 3.0, 0.01, "contorno no círculo")
	# trecho_perto acha a parede pelo arco (o meio do arco está longe da corda)
	var meio_arco := Vector2(5, 5) + Vector2(1, 1).normalized() * 3.0
	var tp := EdicaoParedes.trecho_perto(A, meio_arco + Vector2(0.05, 0.05), 0.2)
	verdade(not tp.is_empty(), "acha a parede curva pelo arco")
	# uma parede reta atravessando o círculo parte as duas curvas; os pedaços continuam no círculo
	var rp := EdicaoParedes.desenhar(dados, cam, Vector2(5, 1), Vector2(5, 9))
	h.exec(rp.ops, rp.nome)
	A = Receita.resolver(dados, cam)
	pl = Planta.do_andar(A)
	igual(pl.comodos.size(), 2, "círculo cortado ao meio = 2 cômodos")
	for q in pl.comodos:
		perto(float(q.area), PI * 9.0 * 0.5, 0.3, "cada metade com meia área")
	var nos := Planta.pontos(A)
	for t in A.trechos:
		if absf(float(t.get("curva_m", 0.0))) > 0.0:
			var meio := Arco.ponto(nos[String(t.de)], nos[String(t.para)], float(t.curva_m), 0.5)
			perto(meio.distance_to(Vector2(5, 5)), 3.0, 0.01, "pedaço continua no círculo")
	igual(Receita.validar(dados).erros.size(), 0, "receita válida")
	h.desfazer()
	h.desfazer()
	verdade(Receita.resolver(dados, cam) == null or Receita.resolver(dados, cam).get("trechos", []).is_empty(), "desfazer tira tudo")


func teste_editor_curva_pelo_mouse() -> void:
	const ARQ := "user://teste_curvas_mouse.json"
	if FileAccess.file_exists(ARQ):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ARQ))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = ARQ
	arvore.root.add_child(cena)
	ed.abrir()
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(8, 0, 5))
	cam.giro = 0.0
	cam.inclinacao = 80.0
	cam.distancia = 24.0
	cam._atualizar(1.0)
	var m := MouseSimulado.new(arvore.root)
	ed.mudar_grade(1.0)
	var fp: FerramentaParedes = cena.get_node("Ferramenta")
	# sala redonda: R, M, aperta no centro e solta no raio
	m.tecla(KEY_R)
	m.tecla(KEY_M)
	verdade(fp.curva, "M liga a curva")
	m.arrastar(Vector3(12, 0, 5), Vector3(14.6, 0, 5))
	var A: Dictionary = Receita.resolver(ed.dados, ed.andar)
	igual(A.get("trechos", []).size(), 4, "sala redonda pelo mouse")
	perto(float(Planta.do_andar(A).comodos[0].area), PI * 2.5 * 2.5, 0.3, "raio 2,5 (meia casa)")
	m.tecla(KEY_M)
	# sala retangular e depois curvar a parede de baixo pela alça
	m.arrastar(Vector3(2, 0, 2), Vector3(6, 0, 6))
	A = Receita.resolver(ed.dados, ed.andar)
	igual(A.trechos.size(), 4, "sala retangular (solta no chão: casa nova)")
	igual(ed.dados.construcoes.size(), 2, "a torre e a sala são casas separadas")
	m.tecla(KEY_V)
	m.clicar(Vector3(3, 0, 6))  # escolhe a parede de baixo (z = 6)
	verdade(fp.selecionado != "", "parede escolhida")
	var id := fp.selecionado
	m.mover(Vector3(4, 0, 6))
	m.botao(Vector3(4, 0, 6), true)  # a alça no meio
	m.mover(Vector3(4, 0, 7.2))
	m.botao(Vector3(4, 0, 7.2), false)
	var t := EdicaoParedes._trecho(Receita.resolver(ed.dados, ed.andar), id)
	perto(absf(float(t.get("curva_m", 0.0))), 1.2, 0.05, "alça puxada 1,2 m curva a parede")
	var nos := Planta.pontos(Receita.resolver(ed.dados, ed.andar))
	var meio := Arco.ponto(nos[String(t.de)], nos[String(t.para)], float(t.get("curva_m", 0.0)), 0.5)
	perto_v2(meio, Vector2(4, 7.2), 0.05, "o meio da parede foi para onde a alça soltou")
	m.tecla(KEY_Z, true)
	t = EdicaoParedes._trecho(Receita.resolver(ed.dados, ed.andar), id)
	perto(float(t.get("curva_m", 0.0)), 0.0, 1e-6, "Ctrl+Z volta a parede reta")
	# parede curva desenhada: P, M, começo, fim, curvatura
	m.tecla(KEY_P)
	m.tecla(KEY_M)
	m.clicar(Vector3(2, 0, 9))
	m.clicar(Vector3(6, 0, 9))
	m.clicar(Vector3(4, 0, 10))
	A = Receita.resolver(ed.dados, ed.andar)
	var curvas: Array = A.trechos.filter(func(x): return absf(float(x.get("curva_m", 0.0))) > 0.9)
	igual(curvas.size(), 1, "parede curva desenhada")
	cena.queue_free()
