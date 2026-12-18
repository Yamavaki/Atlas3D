extends SceneTree
## Etapa 3: casa com portas e janelas postas pelo mouse, uma porta aberta, um token e o caminho dele.
##   godot --path . -s res://ferramentas/foto_mesa.gd -- medio /tmp/mesa.png
## Precisa de tela (no servidor: xvfb-run).


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var saida: String = args[1] if args.size() > 1 else "user://foto_mesa.png"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://foto_mesa.json"
	if FileAccess.file_exists(ed.arquivo):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ed.arquivo))
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(2.5, 0, 5.5))  # casa à direita: o painel cobre o canto de baixo à esquerda
	cam.giro = 20.0
	cam.inclinacao = 58.0
	cam.distancia = 20.0
	cam._atualizar(1.0)
	await process_frame
	var m := MouseSimulado.new(root)
	# casa de 4 cômodos (grade 1,5 m)
	m.tecla(KEY_R)
	m.arrastar(Vector3(0, 0, 0), Vector3(12, 0, 9))
	m.tecla(KEY_P)
	m.clicar(Vector3(6, 0, 0))
	m.clicar(Vector3(6, 0, 9))
	m.tecla(KEY_ESCAPE)
	m.clicar(Vector3(0, 0, 4.5))
	m.clicar(Vector3(12, 0, 4.5))
	m.tecla(KEY_ESCAPE)
	# portas entre os cômodos e janelas nas paredes de fora
	var fa: FerramentaAberturas = cena.get_node("Aberturas")
	m.tecla(KEY_O)
	for p in [Vector3(6, 0, 2.2), Vector3(3.7, 0, 4.5), Vector3(9.8, 0, 4.5), Vector3(6, 0, 6.8)]:
		m.clicar(p)
	fa.escolher_modelo(1)  # porta dupla na entrada
	m.clicar(Vector3(3.7, 0, 9))
	m.tecla(KEY_J)
	for p in [Vector3(2.2, 0, 0), Vector3(0, 0, 6.8), Vector3(12, 0, 2.2), Vector3(9.8, 0, 9)]:
		m.clicar(p)
	fa.escolher_modelo(1)  # janela dupla
	m.clicar(Vector3(9, 0, 0))
	m.tecla(KEY_B)
	m.clicar(Vector3(12, 0, 6.8))
	# jogar: token no quarto de cima à esquerda, abre a porta do meio e mostra o caminho até o outro quarto
	m.tecla(KEY_T)
	m.mover(Vector3(2.25, 0, 2.25))
	m.tecla(KEY_N)
	m.mover(Vector3(3.75, 0, 6.75))
	m.tecla(KEY_N)
	m.clicar(Vector3(3.75, 0, 6.75))  # solta o segundo (o token novo já vem escolhido)
	m.clicar(Vector3(2.25, 0, 2.25))  # escolhe o primeiro
	m.clicar(Vector3(6, 0, 2.25))  # abre a porta do meio
	m.clicar(Vector3(3.75, 0, 4.5))  # e a de baixo
	m.mover(Vector3(9.75, 0, 2.25))
	for i in 60:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(saida)
	var A: Dictionary = Receita.resolver(ed.dados, ed.andar)
	var fj: FerramentaJogo = cena.get_node("Jogo")
	fj.em_outro_nucleo = false  # a foto lê o caminho logo depois do mouse
	print("foto: %s  paredes %d  aberturas %d  tokens %d  caminho %d casas  desenhos %d" % [saida, A.trechos.size(), A.aberturas.size(), ed.estado.tokens.size(), Caminho.casas(ed.grade, fj.caminho), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	quit()
