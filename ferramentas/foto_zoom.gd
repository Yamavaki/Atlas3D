extends SceneTree
## Zoom do mestre: o mapa grande visto bem de longe e um token bem de perto, com desenhos e triângulos.
##   xvfb-run godot --path . -s res://ferramentas/foto_zoom.gd -- baixo /tmp/zoom res://mapas/terreno_200.json


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "baixo"
	var pre: String = args[1] if args.size() > 1 else "/tmp/zoom"
	var mapa: String = args[2] if args.size() > 2 else "res://mapas/terreno_200.json"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	Receita.gravar("user://foto_zoom.json", Receita.ler(mapa).dados)
	ed.arquivo = "user://foto_zoom.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	var cam: CameraMesa = cena.get_node("Camera")
	for v in [[100.0, 60.0, cam.distancia_max_mestre, "longe"], [100.0, 89.0, 260.0, "de_cima"], [100.0, 30.0, cam.distancia_min_mestre, "perto"]]:
		var t := ed.construtor.terreno()
		cam.centralizar(Vector3(v[0], t.altura_em(Vector2(v[0], v[0])) + 0.5, v[0]))
		cam.inclinacao = v[1]
		cam.distancia = v[2]
		cam._atualizar(1.0)
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_%s.png" % [pre, v[3]])
		var tela := RenderingServer.viewport_get_render_info(root.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		print("%s %s: desenhos do cenário %d, triângulos %d" % [nivel, v[3], Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME) - tela, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	quit()
