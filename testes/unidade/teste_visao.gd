extends TesteBase
## Etapa 4: visão por token, névoa explorada, luz que não vaza, "ver como" e prova de rede.
## Critério de pronto: dois tokens veem coisas diferentes na mesma casa; a tocha de um cômodo não ilumina
## o vizinho no nível baixo; um comando feito numa cópia aparece na outra.


## Duas salas lado a lado (0..6 × 0..4, parede em x = 3) com uma porta na parede do meio (z = 2)
## e uma janela na parede de cima da sala da esquerda (x = 1,5). Devolve {dados, andar, porta, h}.
func _casa(porta_aberta := false) -> Dictionary:
	var dados := Receita.nova("Casa", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(6, 4))
	h.exec(r.ops, r.nome)
	var cam: Array = r.andar
	r = EdicaoParedes.desenhar(dados, cam, Vector2(3, 0), Vector2(3, 4))
	h.exec(r.ops, r.nome)
	var A: Dictionary = Receita.resolver(dados, cam)
	var meio := EdicaoParedes.trecho_perto(A, Vector2(3, 2), 0.01)
	var nos := Planta.pontos(A)
	var tm: Dictionary = EdicaoParedes._trecho(A, meio.id)
	var rp := EdicaoParedes.por_abertura(dados, cam, meio.id, nos[String(tm.de)].distance_to(Vector2(3, 2)), "porta", {"estado_inicial": "aberta" if porta_aberta else "fechada"})
	h.exec(rp.ops, rp.nome)
	var cima := EdicaoParedes.trecho_perto(A, Vector2(1.5, 0), 0.01)
	var tc: Dictionary = EdicaoParedes._trecho(A, cima.id)
	var rj := EdicaoParedes.por_abertura(dados, cam, cima.id, nos[String(tc.de)].distance_to(Vector2(1.5, 0)), "janela")
	h.exec(rj.ops, rj.nome)
	return {"dados": dados, "andar": cam, "porta": String(rp.ops[0].item.id), "h": h}


func teste_dois_tokens_veem_coisas_diferentes() -> void:
	var c := _casa()
	var bl := Bloqueios.da_receita(c.dados)
	var a := Visao.poligono(bl, Vector2(1.5, 2), 20.0)
	var b := Visao.poligono(bl, Vector2(4.5, 2), 20.0)
	verdade(Visao.dentro(a, Vector2(0.5, 3.5)), "A vê a própria sala")
	verdade(not Visao.dentro(a, Vector2(4.5, 1)), "A não vê a sala de B (porta fechada)")
	verdade(Visao.dentro(b, Vector2(5.5, 0.5)), "B vê a própria sala")
	verdade(not Visao.dentro(b, Vector2(1.5, 2)), "B não vê A")
	# a janela deixa ver para fora (mas não deixa passar)
	verdade(Visao.dentro(a, Vector2(1.5, -2)), "A vê lá fora pela janela")
	verdade(not Visao.dentro(a, Vector2(4.5, -2)), "fora da janela, a parede tapa")
	verdade(bl.cruza(Vector2(1.5, 0.5), Vector2(1.5, -0.5), Bloqueios.MOV), "janela barra o movimento")
	# porta aberta: A passa a ver um pedaço da sala de B
	var bl2 := Bloqueios.da_receita(c.dados, {c.porta: true})
	var a2 := Visao.poligono(bl2, Vector2(1.5, 2), 20.0)
	verdade(Visao.dentro(a2, Vector2(4.5, 2)), "porta aberta: A vê pela porta")
	verdade(not Visao.dentro(a2, Vector2(5.5, 0.3)), "mas não o canto escondido")
	# sem paredes por perto, o polígono é o círculo do alcance
	var livre := Visao.poligono(bl, Vector2(50, 50), 5.0)
	igual(livre.size(), Visao.ANEL, "campo aberto: círculo")
	perto(livre[0].distance_to(Vector2(50, 50)), 5.0, 1e-4)


func teste_luz_nao_vaza() -> void:
	var c := _casa()
	var bl := Bloqueios.da_receita(c.dados)
	var luzes := [{"id": "l1", "p": Vector2(4.5, 2), "cota": 0.0, "alcance": 9.0, "cor": Color.ORANGE, "energia": 2.0}]
	verdade(Luz.em(bl, luzes, Vector2(5, 3)) > 0.3, "a tocha ilumina a sala dela")
	perto(Luz.em(bl, luzes, Vector2(1.5, 2)), 0.0, 1e-6, "e não a sala vizinha")
	# o mesmo na luz pintada do nível baixo
	var n := Nevoa.cobrindo(Rect2(0, 0, 6, 4))
	n.pintar_luz(luzes, Luz.poligonos(bl, luzes))
	verdade(n.luz_em(Vector2(5, 3)).r > 0.2, "luz pintada na sala da tocha")
	igual(n.luz_em(Vector2(1.5, 2)), Color.BLACK, "nada pintado na vizinha")
	igual(n.luz_em(Vector2(2.85, 2.5)), Color.BLACK, "nem encostado do outro lado da parede")
	# porta aberta: a luz passa pela porta
	var bl2 := Bloqueios.da_receita(c.dados, {c.porta: true})
	verdade(Luz.em(bl2, luzes, Vector2(2, 2)) > 0.0, "porta aberta deixa a luz passar")


