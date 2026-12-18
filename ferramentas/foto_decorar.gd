extends SceneTree
## Espaço Decorar na sala de teste: navegador de assets embaixo, o fantasma da mesa sendo colocada e,
## depois, uma mesa escolhida com o painel de cores.
##   xvfb-run godot --path . -s res://ferramentas/foto_decorar.gd -- medio /tmp/decorar


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/decorar"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	var d: Dictionary = Receita.ler("res://mapas/sala_teste.json").dados
	d.objetos = [
		{"id": "o1", "asset": "armario", "pos": [9.75, 0, 0.75]},
		{"id": "o2", "asset": "cadeira", "pos": [3.0, 0, 6.6], "giro": 180},
		{"id": "o3", "asset": "cadeira", "pos": [3.0, 0, 3.9]},
		{"id": "o4", "asset": "tapete", "pos": [6.75, 0, 7.5], "cores": {"0": "#2e5a8c"}},
	]
	Receita.gravar("user://foto_decorar.json", d)
	ed.arquivo = "user://foto_decorar.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	ed.trocar_espaco("decorar")
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(5.2, 0, 5.2))
	cam.giro = 20.0
	cam.inclinacao = 50.0
	cam.distancia = 15.0
	cam._atualizar(1.0)
	var f: FerramentaObjetos = ed.get_node("Objetos")
	f.escolher_asset("mesa_taverna")
	f.girar(90)
	await process_frame
	var c3 := root.get_camera_3d()
	f.mouse_tela = c3.unproject_position(Vector3(3.0, 0, 5.25))
	f._ao_mover_mouse()
	for i in 30:  # miniaturas: uma por quadro
		await process_frame
	await _foto("%s_colocando.png" % pre)
	f.colocar_em(f._fantasma_pos)
	f.escolher_asset("")
	f.escolher(["o4"])
	(cena.get_node("PainelEditor") as PainelEditor).atualizar()
	await _foto("%s_escolhido.png" % pre)
	quit()


func _foto(caminho: String) -> void:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(caminho)
