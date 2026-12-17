extends SceneTree
## Etapa 5: recorte do foco (o que está na frente do token some em volta dele) e corte por casa.
##   godot --path . -s res://ferramentas/foto_recorte.gd -- medio /tmp/recorte
## Grava <prefixo>_sem.png (modo Parede, sem recorte), _com.png (Jogar vendo como o token no salão)
## (e _sem_baixo/_com_baixo com a câmera baixa, a parede na frente do token) e _fora.png (token fora de casa: a casa aparece inteira). Precisa de tela (no servidor: xvfb-run).


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var prefixo: String = args[1] if args.size() > 1 else "user://recorte"
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://mapas/sobrado_teste.json"), ProjectSettings.globalize_path("user://foto_recorte.json"))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://foto_recorte.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	var cam: CameraMesa = cena.get_node("Camera")
	cam.inclinacao_min = 5.0
	ed.trocar_andar(-1)
	var fj: FerramentaJogo = cena.get_node("Jogo")
	ed.trocar_modo("jogar")
	var id := fj.por_token(Vector2i(3, 4))
	ed.trocar_modo("parede")
	await _foto(cam, Vector3(3.5, 0.0, 4.5), 200.0, 38.0, 13.0, prefixo + "_sem.png")
	await _foto(cam, Vector3(3.5, 1.0, 4.5), 200.0, 20.0, 10.0, prefixo + "_sem_baixo.png")
	ed.trocar_modo("jogar")
	fj.escolhido = id
	await _foto(cam, Vector3(3.5, 0.0, 4.5), 200.0, 38.0, 13.0, prefixo + "_com.png")
	await _foto(cam, Vector3(3.5, 1.0, 4.5), 200.0, 20.0, 10.0, prefixo + "_com_baixo.png")
	# mestre sem token: o recorte segue o centro da câmera
	fj.escolhido = ""
	ed.ver_como_token("")
	ed.trocar_modo("parede")
	await _foto(cam, Vector3(3.5, 0.0, 4.5), 200.0, 30.0, 12.0, prefixo + "_mestre.png")
	ed.trocar_modo("jogar")
	fj.escolhido = id
	# clicar num degrau da escada reta: sobe por ela
	cam.centralizar(Vector3(1.5, 0.0, 5.0))
	cam.giro = 200.0
	cam.inclinacao = 45.0
	cam.distancia = 12.0
	cam._atualizar(1.0)
	await process_frame
	var c3d := root.get_viewport().get_camera_3d()
	var degrau := c3d.unproject_position(Vector3(0.65, 1.3, 5.2))
	var alvo := fj.alvo_escada(degrau)
	print("escada debaixo do mouse: ", alvo)
	if not alvo.is_empty():
		print("subiu: ", fj.andar_ate(alvo.casa, alvo.cota))
		for i in 60:
			await process_frame
		await _foto(cam, Vector3(1.5, 3.0, 4.0), 200.0, 40.0, 12.0, prefixo + "_subiu.png")
		print("token: ", ed.estado.tokens[id])
	ed.estado.abrir_porta("b1", true)
	ed._bloqueios = null
	fj.andar_ate(Vector2i(3, 4), 0.0)
	for i in 30:
		await process_frame
	fj.andar_ate(Vector2i(3, -3), 0.0)
	for i in 40:
		await process_frame
	await _foto(cam, Vector3(5.0, 1.0, 2.0), 200.0, 40.0, 24.0, prefixo + "_fora.png")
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
