extends SceneTree
## Etapa 5, parte 3: prints dos telhados (vitrine e sobrado).
##   godot --path . -s res://ferramentas/foto_telhado.gd -- medio /tmp/telhado
## Grava <prefixo>_vitrine.png, _vitrine2.png (outro lado), _sobrado.png e _sobrado_dentro.png (token dentro:
## o telhado some). Precisa de tela (no servidor: xvfb-run).


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var prefixo: String = args[1] if args.size() > 1 else "user://telhado"
	for mapa in ["telhados_teste", "sobrado_teste"]:
		DirAccess.copy_absolute(ProjectSettings.globalize_path("res://mapas/%s.json" % mapa), ProjectSettings.globalize_path("user://foto_%s.json" % mapa))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://foto_telhados_teste.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	var cam: CameraMesa = cena.get_node("Camera")
	cam.inclinacao_min = 5.0
	ed.recorte = false
	ed.ver_tudo = true
	await _foto(cam, Vector3(20, 0, 20), 215.0, 42.0, 52.0, prefixo + "_vitrine.png")
	await _foto(cam, Vector3(20, 0, 20), 35.0, 35.0, 52.0, prefixo + "_vitrine2.png")
	await _foto(cam, Vector3(5, 0, 6), 200.0, 30.0, 18.0, prefixo + "_L.png")
	_abrir(ed, "user://foto_sobrado_teste.json")
	await process_frame
	await process_frame
	ed.ver_tudo = true
	await _foto(cam, Vector3(5, 3, 4), 210.0, 35.0, 24.0, prefixo + "_sobrado.png")
	var fj: FerramentaJogo = cena.get_node("Jogo")
	ed.trocar_modo("jogar")
	var id := fj.por_token(Vector2i(3, 4))
	fj.escolhido = id
	ed.recorte = true
	await _foto(cam, Vector3(5, 0, 4), 210.0, 45.0, 20.0, prefixo + "_sobrado_dentro.png")
	quit()


func _abrir(ed: EditorCena, arq: String) -> void:
	ed.arquivo = arq
	ed.abrir()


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
