extends SceneTree
## Print do "andar" do telhado: sobrado com telhado automático, no último andar e depois Subir (PageUp).
## Uso: xvfb-run godot --path . -s res://ferramentas/foto_subir_telhado.gd -- nivel prefixo
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/subir_telhado"
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://mapas/sobrado_teste.json"), ProjectSettings.globalize_path("user://foto_st.json"))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://foto_st.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	ed.trocar_andar(1)
	ed.telhado_automatico()
	ed.ver_tudo = false
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(5, 3, 4))
	cam.giro = 210.0
	cam.inclinacao = 45.0
	cam.distancia = 22.0
	for i in 2:
		if i == 1:
			ed.trocar_andar(1)
		cam._atualizar(1.0)
		for k in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_%s_%d.png" % [pre, nivel, i])
	quit()
