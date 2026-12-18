extends SceneTree
## Materiais das estruturas (M1): a sala de teste como veio e com textura trocada, girada, repetida e com a
## cor mexida (matiz, saturação, contraste, tinta), tudo pelo EdicaoMateriais (sem refazer malha).
##   xvfb-run godot --path . -s res://ferramentas/foto_materiais.gd -- medio /tmp/materiais


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/materiais"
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
	cam.distancia = 13.0
	cam._atualizar(1.0)
	await _foto("%s_original.png" % pre)
	ed.aplicar(EdicaoMateriais.mudar(ed.dados, "parede", {"textura": "res://assets/proprios/texturas/tijolos", "metros_por_repeticao": 1.5, "giro": 0.0, "tinta": "#e0b090"}))
	ed.aplicar(EdicaoMateriais.mudar(ed.dados, "piso", {"textura": "res://assets/proprios/texturas/tabuas", "giro": 45.0, "repeticao": [2.0, 1.0], "matiz": 30.0, "saturacao": 1.4, "contraste": 1.3}))
	await _foto("%s_trocado.png" % pre)
	ed.aplicar(EdicaoMateriais.mudar(ed.dados, "parede", {"giro": 90.0, "saturacao": 0.0, "brilho": 0.2, "cor2": "#4060c0"}))
	await _foto("%s_ajustes.png" % pre)
	quit()


func _foto(caminho: String) -> void:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(caminho)
