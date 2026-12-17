extends SceneTree
## Print do modo Telhado (Y): ala escolhida com o painel, um lado virado oitão.
## Uso: xvfb-run godot --path . -s res://ferramentas/foto_modo_telhado.gd -- nivel prefixo
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/modo_telhado"
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://mapas/telhados_teste.json"), ProjectSettings.globalize_path("user://foto_mt.json"))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://foto_mt.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	ed.trocar_modo("telhado")
	var ft: FerramentaTelhado = cena.get_node("Telhado")
	var c: Dictionary = Receita.resolver(ed.dados, ed.andar.slice(0, 2))
	var t: Dictionary = c.telhados[0]
	ft.selecionado = {"telhado": String(t.id), "ala": String(t.alas[1].id)}
	var A := Telhado._ala(t.alas[1], 1, "")
	ft.alternar_oitao(EdicaoTelhado.lado_perto(A.P, Vector2(2, 12), 1.0))
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(5, 3, 6))
	cam.giro = 200.0
	cam.inclinacao = 45.0
	cam.distancia = 22.0
	cam._atualizar(1.0)
	for i in 12:
		await process_frame
	var pecas := Telhado.pecas(Receita.resolver(ed.dados, ed.andar.slice(0, 2)).telhados[0], 4)
	var alvo := Vector3(0.15, Telhado.altura_em(pecas, Vector2(0.15, 9)), 9)
	ft.mouse_tela = root.get_camera_3d().unproject_position(alvo)
	ft._ao_mover()
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s_%s.png" % [pre, nivel])
	quit()
