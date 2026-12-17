extends SceneTree
## Print da névoa entre andares: token no mezanino do sobrado vendo o salão embaixo pelo vazio.
## Uso: xvfb-run godot --path . -s res://ferramentas/foto_nevoa_andares.gd -- nivel prefixo
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/nevoa_andares"
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://mapas/sobrado_teste.json"), ProjectSettings.globalize_path("user://foto_nevoa.json"))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://foto_nevoa.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	var fj: FerramentaJogo = cena.get_node("Jogo")
	ed.trocar_modo("jogar")
	var id := fj.por_token(Vector2i(3, 5))
	fj.escolhido = id
	print("andou: ", fj.andar_ate(Vector2i(3, 2), 3.0), " ", ed.estado.tokens[id])
	for i in 90:
		await process_frame
	ed.ver_como_token(id)
	for i in 10:
		await process_frame
	var cv: CamadaVisao = cena.find_children("*", "CamadaVisao", true, false)[0]
	cv.refazer()
	print("camadas: ", cv.nevoa.camadas.map(func(c): return c.cota))
	print("salão (3,6) visível de cima: ", cv.nevoa.visivel_na_camada(0.0, Vector2(3, 6)))
	print("cômodo fechado (8,6): ", cv.nevoa.visivel_na_camada(0.0, Vector2(8, 6)))
	for ct in cena.find_children("*", "Control", true, false):
		(ct as Control).visible = false
	var cam: CameraMesa = cena.get_node("Camera")
	var i := 0
	for giro in [200.0, 330.0]:
		cam.centralizar(Vector3(4, 1.5, 4))
		cam.giro = giro
		cam.inclinacao = 55.0
		cam.distancia = 16.0
		cam._atualizar(1.0)
		for k in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_%s_%d.png" % [pre, nivel, i])
		i += 1
	quit()
