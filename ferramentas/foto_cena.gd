extends SceneTree
## Abre uma cena, espera alguns quadros e grava um print (para conferir o visual sem abrir o editor).
##   godot --path . -s res://ferramentas/foto_cena.gd -- res://cenas/prova1_sala.tscn medio /tmp/foto.png
## Precisa de tela (no servidor: xvfb-run). Não serve no modo --headless, que não desenha nada.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var cena: String = args[0] if args.size() > 0 else "res://cenas/prova1_sala.tscn"
	var nivel: String = args[1] if args.size() > 1 else "medio"
	var saida: String = args[2] if args.size() > 2 else "user://foto.png"
	var inst: Node = load(cena).instantiate()
	for c in inst.find_children("*", "ConstrutorMapa", true, false):
		c.nivel = nivel
	root.add_child(inst)
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(saida)
	print("foto: %s (%dx%d, nível %s)" % [saida, img.get_width(), img.get_height(), nivel])
	quit()
