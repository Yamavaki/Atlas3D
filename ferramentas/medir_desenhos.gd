extends SceneTree
## Mede desenhos, triângulos e tempo de quadro num mapa grande de teste (salas em grade + tochas).
##   godot --path . -s res://ferramentas/medir_desenhos.gd -- [salas_x] [salas_z] [tochas] [foto.png]
## Precisa de tela (no servidor: xvfb-run). Imprime uma linha por nível de qualidade.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nx := int(args[0]) if args.size() > 0 else 9
	var nz := int(args[1]) if args.size() > 1 else 8
	var n_tochas := int(args[2]) if args.size() > 2 else 16
	var foto: String = args[3] if args.size() > 3 else ""
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://medir_desenhos.json"
	if FileAccess.file_exists(ed.arquivo):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ed.arquivo))
	var cons: ConstrutorMapa = cena.get_node("Construtor")
	cons.nivel = "alto"
	if OS.get_environment("PEDACO") != "":
		cons.pedaco_m = float(OS.get_environment("PEDACO"))
	root.add_child(cena)
	await process_frame
	await process_frame
	ed.mudar_grade(1.0)
	var lado := 4.0
	for i in nx:
		for k in nz:
			var a := Vector2(i * lado, k * lado)
			ed.aplicar(EdicaoParedes.sala(ed.dados, ed.andar, a, a + Vector2(lado, lado)))
	var luzes: Array = []
	var passo := maxi(1, floori(float(nx * nz) / maxi(1, n_tochas)))
	var n := 0
	for s in range(0, nx * nz, passo):
		if n >= n_tochas:
			break
		var c := Vector2((s % nx) * lado + lado * 0.5, floorf(float(s) / nx) * lado + lado * 0.5)
		luzes.append({"id": "l%d" % n, "tipo": "tocha", "pos": [c.x, 2, c.y], "alcance_m": 9, "cor": "#ffad5c", "energia": 2.2})
		n += 1
	ed.dados.luzes = luzes
	cons.montar(ed.dados)
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(nx * lado * 0.5, 0, nz * lado * 0.5))
	cam.giro = 30.0
	cam.inclinacao = 50.0
	cam.distancia = 30.0
	cam._atualizar(1.0)
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var trechos := 0
	for c in ed.dados.construcoes:
		for an in c.andares:
			trechos += an.trechos.size()
	print("mapa: %d salas, %d paredes, %d tochas" % [nx * nz, trechos, luzes.size()])
	for nivel: String in ["baixo", "medio", "alto"]:
		cons.trocar_nivel(nivel)
		for i in 20:
			await process_frame
		var m := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		var objs := Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		var tris := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		var malhas := cena.find_children("*", "MeshInstance3D", true, false).size()
		print("%-6s desenhos %5d  objetos %4d  triângulos %7d  malhas %4d  cpu %.2f ms" % [nivel, m, objs, tris, malhas, RenderingServer.viewport_get_measured_render_time_cpu(vp)])
	if foto != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(foto)
	quit()
