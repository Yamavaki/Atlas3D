extends SceneTree
## Mede a visão de um token no mapa grande: quanto custa refazer a névoa e quantas vezes ela é refeita.
##   godot --headless --path . -s res://ferramentas/medir_visao.gd -- res://mapas/terreno_200.json


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mapa: String = args[0] if args.size() > 0 else "res://mapas/terreno_200.json"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	Receita.gravar("user://medir_visao.json", Receita.ler(mapa).dados)
	ed.arquivo = "user://medir_visao.json"
	root.add_child(cena)
	await process_frame
	await process_frame
	ed.trocar_modo("jogar")
	var fj: FerramentaJogo = cena.get_node("Jogo")
	fj.em_outro_nucleo = false  # a foto lê o caminho logo depois do mouse
	var bl := ed.bloqueios()
	var casa := ed.grade.casa_de(Vector2(30, 40))
	var id := fj.por_token(casa, bl.chao_em(ed.grade.centro(casa)))
	print("token ", id, " em ", casa)
	var cv: CamadaVisao = cena.get_node("Visao")
	var tb := Time.get_ticks_usec()
	for i in 30:
		await process_frame
	print("30 quadros sem visão: %.1f ms por quadro" % ((Time.get_ticks_usec() - tb) / 30000.0))
	var t0 := Time.get_ticks_usec()
	ed.ver_como_token(id)
	cv.refazer()
	print("refazer: %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	var t1 := Time.get_ticks_usec()
	var antes := cv.refeitas
	for i in 30:
		await process_frame
	print("névoa refeita %d vezes em 30 quadros" % (cv.refeitas - antes))
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(30, bl.chao_em(Vector2(30, 40)), 40))
	cam.distancia = 25.0
	cam._atualizar(1.0)
	await process_frame
	fj.escolhido = id
	var tot := 0
	var pior := 0
	for i in 20:
		fj.mouse_tela = Vector2(300 + i * 40, 200 + i * 15)
		var a := Time.get_ticks_usec()
		fj._ao_mover()
		var dt := Time.get_ticks_usec() - a
		tot += dt
		pior = maxi(pior, dt)
	print("mouse com token escolhido: média %.1f ms, pior %.1f ms" % [tot / 20000.0, pior / 1000.0])
	fj.escolhido = ""
	tot = 0
	for i in 20:
		fj.mouse_tela = Vector2(300 + i * 40, 200 + i * 15)
		var a := Time.get_ticks_usec()
		fj._ao_mover()
		tot += Time.get_ticks_usec() - a
	print("mouse sem token: média %.1f ms" % (tot / 20000.0))
	print("30 quadros parados: %.1f ms por quadro" % ((Time.get_ticks_usec() - t1) / 30000.0))
	quit()
