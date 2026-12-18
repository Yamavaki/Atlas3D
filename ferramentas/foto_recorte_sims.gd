extends SceneTree
## Recorte das paredes como no The Sims, visto pelo mestre (sem token) de dois lados da casa.
##   godot --path . -s res://ferramentas/foto_recorte_sims.gd -- medio /tmp/sims
## Grava <prefixo>_a.png e _b.png (câmera girada 180°). Precisa de tela (no servidor: xvfb-run).


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var prefixo: String = args[1] if args.size() > 1 else "user://sims"
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://mapas/casa_teste.json"), ProjectSettings.globalize_path("user://foto_sims.json"))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://foto_sims.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	var painel := cena.find_children("*", "PainelEditor", true, false)
	for p in painel:
		(p as CanvasLayer).visible = false
	var cam: CameraMesa = cena.get_node("Camera")
	await _foto(cam, Vector3(6, 0, 4.5), 30.0, 50.0, 20.0, prefixo + "_a.png")
	await _foto(cam, Vector3(6, 0, 4.5), 210.0, 50.0, 20.0, prefixo + "_b.png")
	quit()


func _foto(cam: CameraMesa, alvo: Vector3, giro: float, incl: float, dist: float, saida: String) -> void:
	cam.centralizar(alvo)
	cam.giro = giro
	cam.inclinacao = incl
	cam.distancia = dist
	cam._atualizar(1.0)
	for i in 12:
		await process_frame
	cam._atualizar(1.0)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(saida)
	print("foto: ", saida)
