extends SceneTree
## Modo Espalhar: grama, flores e pedras espalhadas em volta da sala de teste, o pincel e o painel.
##   xvfb-run godot --path . -s res://ferramentas/foto_espalhar.gd -- medio /tmp/espalhar


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/espalhar"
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
	cam.inclinacao = 45.0
	cam.distancia = 18.0
	cam._atualizar(1.0)
	ed.trocar_modo("espalhar")
	var f: FerramentaEspalhar = ed.get_node("Espalhar")
	for id in ["tufo_grama", "flores", "pedra_baixa"]:
		f.alternar_asset(id)
	f.mudar_peso("tufo_grama", 6.0)
	f.raio = 4.0
	f.densidade = 3.0
	f.comecar_traco(Vector2(5, 5))
	for p in [Vector2(9, 5), Vector2(12, 8), Vector2(5, 11), Vector2(1, 8), Vector2(-1, 3), Vector2(3, 0), Vector2(9, 0)]:
		f.tocar(p)
	f.fim_traco()
	var c3 := get_root().get_camera_3d()
	f.mouse_tela = c3.unproject_position(Vector3(12.0, 0.0, 3.0))
	f._mouse = Vector2(12, 3)
	f._refazer_previa()
	(cena.get_node("PainelEditor") as PainelEditor).atualizar()
	await _foto("%s.png" % pre)
	quit()


func _foto(caminho: String) -> void:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(caminho)
