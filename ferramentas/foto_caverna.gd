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
	var vistas: Array = [[Vector3(30, 0, 25), 20.0, 55.0, 40.0, true], [Vector3(30, 0, 25), 20.0, 55.0, 40.0, false], [Vector3(26, 0, 24), 200.0, 35.0, 22.0, false]]
	var i := 0
	for v in vistas:
		ed.ver_tudo = v[4]
		ed._atualizar_corte()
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
	quit()
