extends SceneTree
## Print do token em cima do telhado (mapas/telhados_teste.json, casa em L): o mouse em cima do telhado
## mostra o caminho e o token anda por ele. Uso: xvfb-run godot --path . -s res://ferramentas/foto_token_telhado.gd -- nivel prefixo
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/token_telhado"
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://mapas/telhados_teste.json"), ProjectSettings.globalize_path("user://foto_tt.json"))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://foto_tt.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	ed.ver_tudo = true
	var fj: FerramentaJogo = cena.get_node("Jogo")
	fj.em_outro_nucleo = false  # a foto lê o caminho logo depois do mouse
	ed.trocar_modo("jogar")
	var bl := ed.bloqueios()
	var a := Vector2i(1, 1)
	var id := fj.por_token(a, bl.telhado_em(ed.grade.centro(a)))
	print("token: ", id, " ", ed.estado.tokens.get(id))
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(4, 3, 5))
	cam.giro = 210.0
	cam.inclinacao = 50.0
	cam.distancia = 18.0
	cam._atualizar(1.0)
	for i in 10:
		await process_frame
	# mouse em cima do telhado, na casa (7, 2)
	var alvo := Vector2i(7, 2)
	var c := ed.grade.centro(alvo)
	var tela: Vector2 = root.get_camera_3d().unproject_position(Vector3(c.x, bl.telhado_em(c), c.y))
	print("alvo_telhado: ", fj.alvo_telhado(tela))
	fj.mouse_tela = tela
	fj._ao_mover()
	print("caminho: ", fj.caminho, " cotas: ", fj.cotas, " medida: ", fj.medida)
	for ct in cena.find_children("*", "Control", true, false):
		(ct as Control).visible = false
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s_%s_0.png" % [pre, nivel])
	print("andou: ", fj.andar_ate(alvo, bl.telhado_em(c)))
	for i in 90:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s_%s_1.png" % [pre, nivel])
	quit()
