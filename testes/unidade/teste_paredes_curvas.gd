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
