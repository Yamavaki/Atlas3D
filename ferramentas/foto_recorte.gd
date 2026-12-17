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
	ed.estado.abrir_porta("b1", true)
	ed._bloqueios = null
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
