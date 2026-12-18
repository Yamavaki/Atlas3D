extends SceneTree
## Print dos detalhes do telhado: água-furtada com janela, lanternim (saia de vidro), chaminé, furo e estufa de vidro.
## Uso: xvfb-run godot --path . -s res://ferramentas/foto_detalhes_telhado.gd -- nivel prefixo
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/detalhes_telhado"
	var dados := Receita.nova("Detalhes do telhado", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(12, 7))
	h.exec(r.ops, r.nome)
	var cam_a: Array = r.andar
	var ra := EdicaoTelhado.automatico(dados, cam_a)
	h.exec(ra.ops, ra.nome)
	var c: Dictionary = Receita.resolver(dados, cam_a.slice(0, 2))
	var tid := String(c.telhados[0].id)
	var aid := String(c.telhados[0].alas[0].id)
	var A := Telhado._ala(c.telhados[0].alas[0], 1, "")
	var lado := EdicaoTelhado.lado_perto(A.P, Vector2(6, 7), 0.5)
	for t in [0.28, 0.72]:
		var rf := EdicaoTelhado.agua_furtada(dados, cam_a, tid, aid, lado, t)
		h.exec(rf.ops, rf.nome)
	var rl := EdicaoTelhado.lanternim(dados, cam_a, tid, aid)
	h.exec(rl.ops, rl.nome)
	var rc := EdicaoTelhado.chamine(dados, cam_a, tid, Vector2(2.2, 2.0))
	h.exec(rc.ops, rc.nome)
	var rfu := EdicaoTelhado.furo(dados, cam_a, tid, Vector2(9.5, 5.2), 1.2)
	h.exec(rfu.ops, rfu.nome)
	# estufa de vidro ao lado
	var r2 := EdicaoParedes.sala(dados, [], Vector2(14, 1), Vector2(19, 5))
	h.exec(r2.ops, r2.nome)
	var ra2 := EdicaoTelhado.automatico(dados, r2.andar, {"tipo": "duas"})
	h.exec(ra2.ops, ra2.nome)
	var c2: Dictionary = Receita.resolver(dados, r2.andar.slice(0, 2))
	var rv := EdicaoTelhado.mudar_ala_a_mao(dados, r2.andar, String(c2.telhados[0].id), String(c2.telhados[0].alas[0].id), {"material": "vidro"})
	h.exec(rv.ops, rv.nome)
	Receita.gravar("user://foto_det.json", dados)
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://foto_det.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	ed.ver_tudo = true
	ed._atualizar_corte()
	for ct in cena.find_children("*", "Control", true, false):
		(ct as Control).visible = false
	var cam: CameraMesa = cena.get_node("Camera")
	var i := 0
	# [centro, giro, inclinação, distância]: duas vistas gerais e dois closes (furo e lanternim)
	for v in [[Vector3(9, 2, 4), 200.0, 38.0, 20.0], [Vector3(9, 2, 4), 20.0, 38.0, 20.0],
			[Vector3(9.5, 4, 5.2), 20.0, 45.0, 7.0], [Vector3(6, 5, 3.5), 15.0, 25.0, 9.0], [Vector3(8.6, 3.4, 7.0), 10.0, 12.0, 5.0]]:
		cam.centralizar(v[0])
		cam.giro = v[1]
		cam.inclinacao = v[2]
		cam.distancia = v[3]
		cam._atualizar(1.0)
		for k in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_%s_%d.png" % [pre, nivel, i])
		i += 1
	quit()
