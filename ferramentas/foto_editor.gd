extends SceneTree
## Desenha uma casa de 4 cômodos no editor de paredes com mouse simulado e grava um print.
##   godot --path . -s res://ferramentas/foto_editor.gd -- baixo /tmp/editor.png
## Precisa de tela (no servidor: xvfb-run).


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var saida: String = args[1] if args.size() > 1 else "user://foto_editor.png"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://foto_editor.json"
	if FileAccess.file_exists(ed.arquivo):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ed.arquivo))
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(4.5, 0, 6.5))
	cam.giro = 25.0
	cam.inclinacao = 62.0
	cam.distancia = 23.0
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
	# diagonal num dos quartos e uma parede sendo desenhada (prévia com medida)
	m.clicar(Vector3(6, 0, 4.5))
	m.clicar(Vector3(10.5, 0, 9))
	m.tecla(KEY_ESCAPE)
	m.clicar(Vector3(0, 0, 1.5))
	m.mover(Vector3(4.4, 0, 1.6))
	var lista := []
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(saida)
	var A: Dictionary = Receita.resolver(ed.dados, ed.andar)
	print("foto: %s  paredes %d  cômodos %d  desenhos %d" % [saida, A.trechos.size(), Planta.do_andar(A).comodos.size(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	quit()
