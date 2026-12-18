extends SceneTree
## Modo Grupos no terreno_200: uma casa escolhida (caixa âmbar), a árvore do painel e a mesma casa
## duplicada e girada.
##   xvfb-run godot --path . -s res://ferramentas/foto_grupos.gd -- medio /tmp/grupos


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/grupos"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	Receita.gravar("user://foto_grupos.json", Receita.ler("res://mapas/terreno_200.json").dados)
	ed.arquivo = "user://foto_grupos.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	ed.trocar_modo("grupos")
	var fg: FerramentaGrupos = cena.get_node("Grupos")
	var cid := String(ed.dados.construcoes[1].id)
	fg.escolher([Grupos.raiz_de(ed.dados, cid)])
	var r := Grupos.caixa(ed.dados, fg.selecao)
	var cam: CameraMesa = cena.get_node("Camera")
	var t: Terreno = ed.construtor.terreno()
	var c := r.get_center()
	cam.centralizar(Vector3(c.x + 4.0, t.altura_em(c) if t else 0.0, c.y + 4.0))
	cam.giro = 30.0
	cam.inclinacao = 50.0
	cam.distancia = 34.0
	cam._atualizar(1.0)
	await _foto("%s_escolhida.png" % pre)
	fg.duplicar()
	fg.mover(Vector3(4, 0, 4), 30.0)
	await _foto("%s_duplicada.png" % pre)
	print("grupos: ", Grupos.lista(ed.dados).map(func(g): return g.nome), " seleção ", fg.selecao)
	quit()


func _foto(caminho: String) -> void:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(caminho)