func teste_nevoa_guarda_o_explorado() -> void:
	var c := _casa(true)
	var bl := Bloqueios.da_receita(c.dados, {c.porta: true})
	var n := Nevoa.cobrindo(Rect2(0, 0, 6, 4))
	n.ver([Visao.poligono(bl, Vector2(1.5, 2), 20.0)])
	verdade(n.visivel_em(Vector2(0.5, 0.5)) and n.explorado_em(Vector2(0.5, 0.5)), "vê e explora a sala")
	verdade(not n.explorado_em(Vector2(5.5, 0.5)), "o canto da outra sala ainda não")
	n.ver([Visao.poligono(bl, Vector2(4.5, 2), 20.0)])
	verdade(not n.visivel_em(Vector2(0.5, 0.5)), "andou: a sala de antes não está mais à vista")
	verdade(n.explorado_em(Vector2(0.5, 0.5)), "mas continua explorada")
	verdade(n.visivel_em(Vector2(5.5, 0.5)), "e a nova está à vista")


func teste_ver_como_e_luz_pintada_na_cena() -> void:
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	var co: ConstrutorMapa = cena.get_node("Construtor")
	var vis: CamadaVisao = cena.get_node("Visao")
	vis.em_outro_nucleo = false  # a troca de token é conferida logo em seguida
	ed.arquivo = "user://teste_visao.json"
	if FileAccess.file_exists(ed.arquivo):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ed.arquivo))
	co.nivel = "baixo"
	arvore.root.add_child(cena)
	ed.abrir()
	var c := _casa()
	ed.aplicar({"ops": [Operacoes.muda(ed.dados, ["grade"], {"lado_m": 1.0})], "nome": "grade"})
	ed.aplicar({"ops": [Operacoes.cria(["construcoes"], c.dados.construcoes[0])], "nome": "casa"})
	ed.andar = c.andar
	ed.aplicar({"ops": [
		Operacoes.cria(["tokens_iniciais"], {"id": "kA", "nome": "A", "casa": [1, 2], "tamanho": 1}),
		Operacoes.cria(["tokens_iniciais"], {"id": "kB", "nome": "B", "casa": [4, 1], "tamanho": 1}),
		Operacoes.cria(["luzes"], {"id": "l1", "tipo": "tocha", "pos": [4.5, 2, 2.5], "alcance_m": 9}),
	], "nome": "tokens"})
	ed.ver_como_token("kA")
	vis.refazer()
	verdade(vis.com_nevoa, "vendo como A: névoa ligada")
	verdade(co.token_no("kA").visible and not co.token_no("kB").visible, "A não vê B na outra sala")
	ed.ver_como_token("kB")
	vis.refazer()
	verdade(co.token_no("kB").visible and not co.token_no("kA").visible, "B não vê A")
	ed.estado.abrir_porta(c.porta, true)
	vis.refazer()
	verdade(co.token_no("kA").visible, "porta aberta: B vê A pela porta")
	ed.ver_como_token("")
	vis.refazer()
	verdade(not vis.com_nevoa and co.token_no("kA").visible and co.token_no("kB").visible, "mestre vê tudo")
	# nível baixo: luz pintada, tocha real apagada, nada na sala vizinha
	verdade(vis.com_luz, "nível baixo pinta a luz")
	verdade(vis.nevoa.luz_em(Vector2(5, 3)).r > 0.2 and vis.nevoa.luz_em(Vector2(1, 1)) == Color.BLACK, "luz só na sala da tocha")
	arvore.root.remove_child(cena)
	cena.free()


func teste_visao_rapida_em_mapa_grande() -> void:
	# 100 × 100 casas de 1,5 m com 400 salas: o polígono de um token e a névoa saem rápido
	var bl := Bloqueios.new()
	for i in 20:
		for j in 20:
			var o := Vector2(i * 7.5, j * 7.5)
			var cantos: Array[Vector2] = [Vector2(0, 0), Vector2(6, 0), Vector2(6, 6), Vector2(0, 6)]
			for k in 4:
				var a: Vector2 = o + cantos[k]
				var b: Vector2 = o + cantos[(k + 1) % 4]
				if k == 2:
					bl._poe(a, a.lerp(b, 0.4), "parede", "p", 0.0)
					bl._poe(a.lerp(b, 0.6), b, "parede", "p", 0.0)
				else:
					bl._poe(a, b, "parede", "p", 0.0)
	var t0 := Time.get_ticks_usec()
	var poli := Visao.poligono(bl, Vector2(75 + 3, 75 + 3), 24.0)
	var t1 := Time.get_ticks_usec()
	var n := Nevoa.cobrindo(Rect2(0, 0, 150, 150))
	n.ver([poli])
	var t2 := Time.get_ticks_usec()
	print("    visão: %d µs, névoa: %d µs (%d × %d texels)" % [t1 - t0, t2 - t1, n.largura, n.altura])
	verdade(t1 - t0 < 50000, "polígono de visão em menos de 50 ms")
	verdade(t2 - t1 < 50000, "névoa em menos de 50 ms")


