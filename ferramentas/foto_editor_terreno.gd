extends SceneTree
## Etapa 7.5: modo Terreno do editor (painel de camadas e o pincel no relevo) no terreno_teste.
##   xvfb-run godot --path . -s res://ferramentas/foto_editor_terreno.gd -- medio /tmp/editor_terreno.png


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var saida: String = args[1] if args.size() > 1 else "/tmp/editor_terreno.png"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	var lido := Receita.ler("res://mapas/terreno_teste.json")
	Receita.gravar("user://foto_editor_terreno.json", lido.dados)
	ed.arquivo = "user://foto_editor_terreno.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(70, 0, 60))
	cam.giro = 20.0
	cam.inclinacao = 50.0
	cam.distancia = 70.0
	cam._atualizar(1.0)
	ed.trocar_modo("terreno")
	var ft: FerramentaTerreno = cena.get_node("Terreno")
	ft.ferramenta = "pintar"
	ft.camada = "cm2"
	ft.raio = 6.0
	await process_frame
	var m := MouseSimulado.new(root)
	m.mover(Vector3(64, ft.terreno().altura_em(Vector2(64, 70)), 70))
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(saida)
	quit()
