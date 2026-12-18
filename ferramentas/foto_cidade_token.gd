extends SceneTree
## Token escolhido na cidade_estresse (vendo como ele), câmera perto: névoa em volta de objetos e casas.
##   xvfb-run godot --path . -s res://ferramentas/foto_cidade_token.gd -- medio /tmp/cidade k4 [giro incl dist]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/cidade"
	var quem: String = args[2] if args.size() > 2 else "k4"
	var giro := float(args[3]) if args.size() > 3 else 30.0
	var incl := float(args[4]) if args.size() > 4 else 55.0
	var dist := float(args[5]) if args.size() > 5 else 22.0
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	Receita.gravar("user://foto_cidade_token.json", Receita.ler("res://mapas/cidade_estresse.json").dados)
	ed.arquivo = "user://foto_cidade_token.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	ed.trocar_modo("jogar")
	ed.ver_como_token(quem)
	var tk: Dictionary = ed.estado.tokens[quem]
	var c := ed.grade.centro(tk.casa, int(tk.tamanho))
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(c.x, float(tk.cota), c.y))
	cam.giro = giro
	cam.inclinacao = incl
	cam.distancia = dist
	cam._atualizar(1.0)
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s.png" % pre)
	quit()
