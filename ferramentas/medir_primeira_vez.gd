extends SceneTree
## Travadas da primeira vez (shaders compilando): abre a cidade, espera, entra no Jogar e escolhe um token,
## imprimindo cada quadro. Rodar com o cache de shaders apagado (user://shader_cache) e de novo com ele.
##   xvfb-run godot --path . -s res://ferramentas/medir_primeira_vez.gd


func _initialize() -> void:
	Receita.gravar("user://primeira_vez.json", Receita.ler("res://mapas/cidade_estresse.json").dados)
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://primeira_vez.json"
	(cena.get_node("Construtor") as ConstrutorMapa).mapa_construido.connect(func(i): print("fases: ", i.fases_ms))
	var t0 := Time.get_ticks_usec()
	root.add_child(cena)
	await process_frame
	print("abrir: %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	print("assentar: ", await _quadros(20))
	ed.trocar_modo("jogar")
	print("jogar: ", await _quadros(10))
	var fj: FerramentaJogo = cena.get_node("Jogo")
	var tt := Time.get_ticks_usec()
	fj.escolhido = "k4"
	ed.ver_como_token("k4")
	print("ver_como_token: %.1f ms" % ((Time.get_ticks_usec() - tt) / 1000.0))
	print("token: ", await _quadros(30))
	quit()


func _quadros(n: int) -> Array:
	var r: Array = []
	for i in n:
		var t := Time.get_ticks_usec()
		await process_frame
		r.append(roundi((Time.get_ticks_usec() - t) / 1000.0))
	return r
