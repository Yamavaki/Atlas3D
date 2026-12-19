extends SceneTree
## Prints da caverna de teste (mapas/caverna_teste.json). Uso: xvfb-run godot --path . -s res://ferramentas/foto_caverna.gd -- nivel prefixo


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/caverna"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	Receita.gravar("user://foto_caverna.json", Receita.ler("res://mapas/caverna_teste.json").dados)
	ed.arquivo = "user://foto_caverna.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	for ct in cena.find_children("*", "Control", true, false):
		(ct as Control).visible = false
	var cmr: CameraMesa = cena.get_node("Camera")
	var co: ConstrutorMapa = cena.get_node("Construtor")
	var cid := String(ed.dados.construcoes[0].id)
	# [centro, giro, inclinação, distância, caverna aberta]
	var vistas: Array = [[Vector3(28, 0, 28), 20.0, 50.0, 50.0, false], [Vector3(28, 0, 28), 20.0, 50.0, 50.0, true], [Vector3(30, -2, 28), 200.0, 40.0, 26.0, true], [Vector3(10, 0, 22), 250.0, 25.0, 18.0, false]]
	var i := 0
	ed.trocar_modo("jogar")
	for v in vistas:
		co.cortes[cid] = Construcoes.base(ed.dados.construcoes[0]) if v[4] else 1000.0
		co._aplicar_corte(co._construcoes[cid])
		cmr.centralizar(v[0])
		cmr.giro = v[1]
		cmr.inclinacao = v[2]
		cmr.distancia = v[3]
		cmr._atualizar(1.0)
		for k in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_%s_%d.png" % [pre, nivel, i])
		print("%s vista %d: %d desenhos, %d triângulos" % [nivel, i,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
		i += 1
	# a interface no modo Caverna (salão aberto)
	for ct in cena.find_children("*", "Control", true, false):
		(ct as Control).visible = true
	ed.trocar_modo("caverna")
	for k in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s_%s_ui.png" % [pre, nivel])
	quit()
