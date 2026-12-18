extends SceneTree
## Casas marcadas na própria grade do chão (mouse, caminho, destino) no terreno_200, com a grade "chao" e a "local".
##   xvfb-run godot --path . -s res://ferramentas/foto_marcas.gd -- medio /tmp/marcas


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/marcas"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	Receita.gravar("user://foto_marcas.json", Receita.ler("res://mapas/terreno_200.json").dados)
	ed.arquivo = "user://foto_marcas.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	ed.trocar_modo("jogar")
	var fj: FerramentaJogo = cena.get_node("Jogo")
	fj.em_outro_nucleo = false  # a foto lê o caminho logo depois do mouse
	var bl := ed.bloqueios()
	var c1: Dictionary = ed.dados.construcoes[1]
	var poli: PackedVector2Array = Construcoes.pegada(c1)[0]
	var r := Rect2(poli[0], Vector2.ZERO)
	for p in poli:
		r = r.expand(p)
	var casa := ed.grade.casa_de(Vector2(r.end.x + 6.0, r.get_center().y))
	var id := fj.por_token(casa, bl.chao_em(ed.grade.centro(casa)))
	fj.escolhido = id
	var cam: CameraMesa = cena.get_node("Camera")
	var alvo := ed.grade.centro(casa) + Vector2(-2.0, 7.0)
	for jeito in ["chao", "local"]:
		ed.grade_guia = jeito
		cam.centralizar(Vector3(alvo.x, bl.chao_em(alvo), alvo.y))
		cam.giro = 30.0
		cam.inclinacao = 50.0
		cam.distancia = 18.0
		cam._atualizar(1.0)
		for i in 4:
			await process_frame
		fj.mouse_tela = cam.camera.unproject_position(Vector3(alvo.x, bl.chao_em(alvo), alvo.y))
		fj._ultima_previa_ms = -100000
		fj._ao_mover()
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_%s.png" % [pre, jeito])
	print("token ", id, " em ", casa, " caminho ", fj.caminho.size())
	quit()
