extends SceneTree
## Modo Jogar na cidade de estresse: escolher um token, passar o mouse (prévia do caminho) e andar.
## Mede cada passo e os quadros seguintes (CPU, sem tela). Achar o que trava na linha principal.
##   godot --headless --path . -s res://ferramentas/medir_cidade_jogo.gd [-- token nivel]

var cena: Node
var ed: EditorCena
var fj: FerramentaJogo


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	Receita.gravar("user://medir_cidade_jogo.json", Receita.ler("res://mapas/cidade_estresse.json").dados)
	cena = load("res://cenas/editor_paredes.tscn").instantiate()
	ed = cena.get_node("Editor")
	ed.arquivo = "user://medir_cidade_jogo.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = a[1] if a.size() > 1 else "medio"
	root.add_child(cena)
	_rodar(a[0] if a.size() > 0 else "k4")


func _ms(t0: int) -> float:
	return (Time.get_ticks_usec() - t0) / 1000.0


func _quadros(n: int, nome: String) -> void:
	var tempos: Array = []
	for i in n:
		var t0 := Time.get_ticks_usec()
		await process_frame
		tempos.append(_ms(t0))
	var ordem := tempos.duplicate()
	ordem.sort()
	print("%s: %d quadros, mediana %.1f ms, pior %.1f (piores: %s)" % [nome, n, ordem[floori(n / 2.0)], ordem[-1], str(ordem.slice(-4))])


func _rodar(id: String) -> void:
	for i in 5:
		await process_frame
	fj = cena.get_node("Jogo")
	var t := Time.get_ticks_usec()
	ed.trocar_modo("jogar")
	print("trocar para Jogar: %.1f ms" % _ms(t))
	await _quadros(10, "parado sem token")
	t = Time.get_ticks_usec()
	var bl := ed.bloqueios()
	print("bloqueios: %.1f ms" % _ms(t))
	t = Time.get_ticks_usec()
	fj.escolhido = id
	ed.ver_como_token(id)
	print("escolher token: %.1f ms" % _ms(t))
	await _quadros(30, "depois de escolher")
	var tk: Dictionary = ed.estado.tokens[id]
	var cam := cena.get_node("Camera") as CameraMesa
	var c0 := ed.grade.centro(tk.casa, 1)
	for k in 6:  # mouse andando pela rua, uma casa por vez
		var casa: Vector2i = tk.casa + Vector2i(k - 3, 2)
		var p := ed.grade.centro(casa, 1)
		fj.mouse_tela = cam.camera.unproject_position(Vector3(p.x, bl.chao_em(p), p.y))
		t = Time.get_ticks_usec()
		fj._ultima_previa_ms = -100000
		fj._ao_mover()
		print("mouse em %s: %.1f ms" % [casa, _ms(t)])
		await _quadros(4, "  quadros")
	# clique onde o mouse está (a prévia já achou o caminho em outro núcleo)
	t = Time.get_ticks_usec()
	print("andar_ate (casa do mouse) ", fj.andar_ate(fj._casa, fj._cota), ": %.1f ms" % _ms(t))
	await _quadros(90, "andando")
	# clique direto numa casa sem prévia (A* na hora)
	var alvo: Vector2i = ed.estado.tokens[id].casa + Vector2i(-6, 3)
	var pa := ed.grade.centro(alvo, 1)
	t = Time.get_ticks_usec()
	print("andar_ate (sem prévia) ", fj.andar_ate(alvo, bl.chao_em(pa)), ": %.1f ms" % _ms(t))
	await _quadros(90, "andando")
	print("c0 ", c0)
	quit()
