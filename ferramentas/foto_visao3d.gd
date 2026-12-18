extends SceneTree
## Visão 3D do token no terreno_200: token do lado de fora da Casa 1, vendo como ele (névoa), duas vistas.
##   xvfb-run godot --path . -s res://ferramentas/foto_visao3d.gd -- medio /tmp/visao3d


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/visao3d"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	Receita.gravar("user://foto_visao3d.json", Receita.ler("res://mapas/terreno_200.json").dados)
	ed.arquivo = "user://foto_visao3d.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	ed.trocar_modo("jogar")
	var fj: FerramentaJogo = cena.get_node("Jogo")
	var bl := ed.bloqueios()
	var c1: Dictionary = ed.dados.construcoes[0]
	var poli: PackedVector2Array = Construcoes.pegada(c1)[0]
	var r := Rect2(poli[0], Vector2.ZERO)
	for p in poli:
		r = r.expand(p)
	var casa := ed.grade.casa_de(Vector2(r.end.x + 4.0, r.get_center().y))
	var id := fj.por_token(casa, bl.chao_em(ed.grade.centro(casa)))
	ed.ver_como_token(id)
	var cam: CameraMesa = cena.get_node("Camera")
	var n := 0
	for v in [[90.0, 40.0, 26.0], [45.0, 65.0, 34.0]]:
		cam.centralizar(Vector3(r.get_center().x, bl.chao_em(r.get_center()), r.get_center().y))
		cam.giro = v[0]
		cam.inclinacao = v[1]
		cam.distancia = v[2]
		cam._atualizar(1.0)
		for i in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_%d.png" % [pre, n])
		n += 1
	print("token ", id, " em ", casa, " casa ", r)
	quit()
