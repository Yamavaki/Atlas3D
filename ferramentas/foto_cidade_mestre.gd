extends SceneTree
## Vê como um token, volta para a vista do mestre (Esc) e fotografa de vários lugares: nada de névoa nem cinza.
##   xvfb-run godot --path . -s res://ferramentas/foto_cidade_mestre.gd -- alto /tmp/mestre k4


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "alto"
	var pre: String = args[1] if args.size() > 1 else "/tmp/mestre"
	var quem: String = args[2] if args.size() > 2 else "k4"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	Receita.gravar("user://foto_cidade_mestre.json", Receita.ler("res://mapas/cidade_estresse.json").dados)
	ed.arquivo = "user://foto_cidade_mestre.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	ed.trocar_modo("jogar")
	var fj: FerramentaJogo = cena.get_node("Jogo")
	fj.escolhido = quem
	ed.ver_como_token(quem)
	var tk: Dictionary = ed.estado.tokens[quem]
	var c := ed.grade.centro(tk.casa, int(tk.tamanho))
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(c.x, float(tk.cota), c.y))
	cam.giro = 30.0
	cam.inclinacao = 50.0
	cam.distancia = 30.0
	cam._atualizar(1.0)
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s_token.png" % pre)
	ed.ver_como_token("")
	fj.escolhido = ""
	var k := 0
	for v in [[30.0, 40.0, 45.0], [150.0, 35.0, 60.0], [250.0, 30.0, 40.0]]:
		cam.giro = v[0]
		cam.inclinacao = v[1]
		cam.distancia = v[2]
		cam._atualizar(1.0)
		for i in 15:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_mestre%d.png" % [pre, k])
		k += 1
	quit()
