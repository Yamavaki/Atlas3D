extends SceneTree
## Modulares: balcão em L com T e cruz, e cerca com cantos curvos.
##   xvfb-run godot --path . -s res://ferramentas/foto_modulares.gd -- medio /tmp/modulares


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/modulares"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "res://mapas/sala_teste.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(6.0, 0, 6.0))
	cam.giro = 25.0
	cam.inclinacao = 50.0
	cam.distancia = 20.0
	cam._atualizar(1.0)
	ed.trocar_modo("objetos")
	var f: FerramentaObjetos = ed.get_node("Objetos")
	var g := ed.grade
	f.escolher_asset("balcao_mod")
	for c in [Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(3, 2), Vector2i(3, 3), Vector2i(4, 2), Vector2i(2, 3)]:
		var p := g.centro(c)
		f.colocar_em(Vector3(p.x, 0, p.y))
	f.escolher_asset("cerca")
	f.cantos_curvos = true
	for c in [Vector2i(0, 5), Vector2i(1, 5), Vector2i(2, 5), Vector2i(3, 5), Vector2i(3, 6), Vector2i(0, 6), Vector2i(5, 4), Vector2i(5, 5), Vector2i(6, 5)]:
		var p := g.centro(c)
		f.colocar_em(Vector3(p.x, 0, p.y))
	f.escolher_asset("")
	await _foto("%s.png" % pre)
	quit()


func _foto(caminho: String) -> void:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(caminho)
