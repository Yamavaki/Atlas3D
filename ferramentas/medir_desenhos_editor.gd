extends SceneTree
## Desenhos (draw calls) do editor no modo Terreno, com e sem os painéis, para separar 3D de interface.
##   xvfb-run godot --path . -s res://ferramentas/medir_desenhos_editor.gd -- baixo res://mapas/terreno_200.json


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "baixo"
	var mapa: String = args[1] if args.size() > 1 else "res://mapas/terreno_200.json"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	Receita.gravar("user://medir_desenhos.json", Receita.ler(mapa).dados)
	ed.arquivo = "user://medir_desenhos.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(100, 0, 100))
	cam.inclinacao = 50.0
	cam.distancia = 40.0
	cam._atualizar(1.0)
	ed.trocar_modo("terreno")
	await _conta("modo Terreno, tudo")
	var guardados: Array = []
	for n in cena.get_children():
		if n is CanvasLayer or n is Control:
			guardados.append([n, n.visible])
			n.visible = false
	await _conta("sem interface")
	for g in guardados:
		g[0].visible = g[1]
	var grade := cena.find_child("Grade*", true, false)
	if grade:
		grade.visible = false
		await _conta("com interface, sem grade")
	quit()


func _conta(nome: String) -> void:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var obj := Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	var tela := RenderingServer.viewport_get_render_info(root.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	print("%s: desenhos %d (interface %d), objetos %d, tris %d" % [nome, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), tela, obj, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
