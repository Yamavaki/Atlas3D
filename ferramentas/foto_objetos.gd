extends SceneTree
## Os móveis próprios na sala de teste, como vieram e com a cor das partes trocada (material_asset + paleta).
##   xvfb-run godot --path . -s res://ferramentas/foto_objetos.gd -- medio /tmp/objetos


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/objetos"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	var d: Dictionary = Receita.ler("res://mapas/sala_teste.json").dados
	d.objetos = []
	var ids := Catalogo.padrao().ordem
	var x := 0.8
	var z := 2.0
	for id in ids:
		if not String(Catalogo.padrao().de(id).arquivo).begins_with("res://assets/proprios"):
			continue
		d.objetos.append({"id": "o%d" % (d.objetos.size() + 1), "asset": id, "pos": [x, 0, z]})
		x += 1.9
		if x > 9.5:
			x = 0.8
			z += 2.4
	Receita.gravar("user://foto_objetos.json", d)
	ed.arquivo = "user://foto_objetos.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(5.2, 0, 5.5))
	cam.giro = 20.0
	cam.inclinacao = 48.0
	cam.distancia = 14.0
	cam._atualizar(1.0)
	await _foto("%s_original.png" % pre)
	var todos: Array = d.objetos.map(func(o): return String(o.id))
	var cores := ["#3a7bd5", "#d53a3a", "#e0c040", "#40a040"]
	for p in 4:
		ed.aplicar(EdicaoObjetos.colorir(ed.dados, todos, p, cores[p]))
	await _foto("%s_cores.png" % pre)
	quit()


func _foto(caminho: String) -> void:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(caminho)
