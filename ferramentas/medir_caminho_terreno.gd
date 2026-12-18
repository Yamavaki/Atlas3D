extends SceneTree
## Mede o A* no relevo do terreno_teste (tempo e casas).
##   godot --headless --path . -s res://ferramentas/medir_caminho_terreno.gd


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var dados: Dictionary = Receita.ler(args[0] if args.size() > 0 else "res://mapas/terreno_teste.json").dados
	var t0 := Time.get_ticks_msec()
	var bl := Bloqueios.da_receita(dados)
	var g := Grade.de_receita(dados)
	print("bloqueios: %d ms" % (Time.get_ticks_msec() - t0))
	var pares: Array = [[Vector2(30.5, 62.5), Vector2(60.5, 50.5)], [Vector2(10.5, 10.5), Vector2(110.5, 60.5)], [Vector2(30.5, 62.5), Vector2(40.5, 120.5)]]
	if args.size() > 0:  # mapa de 200 m: de fora até dentro de cada casa, e através do rio (sem ponte)
		pares = [[Vector2(66.5, 80.5), Vector2(66.5, 64.5)], [Vector2(20.5, 20.5), Vector2(104.5, 82.5)], [Vector2(45.5, 115.5), Vector2(45.5, 103.5)], [Vector2(60.5, 100.5), Vector2(60.5, 180.5)]]
	for par in pares:
		var a := g.casa_de(par[0])
		var b := g.casa_de(par[1])
		t0 = Time.get_ticks_msec()
		var cb := bl.chao_em(g.centro(b))
		var ca := bl.chao_em(g.centro(a))
		for n in bl.niveis():  # dentro de casa: o piso mais baixo ali
			if bl.tem_piso(g.centro(b), float(n)):
				cb = float(n)
				break
		var r := Caminho.achar_andares(bl, g, a, ca, b, cb)
		print("%s -> %s: %d casas, %d ms" % [a, b, r.get("casas", []).size(), Time.get_ticks_msec() - t0])
	quit()
