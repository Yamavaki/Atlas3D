extends TesteBase
## RaioCasas: a casa que o raio do mouse acerta primeiro (parede de cima de um sobrado, não a casa de trás).


func teste_parede_de_cima_acha_o_sobrado() -> void:
	var dados: Dictionary = Receita.ler("res://mapas/cidade_estresse.json").dados
	var rc := RaioCasas.de(dados)
	var alto := {}
	for c in dados.construcoes:
		if c.andares.size() >= 3:
			alto = c
			break
	verdade(not alto.is_empty(), "a cidade tem casa de 3 andares")
	var caixa := Construcoes.caixa(alto, 0.0)
	var base := Construcoes.base(alto)
	# mira o meio da fachada de baixo (z menor) a 7 m de altura, vindo de longe e de cima, de frente
	var alvo := Vector3(caixa.get_center().x, base + 7.0, caixa.position.y + 0.3)
	var o := alvo + Vector3(0, 12, -20)
	var r := rc.casa(o, (alvo - o).normalized())
	igual(String(r.get("id", "")), String(alto.id), "o raio na parede de cima acha a casa dela")
	# o mesmo raio, cortado no plano do chão, cai atrás da fachada (o jeito antigo errava a casa)
	var d := (alvo - o).normalized()
	var chao := o + d * ((base - o.y) / d.y)
	verdade(chao.z > caixa.position.y + 3.0, "o plano do chão cai bem para dentro/atrás da casa")
	# para o céu: nada
	verdade(rc.casa(o, Vector3.UP).is_empty(), "raio para cima não acha casa")
	verdade(not rc.cruzadas(o, (alvo - o).normalized()).is_empty(), "cruzadas inclui a casa")


## No Jogar com o 2º andar à vista, o mouse no piso de cima mira o piso de cima (não o térreo pelo plano
## do andar ativo de outra casa).
func teste_clique_no_andar_de_cima() -> void:
	var arq := "user://teste_raio_sobrado.json"
	Receita.gravar(arq, Receita.ler("res://mapas/sobrado_teste.json").dados)
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = arq
	arvore.root.add_child(cena)
	ed.abrir()
	await arvore.process_frame
	ed.trocar_modo("jogar")
	var co: ConstrutorMapa = cena.get_node("Construtor")
	var fj: FerramentaJogo = cena.get_node("Jogo")
	var c: Dictionary = ed.dados.construcoes[0]
	var cotas: Array = c.andares.map(func(a): return Construcoes.cota_mundo(c, a))
	cotas.sort()
	verdade(cotas.size() >= 2, "sobrado com 2 andares")
	var y2: float = cotas[1]
	# um ponto com piso no 2º andar
	var bl := ed.bloqueios()
	var alvo := Vector2.INF
	var caixa := Construcoes.caixa(c, 0.0)
	for i in 40:
		# meio de uma casa da grade com piso em volta (longe da borda e do furo da escada)
		var p := (caixa.position + caixa.size * Vector2(0.2 + 0.015 * i, 0.5)).floor() + Vector2(0.5, 0.5)
		if bl.tem_piso(p, y2) and bl.tem_piso(p + Vector2(0.4, 0.4), y2) and bl.tem_piso(p - Vector2(0.4, 0.4), y2):
			alvo = p
			break
	verdade(alvo != Vector2.INF, "achou piso no 2º andar")
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(alvo.x, y2, alvo.y))
	cam.inclinacao = 55.0
	cam.distancia = 14.0
	cam._atualizar(1.0)
	await arvore.process_frame
	var tela := fj.get_viewport().get_camera_3d().unproject_position(Vector3(alvo.x, y2, alvo.y))
	co.cortes = {String(c.id): y2}  # vendo o 2º andar (o telhado some), como seguindo um token lá em cima
	var r := fj.alvo_piso(tela)
	verdade(not r.is_empty(), "o raio acha um piso")
	verdade(absf(float(r.get("cota", -99.0)) - y2) < 0.05, "é o piso de cima (%s, esperado %.2f)" % [r, y2])
	igual(r.get("casa"), ed.grade.casa_de(alvo), "na casa do mouse")
	cena.queue_free()
	await arvore.process_frame
