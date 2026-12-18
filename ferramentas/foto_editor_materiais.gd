extends SceneTree
## Modo Materiais: o painel (biblioteca + editor do material) e o destaque do lado de parede sob o mouse.
##   xvfb-run godot --path . -s res://ferramentas/foto_editor_materiais.gd -- medio /tmp/editor_materiais


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/editor_materiais"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "res://mapas/sala_teste.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(5.0, 0, 5.0))
	cam.giro = 30.0
	cam.inclinacao = 40.0
	cam.distancia = 14.0
	cam._atualizar(1.0)
	ed.trocar_modo("materiais")
	var f: FerramentaMateriais = ed.get_node("Materiais")
	f.escolher_material("parede")
	ed.aplicar(EdicaoMateriais.mudar(ed.dados, "parede", {"textura": "res://assets/proprios/texturas/tijolos", "metros_por_repeticao": 1.5, "tinta": "#e8c0a0"}))
	ed.aplicar(EdicaoMateriais.mudar(ed.dados, "piso", {"textura": "res://assets/proprios/texturas/tabuas", "tinta": "#b08060"}))
	await process_frame
	# mouse no meio da parede do fundo (z = -0,15), a 1,5 m
	var c3 := get_root().get_camera_3d()
	f.mouse_tela = c3.unproject_position(Vector3(5.0, 1.5, -0.15))
	f._ao_mover()
	await _foto("%s_parede.png" % pre)
	f.mouse_tela = c3.unproject_position(Vector3(5.0, 0.0, 7.0))
	f._ao_mover()
	await _foto("%s_piso.png" % pre)
	quit()


func _foto(caminho: String) -> void:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(caminho)
