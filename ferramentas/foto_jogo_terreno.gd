extends SceneTree
## Etapa 7.4: token andando no relevo do terreno_teste (caminho seguindo o chão, névoa com o morro tapando).
##   xvfb-run godot --path . -s res://ferramentas/foto_jogo_terreno.gd -- medio /tmp/jogo_terreno


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/jogo_terreno"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	var lido := Receita.ler("res://mapas/terreno_teste.json")
	Receita.gravar("user://foto_jogo_terreno.json", lido.dados)
	ed.arquivo = "user://foto_jogo_terreno.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	for ct in cena.find_children("*", "Control", true, false):
		(ct as Control).visible = false  # o painel não pega o mouse simulado
	var cam: CameraMesa = cena.get_node("Camera")
	var m := MouseSimulado.new(root)
	m.tecla(KEY_T)
	var fj: FerramentaJogo = cena.get_node("Jogo")
	fj.em_outro_nucleo = false  # a foto lê o caminho logo depois do mouse
	var bl := ed.bloqueios()
	var de := ed.grade.casa_de(Vector2(30.5, 62.5))
	var t1 := Time.get_ticks_msec()
	var id := fj.por_token(de, bl.chao_em(ed.grade.centro(de)))
	print("por_token ", Time.get_ticks_msec() - t1, " ms")
	print("token ", id, " em ", de, " cota ", ed.estado.tokens[id].cota)
	var alvo := Vector2(60.5, 50.5)
	cam.centralizar(Vector3(45, 2, 56))
	cam.giro = 200.0
	cam.inclinacao = 45.0
	cam.distancia = 46.0
	cam._atualizar(1.0)
	fj.seguir_visao = false
	ed.ver_como_token("")
	await process_frame
	var cg := ed.grade.casa_de(alvo)
	var t0 := Time.get_ticks_msec()
	print("achar direto ", fj._achar(cg, bl.chao_em(ed.grade.centro(cg))).get("casas", []).size(), " ", Time.get_ticks_msec() - t0, " ms")
	t0 = Time.get_ticks_msec()
	print("alvo_terreno ", fj.alvo_terreno(root.get_viewport().get_camera_3d().unproject_position(Vector3(alvo.x, bl.chao_em(alvo), alvo.y))), " ", Time.get_ticks_msec() - t0, " ms")
	t0 = Time.get_ticks_msec()
	m.mover(Vector3(alvo.x, bl.chao_em(alvo), alvo.y))
	print("mover ", Time.get_ticks_msec() - t0, " ms casa ", fj._casa, " cota ", fj._cota)
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s_%s_caminho.png" % [pre, nivel])
	print("caminho: %d casas, cotas %.2f -> %.2f" % [fj.caminho.size(), fj.cotas[0] if not fj.cotas.is_empty() else NAN, fj.cotas[-1] if not fj.cotas.is_empty() else NAN])
	# vista do token (névoa): o morro tapa
	fj.seguir_visao = true
	ed.ver_como_token(id)
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s_%s_nevoa.png" % [pre, nivel])
	quit()
