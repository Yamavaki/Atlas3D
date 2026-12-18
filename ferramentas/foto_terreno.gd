extends SceneTree
## Print do terreno de teste (res://mapas/terreno_teste.json, feito por gerar_terreno.gd).
## Uso: xvfb-run godot --path . -s res://ferramentas/foto_terreno.gd -- nivel prefixo [mapa]
## Com mapa (por exemplo res://mapas/terreno_200.json), tira as vistas de medida do mapa grande.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/terreno"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	var mapa: String = args[2] if args.size() > 2 else "res://mapas/terreno_teste.json"
	var lido := Receita.ler(mapa)
	Receita.gravar("user://foto_terreno.json", lido.dados)
	ed.arquivo = "user://foto_terreno.json"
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
	var vistas: Array = [[Vector3(64, 0, 64), 20.0, 55.0, 120.0], [Vector3(64, 0, 64), 200.0, 30.0, 90.0], [Vector3(42, 2, 45), 40.0, 35.0, 30.0], [Vector3(90, 0, 40), 120.0, 25.0, 35.0], [Vector3(66, 0, 57), 30.0, 22.0, 22.0]]
	if args.size() > 2:  # mapa grande: tudo de cima, de lado, e perto das casas
		vistas = [[Vector3(100, 0, 100), 20.0, 55.0, 190.0], [Vector3(100, 0, 100), 200.0, 28.0, 150.0],
			[Vector3(80, 2, 80), 35.0, 40.0, 45.0], [Vector3(104, 2, 83), 210.0, 25.0, 24.0], [Vector3(45, 3, 104), 60.0, 35.0, 30.0]]
	for v in vistas:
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
