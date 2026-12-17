extends SceneTree
## Etapa 4: casa com dois tokens em cômodos diferentes e uma tocha.
##   godot --path . -s res://ferramentas/foto_visao.gd -- baixo /tmp/visao.png [mestre|token]
## "token" mostra a névoa vista pelo token escolhido; "mestre" mostra tudo (com a luz pintada no nível baixo).
## Precisa de tela (no servidor: xvfb-run).


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "baixo"
	var saida: String = args[1] if args.size() > 1 else "user://foto_visao.png"
	var como: String = args[2] if args.size() > 2 else "token"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://foto_visao.json"
	if FileAccess.file_exists(ed.arquivo):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ed.arquivo))
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(2.5, 0, 5.5))
	cam.giro = 20.0
	cam.inclinacao = 58.0
	cam.distancia = 20.0
	cam._atualizar(1.0)
	await process_frame
	var m := MouseSimulado.new(root)
	m.tecla(KEY_R)
	m.arrastar(Vector3(0, 0, 0), Vector3(12, 0, 9))
	m.tecla(KEY_P)
	m.clicar(Vector3(6, 0, 0))
	m.clicar(Vector3(6, 0, 9))
	m.tecla(KEY_ESCAPE)
	m.clicar(Vector3(0, 0, 4.5))
	m.clicar(Vector3(12, 0, 4.5))
	m.tecla(KEY_ESCAPE)
	m.tecla(KEY_O)
	for p in [Vector3(6, 0, 2.2), Vector3(3.7, 0, 4.5), Vector3(9.8, 0, 4.5), Vector3(6, 0, 6.8)]:
		m.clicar(p)
	m.tecla(KEY_J)
	for p in [Vector3(2.2, 0, 0), Vector3(9.8, 0, 0), Vector3(0, 0, 6.8), Vector3(12, 0, 2.2)]:
		m.clicar(p)
	m.tecla(KEY_T)
	# tocha no quarto de cima à direita; tokens no de cima à esquerda e no de baixo à direita
	m.mover(Vector3(9.75, 0, 2.25))
	m.tecla(KEY_L)
	m.mover(Vector3(9.75, 0, 6.75))
	m.tecla(KEY_N)
	m.clicar(Vector3(9.75, 0, 6.75))  # solta
	m.mover(Vector3(2.25, 0, 2.25))
	m.tecla(KEY_N)
	m.clicar(Vector3(3.75, 0, 4.5))  # abre a porta de baixo (o token vê o quarto de baixo)
	if como == "mestre":
		m.tecla(KEY_ESCAPE)  # solta o token: o mestre volta a ver tudo
	m.mover(Vector3(20, 0, 20))
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(saida)
	var vis: CamadaVisao = cena.get_node("Visao")
	print("foto: %s  névoa %s  luz pintada %s  vértices da visão %d  desenhos %d" % [saida, vis.com_nevoa, vis.com_luz, vis.poligono_visao.size(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	if OS.get_environment("DEPURAR") != "":
		for q in [Vector2(9.75, 2.25), Vector2(9.75, 4.0), Vector2(7, 1), Vector2(3, 2)]:
			print(q, " luz ", vis.nevoa.luz_em(q))
		print("grade ", vis.nevoa.origem, " ", vis.nevoa.largura, "x", vis.nevoa.altura, " passo ", vis.nevoa.passo)
		print(ed.dados.luzes)
	quit()
