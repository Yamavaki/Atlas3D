extends SceneTree
## Mede (sem tela) o token parado e andando dentro da Casa 1 do terreno_200: quantas vezes a visão e o
## corte são refeitos por quadro e quanto custa cada quadro (CPU). Achar trabalho repetido a cada quadro.
##   godot --headless --path . -s res://ferramentas/medir_casa.gd [-- x z cota dz [prefixo das fotos, com tela]]

var cena: Node
var ed: EditorCena
var cm: ConstrutorMapa
var cv: CamadaVisao


func _initialize() -> void:
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://mapas/terreno_200.json"), ProjectSettings.globalize_path("user://medir_casa.json"))
	cena = load("res://cenas/editor_paredes.tscn").instantiate()
	ed = cena.get_node("Editor")
	ed.arquivo = "user://medir_casa.json"
	cm = cena.get_node("Construtor")
	cm.nivel = "medio"
	root.add_child(cena)
	_rodar()


func _quadros(n: int, nome: String) -> void:
	var r0 := cv.refeitas
	var tempos: Array = []
	for i in n:
		var t0 := Time.get_ticks_usec()
		await process_frame
		tempos.append((Time.get_ticks_usec() - t0) / 1000.0)
	tempos.sort()
	print("%s: %d quadros, refeitas %d, mediana %.1f ms, pior %.1f" % [nome, n, cv.refeitas - r0, tempos[floori(n / 2.0)], tempos[-1]])


## Com tela e um 5º argumento (prefixo): grava <prefixo>_<nome>.png (prova de que a névoa seguiu o token).
func _foto(a: PackedStringArray, nome: String) -> void:
	if a.size() < 5 or DisplayServer.get_name() == "headless":
		return
	var cam := cena.get_node("Camera") as CameraMesa
	var tk: Dictionary = ed.estado.tokens[ed.ver_como]
	var c := ed.grade.centro(tk.casa, 1)
	cam.distancia = 22.0
	cam.centralizar(Vector3(c.x, float(tk.cota), c.y))
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s_%s.png" % [a[4], nome])


func _rodar() -> void:
	for i in 5:
		await process_frame
	cv = cena.find_children("*", "CamadaVisao", true, false)[0]
	ed.trocar_modo("jogar")
	var fj: FerramentaJogo = cena.get_node("Jogo")
	var bl := ed.bloqueios()
	# argumentos: x z cota (dentro) e dz (para sair); padrão Casa 1
	var a := OS.get_cmdline_user_args()
	var px := float(a[0]) if a.size() > 0 else 66.0
	var pz := float(a[1]) if a.size() > 1 else 65.0
	var cota := float(a[2]) if a.size() > 2 else -0.79
	var dz := float(a[3]) if a.size() > 3 else 7.0
	var dentro := ed.grade.casa_de(Vector2(px, pz))
	var id := fj.por_token(dentro, cota)
	print("token ", id, " em ", dentro, " estado ", ed.estado.tokens.get(id))
	ed.ver_como_token(id)
	await _quadros(30, "parado dentro")
	var fora := ed.grade.casa_de(Vector2(px, pz + dz))
	var p := ed.grade.centro(fora, 1)
	print("terreno fora ", bl.terreno.altura_em(p))
	print("andar_ate fora ", fj.andar_ate(fora, bl.terreno.altura_em(p)))
	await _quadros(120, "andando para fora")
	await _foto(a, "fora")
	await _quadros(30, "parado fora")
	print("andar_ate dentro ", fj.andar_ate(dentro, cota))
	await _quadros(120, "andando para dentro")
	await _foto(a, "dentro")
	await _quadros(30, "parado dentro de novo")
	quit()
