extends SceneTree
## Prints da interface em vários modos (cidade_estresse), na resolução pedida.
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --resolution 1920x1080 -s res://ferramentas/foto_interface.gd -- /tmp/ui/foto [mapa]
## (troque 1920x1080 por 1366x768 para ver no notebook)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var pre: String = args[0] if args.size() > 0 else "/tmp/ui/foto"
	var mapa: String = args[1] if args.size() > 1 else "res://mapas/cidade_estresse.json"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	Receita.gravar("user://foto_interface.json", Receita.ler(mapa).dados)
	ed.arquivo = "user://foto_interface.json"
	root.add_child(cena)
	await process_frame
	await process_frame
	for m in ["parede", "telhado", "terreno", "grupos", "jogar"]:
		ed.trocar_modo(m)
		if m == "jogar":
			var ids: Array = ed.estado.tokens.keys()
			if not ids.is_empty():
				var fj: FerramentaJogo = cena.get_node("Jogo")
				fj.escolhido = String(ids[0])
				ed.ver_como_token(String(ids[0]))
				var tk: Dictionary = ed.estado.tokens[ids[0]]
				var c := ed.grade.centro(tk.casa, int(tk.tamanho))
				var cam: CameraMesa = cena.get_node("Camera")
				cam.centralizar(Vector3(c.x, float(tk.cota), c.y))
				cam.distancia = 26.0
				cam._atualizar(1.0)
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_%s.png" % [pre, m])
		var pd := cena.get_node("Painel") as PainelDesempenho
		print("%s: desenhos da interface %d" % [m, int(pd.medidas.get("desenhos_tela", -1))])
	quit()
