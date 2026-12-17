extends SceneTree
## Etapa 5: fotos do sobrado de teste (mapas/sobrado_teste.json) no editor: por fora com os dois andares,
## térreo com o corte, andar de cima no modo Sem piso e por baixo da varanda.
##   godot --path . -s res://ferramentas/foto_andares.gd -- medio /tmp/andares
## Grava <prefixo>_fora.png, _terreo.png, _reta.png, _caracol.png, _cima.png e _varanda.png. Precisa de tela (no servidor: xvfb-run).


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var prefixo: String = args[1] if args.size() > 1 else "user://andares"
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://mapas/sobrado_teste.json"), ProjectSettings.globalize_path("user://foto_andares.json"))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://foto_andares.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	var cam: CameraMesa = cena.get_node("Camera")
	cam.inclinacao_min = 5.0
	cam.distancia_max = 60.0
	ed.trocar_andar(1)
	await _foto(cam, Vector3(7.0, 2.0, 4.0), 50.0, 30.0, 32.0, prefixo + "_fora.png")
	ed.trocar_andar(-1)
	await _foto(cam, Vector3(3.0, 0.0, 4.5), 20.0, 62.0, 26.0, prefixo + "_terreo.png")
	await _foto(cam, Vector3(1.0, 1.2, 5.0), 80.0, 32.0, 9.0, prefixo + "_reta.png")
	await _foto(cam, Vector3(9.0, 1.2, 6.9), 230.0, 30.0, 6.0, prefixo + "_caracol.png")
	ed.trocar_andar(1)
	ed.trocar_modo("vazio")
	var m := MouseSimulado.new(root)
	await _foto(cam, Vector3(3.0, 3.0, 4.5), 20.0, 62.0, 26.0, "", false)
	m.mover(Vector3(8, 3, 6))
	await _foto(cam, Vector3(3.0, 3.0, 4.5), 20.0, 62.0, 26.0, prefixo + "_cima.png")
	ed.trocar_modo("parede")
	await _foto(cam, Vector3(10.5, 2.2, 2.0), 75.0, 10.0, 11.0, prefixo + "_varanda.png")
	quit()


func _foto(cam: CameraMesa, alvo: Vector3, giro: float, incl: float, dist: float, saida: String, gravar := true) -> void:
	cam.centralizar(alvo)
	cam.giro = giro
	cam.inclinacao = incl
	cam.distancia = dist
	cam._atualizar(1.0)
	for i in 12:
		await process_frame
	cam._atualizar(1.0)
	await RenderingServer.frame_post_draw
	if gravar:
		root.get_texture().get_image().save_png(saida)
		print("foto: ", saida)
