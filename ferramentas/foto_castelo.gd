extends SceneTree
## Print do castelo de teste (res://mapas/castelo_teste.json, feito por gerar_castelo.gd).
## Uso: xvfb-run godot --path . -s res://ferramentas/foto_castelo.gd -- nivel prefixo
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/castelo"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	var lido := Receita.ler("res://mapas/castelo_teste.json")
	Receita.gravar("user://foto_castelo.json", lido.dados)
	ed.arquivo = "user://foto_castelo.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	ed.ver_tudo = true
	ed._atualizar_corte()
	for ct in cena.find_children("*", "Control", true, false):
		(ct as Control).visible = false
	var cmr: CameraMesa = cena.get_node("Camera")
	var i := 0
	for v in [[Vector3(10, 0, 10), 20.0, 40.0, 42.0], [Vector3(10, 0, 10), 200.0, 35.0, 40.0], [Vector3(17, 4, 12), 60.0, 30.0, 18.0], [Vector3(20, 2, 0), 200.0, 12.0, 10.0]]:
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