func teste_comando_numa_copia_aparece_na_outra() -> void:
	var a := _editor_em_rede("user://rede_a.json")
	var b := _editor_em_rede("user://rede_b.json")
	var ea: EditorCena = a.get_node("Editor")
	var eb: EditorCena = b.get_node("Editor")
	verdade(ea.sala.hospedar(24690) == OK, "mestre hospeda")
	verdade(eb.sala.entrar("127.0.0.1", 24690) == OK, "jogador entra")
	await _esperar(func(): return eb.sala.conectado() and ea.sala.pares().size() == 1)
	verdade(eb.sala.conectado(), "conectou")
	# o mestre desenha uma sala: aparece no jogador
	var r := EdicaoParedes.sala(ea.dados, ea.andar, Vector2(0, 0), Vector2(6, 4))
	ea.aplicar(r)
	await _esperar(func(): return Receita.para_texto(eb.dados) == Receita.para_texto(ea.dados))
	igual(Receita.para_texto(eb.dados), Receita.para_texto(ea.dados), "receita igual nas duas cópias")
	# o jogador põe um token e anda: aparece no mestre
	eb.aplicar({"ops": [Operacoes.cria(["tokens_iniciais"], {"id": "k1", "nome": "J", "casa": [1, 1], "tamanho": 1})], "nome": "token"})
	await _esperar(func(): return ea.estado.tokens.has("k1"))
	eb.estado.por_token("k1", Vector2i(3, 2), [Vector2i(1, 1), Vector2i(2, 2), Vector2i(3, 2)])
	await _esperar(func(): return ea.estado.tokens.has("k1") and ea.estado.casa_do_token("k1") == Vector2i(3, 2))
	igual(ea.estado.casa_do_token("k1"), Vector2i(3, 2), "o token andou no mestre também")
	# o mestre desfaz a sala: some no jogador
	ea.desfazer()  # desfaz... o token veio de fora, então o último passo do mestre é a sala
	await _esperar(func(): return eb.dados.construcoes.is_empty())
	igual(eb.dados.construcoes.size(), 0, "desfazer do mestre chega no jogador")
	for c in [a, b]:
		c.get_node("Editor").sala.sair()
		arvore.root.remove_child(c)
		c.free()


func _editor_em_rede(arq: String) -> Node:
	if FileAccess.file_exists(arq):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(arq))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = arq
	arvore.root.add_child(cena)
	ed.abrir()
	return cena


## Roda a rede até a condição valer (no máximo ~3 s).
func _esperar(cond: Callable) -> void:
	for i in 300:
		if cond.call():
			return
		await arvore.process_frame
		OS.delay_msec(10)


func teste_explorado_3d_marca_cubinhos() -> void:
	var e := Explorado3D.cobrindo(AABB(Vector3(-10, -2, -10), Vector3(20, 10, 20)))
	igual(Vector3i(e.nx, e.ny, e.nz), Vector3i(20, 20, 20), "1 m de lado, 0,5 m de altura")
	verdade(not e.visto(Vector3(1.2, 4.1, 3.3)), "nada visto no começo")
	igual(e.marcar(PackedVector3Array([Vector3(1.2, 4.1, 3.3), Vector3(1.4, 4.2, 3.1), Vector3(50, 0, 0)])), 1, "dois pontos no mesmo cubinho, um fora")
	verdade(e.visto(Vector3(1.9, 4.4, 3.9)), "o cubinho inteiro fica visto")
	verdade(not e.visto(Vector3(1.2, 3.4, 3.3)), "o de baixo não")
	var imgs := e.imagens()
	igual(imgs.size(), 20, "uma imagem por camada de altura")
	igual(imgs[12].get_pixel(11, 13).r > 0.9, true, "a imagem guarda o cubinho (x, z) na camada da altura")
	var grande := Explorado3D.cobrindo(AABB(Vector3.ZERO, Vector3(2000, 60, 2000)))
	verdade(grande.nx * grande.ny * grande.nz <= Explorado3D.MAX_CUBOS, "mapa enorme: cubinhos maiores, cabe no limite")
