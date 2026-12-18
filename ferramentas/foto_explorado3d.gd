extends SceneTree
## Explorado 3D: um token ao lado da Casa 1 (terreno_200) vê a parede e o telhado; depois a visão passa para
## um token longe dali. O telhado e a parede vistos antes têm que ficar cinza (explorados), não pretos.
##   xvfb-run godot --path . -s res://ferramentas/foto_explorado3d.gd -- medio /tmp/exp3d


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/exp3d"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	Receita.gravar("user://foto_exp3d.json", Receita.ler("res://mapas/terreno_200.json").dados)
	ed.arquivo = "user://foto_exp3d.json"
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
	var perto := ed.grade.casa_de(Vector2(r.end.x + 4.0, r.get_center().y))
	var id1 := fj.por_token(perto, bl.chao_em(ed.grade.centro(perto)))
	var longe := ed.grade.casa_de(Vector2(r.end.x + 40.0, r.get_center().y + 30.0))
	var id2 := fj.por_token(longe, bl.chao_em(ed.grade.centro(longe)))
	var cam: CameraMesa = cena.get_node("Camera")
	var vis: CamadaVisao = cena.get_node("Visao")
	var n := 0
	for id in [id1, id2]:
		ed.ver_como_token(id)
		await process_frame
		cam.centralizar(Vector3(r.get_center().x, bl.chao_em(r.get_center()), r.get_center().y))
		cam.giro = 70.0
		cam.inclinacao = 45.0
		cam.distancia = 30.0
		cam._atualizar(1.0)
		for i in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_%d.png" % [pre, n])
		n += 1
	var e := vis.explorado3d
	var marcados := 0
	for b in e.bytes:
		marcados += 1 if b != 0 else 0
	print("explorado3d %d x %d x %d, marcados %d, ler o olho %.1f ms" % [e.nx, e.ny, e.nz, marcados, vis.ms_explorar])
	quit()
