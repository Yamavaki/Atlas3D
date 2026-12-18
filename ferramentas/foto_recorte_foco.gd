extends SceneTree
## Recorte só entre a câmera e o cômodo do foco (mouse do mestre), em dois cômodos da casa de teste.
##   godot --path . -s res://ferramentas/foto_recorte_foco.gd -- medio /tmp/foco
## Grava <prefixo>_<n>.png (um por ponto do mouse; a bolinha mostra onde ele está). Precisa de tela.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var prefixo: String = args[1] if args.size() > 1 else "user://foco"
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://mapas/casa_teste.json"), ProjectSettings.globalize_path("user://foto_foco.json"))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://foto_foco.json"
	var cm: ConstrutorMapa = cena.get_node("Construtor")
	cm.nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	for p in cena.find_children("*", "PainelEditor", true, false):
		(p as CanvasLayer).visible = false
	ed.trocar_modo("jogar")
	for c in cm.recorte._comodos:
		print("cômodo ", c.poli)
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(6, 0, 4.5))
	cam.giro = 30.0
	cam.inclinacao = 50.0
	cam.distancia = 20.0
	cam._atualizar(1.0)
	var bola := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.25
	sm.height = 0.5
	bola.mesh = sm
	root.add_child(bola)
	var n := 0
	for alvo in [Vector3(3, 0, 3), Vector3(9, 0, 6), Vector3(3, 0, 7), Vector3(-6, 0, -6)]:
		bola.position = alvo + Vector3(0, 0.3, 0)
		for i in 4:
			await process_frame
		root.warp_mouse(root.get_camera_3d().unproject_position(alvo))
		for i in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_%d.png" % [prefixo, n])
		print("foto ", n, " cortadas ", cm.recorte.cortadas().size())
		n += 1
	quit()
