extends SceneTree
## Rio de perto (margem e água) no terreno_200, para conferir que a água não fica acima do chão.
##   xvfb-run godot --path . -s res://ferramentas/foto_rio.gd -- medio /tmp/rio


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/rio"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	Receita.gravar("user://foto_rio.json", Receita.ler("res://mapas/terreno_200.json").dados)
	ed.arquivo = "user://foto_rio.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	var cam: CameraMesa = cena.get_node("Camera")
	var t := ed.construtor.terreno()
	var n := 0
	for p in [Vector2(50, 132), Vector2(95, 150), Vector2(140, 138), Vector2(170, 149)]:
		cam.centralizar(Vector3(p.x, t.altura_em(p), p.y))
		cam.giro = 20.0 + n * 70.0
		cam.inclinacao = 25.0
		cam.distancia = 22.0
		cam._atualizar(1.0)
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_%d.png" % [pre, n])
		n += 1
	quit()
