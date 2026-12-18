extends SceneTree
## Mede quanto custa um toque do pincel do terreno (pintar e subir) no mapa dado.
##   godot --headless --path . -s res://ferramentas/medir_pincel.gd -- res://mapas/terreno_200.json


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mapa: String = args[0] if args.size() > 0 else "res://mapas/terreno_200.json"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	var lido := Receita.ler(mapa)
	Receita.gravar("user://medir_pincel.json", lido.dados)
	ed.arquivo = "user://medir_pincel.json"
	root.add_child(cena)
	await process_frame
	await process_frame
	ed.trocar_modo("terreno")
	var ft: FerramentaTerreno = cena.get_node("Terreno")
	var t := ft.terreno()
	var cm := String(t.camadas[1].get("id", "")) if t.camadas.size() > 1 else ""
	print("camadas ", t.camadas.size(), " pincel ", cm)
	for f in ["pintar", "subir"]:
		ft.ferramenta = f
		ft.camada = cm
		ft.raio = 6.0
		var p := Vector2(60, 60)
		ft.comecar_traco(p)
		await process_frame
		var tot := 0
		for i in 10:
			p += Vector2(1.5, 0.7)
			var t0 := Time.get_ticks_usec()
			ft.tocar(p)
			var t1 := Time.get_ticks_usec()
			await process_frame
			var t2 := Time.get_ticks_usec()
			tot += t1 - t0
			if i < 3:
				print("%s toque %d: %.1f ms (quadro seguinte %.1f ms)" % [f, i, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0])
		ft.fim_traco()
		print("%s média %.1f ms" % [f, tot / 10000.0])
	# partes
	var d := ed.dados
	var a := Time.get_ticks_usec()
	for i in 5: Terreno.de(d)
	print("Terreno.de %.1f ms" % ((Time.get_ticks_usec() - a) / 5000.0))
	a = Time.get_ticks_usec()
	for i in 5: EdicaoTerreno.pintar(d, cm, Vector2(80, 80), 6.0, 0.5, false)
	print("EdicaoTerreno.pintar %.1f ms" % ((Time.get_ticks_usec() - a) / 5000.0))
	t = Terreno.de(d)
	a = Time.get_ticks_usec()
	for i in 3: MalhaTerreno.pedaco(t, Vector2i(1, 1), t.area(), 1)
	print("MalhaTerreno.pedaco %.1f ms" % ((Time.get_ticks_usec() - a) / 3000.0))
	quit()
