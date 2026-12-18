extends SceneTree
## Desenhos e triângulos da cidade de estresse (200 x 200, 140 casas) em vistas fixas, e de onde vêm:
## malhas visíveis por tipo de nó (lotes, folhas de porta, terreno, vidro...) e luzes com sombra.
##   xvfb-run godot --path . -s res://ferramentas/medir_cidade.gd -- nivel prefixo [mapa]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "baixo"
	var pre: String = args[1] if args.size() > 1 else "/tmp/cidade"
	var mapa: String = args[2] if args.size() > 2 else "res://mapas/cidade_estresse.json"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	Receita.gravar("user://medir_cidade.json", Receita.ler(mapa).dados)
	ed.arquivo = "user://medir_cidade.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	ed.trocar_modo("jogar")
	for ct in cena.find_children("*", "Control", true, false):
		(ct as Control).visible = false
	var cmr: CameraMesa = cena.get_node("Camera")
	# [centro, giro, inclinação, distância]: cidade inteira, meia cidade de lado, uma rua
	var vistas: Array = [[Vector3(100, 0, 100), 20.0, 55.0, 200.0], [Vector3(100, 0, 100), 30.0, 30.0, 110.0],
		[Vector3(100, 0, 100), 45.0, 40.0, 30.0], [Vector3(60, 0, 130), 200.0, 35.0, 18.0]]
	var i := 0
	for v in vistas:
		cmr.centralizar(v[0])
		cmr.giro = v[1]
		cmr.inclinacao = v[2]
		cmr.distancia = v[3]
		cmr._atualizar(1.0)
		for k in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_%s_%d.png" % [pre, nivel, i])
		print("%s vista %d: %d desenhos, %d triângulos, %d objetos" % [nivel, i,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])
		var tipos := _por_tipo(cena, cmr.camera)
		var resumo := {}
		for t in tipos:  # c12, o7, l3 -> c#, o#, l#
			var k := String(t)
			while k.length() > 1 and k[k.length() - 1] in "0123456789":
				k = k.left(k.length() - 1)
			resumo[k] = int(resumo.get(k, 0)) + int(tipos[t])
		print("   ", resumo)
		i += 1
	quit()


## Malhas visíveis (dentro do frustum da câmera) por tipo, contando superfícies; e luzes com sombra.
func _por_tipo(cena: Node, cam: Camera3D) -> Dictionary:
	var saida := {}
	var planos := cam.get_frustum()
	for n in cena.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree() or g.layers == 0:  # camadas 0: desenhada por um lote
			continue
		var aabb := g.global_transform * g.get_aabb()
		var dentro := true
		for p: Plane in planos:
			var c := aabb.get_support(-p.normal)
			if p.is_point_over(c):
				dentro = false
				break
		if not dentro:
			continue
		var tipo := _tipo(g)
		var sup := 1
		if g is MeshInstance3D and (g as MeshInstance3D).mesh:
			sup = (g as MeshInstance3D).mesh.get_surface_count()
		saida[tipo] = int(saida.get(tipo, 0)) + sup
	var sombras := 0
	for l in cena.find_children("*", "Light3D", true, false):
		if (l as Light3D).is_visible_in_tree() and (l as Light3D).shadow_enabled:
			sombras += 1
	saida["luzes_com_sombra"] = sombras
	return saida


func _tipo(n: Node) -> String:
	var p := n
	while p and p.get_parent() and not String(p.get_parent().name) in ["Mapa", "Lotes"]:
		p = p.get_parent()
	var nome := String(p.name) if p else String(n.name)
	return nome.get_slice("_", 0)
