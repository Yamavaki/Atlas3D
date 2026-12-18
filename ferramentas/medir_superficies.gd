extends SceneTree
## Mede a grade de superfícies num mapa: chãos de todas as casas, ligações e uma região inteira.
##   godot --headless --path . -s res://ferramentas/medir_superficies.gd -- res://mapas/terreno_200.json


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var arq: String = args[0] if args.size() > 0 else "res://mapas/terreno_200.json"
	var dados: Dictionary = Receita.ler(arq).dados
	var t0 := Time.get_ticks_usec()
	var bl := Bloqueios.da_receita(dados)
	var g := Grade.de_receita(dados)
	var s := Caminho.superficies(bl, g)
	var t1 := Time.get_ticks_usec()
	for j in range(s.area.position.y, s.area.end.y):
		for i in range(s.area.position.x, s.area.end.x):
			s.chaos(Vector2i(i, j))
	var t2 := Time.get_ticks_usec()
	var meio := s.area.get_center()
	var no := Superficies.SEM
	for r in 30:
		no = s.no_em(meio + Vector2i(r, 0), -INF, INF)
		if no != Superficies.SEM:
			break
	var reg := s.regiao(no)
	var t3 := Time.get_ticks_usec()
	var na_regiao := 0
	for k in s._regioes:
		na_regiao += 1 if s._regioes[k] == reg else 0
	var t4 := Time.get_ticks_usec()
	var outro := s.no_em(s.area.position + Vector2i(2, 2), -INF, INF)
	var ligados := s.ligados(no, outro)
	var t5 := Time.get_ticks_usec()
	# A*: caminho longo entre dois chãos da região grande (frio = Bloqueios novo; quente = de novo, com as
	# ligações já guardadas) e caminho para outra região (as regiões respondem na hora)
	var ini := no
	var fim := Superficies.SEM
	var fora := Superficies.SEM
	for k in s._regioes:
		var cs := Vector2i(k.x, k.y)
		if s._regioes[k] == reg and (fim == Superficies.SEM or (cs - Vector2i(ini.x, ini.y)).length_squared() > (Vector2i(fim.x, fim.y) - Vector2i(ini.x, ini.y)).length_squared()):
			fim = k
	for j in range(s.area.position.y, s.area.end.y):
		for i in range(s.area.position.x, s.area.end.x):
			var n2 := s.no_em(Vector2i(i, j), -INF, INF)
			if fora == Superficies.SEM and n2 != Superficies.SEM and s._regioes.get(n2, -1) != reg:
				fora = n2
	var y0 := float(s.chao(ini).y)
	var tf := Time.get_ticks_usec()
	var rf := Caminho.achar_andares(bl, g, Vector2i(ini.x, ini.y), y0, Vector2i(fora.x, fora.y), float(s.chao(fora).get("y", 0.0)))
	print("A* para outra região %s: %s, %.2f ms" % [fora, "achou" if not rf.is_empty() else "sem caminho", (Time.get_ticks_usec() - tf) / 1000.0])
	var b2 := Bloqueios.da_receita(dados)
	for vez in ["frio", "quente"]:
		var ta := Time.get_ticks_usec()
		var r := Caminho.achar_andares(b2, g, Vector2i(ini.x, ini.y), y0, Vector2i(fim.x, fim.y), float(s.chao(fim).y))
		print("A* %s: %d casas, %.1f ms" % [vez, r.get("casas", []).size(), (Time.get_ticks_usec() - ta) / 1000.0])
	print("área %s casas, %d chãos | montar %.1f ms | chãos %.1f ms | região %d nós %.1f ms | ligados=%s %.3f ms" % [
		s.area.size, s.calculados(), (t1 - t0) / 1000.0, (t2 - t1) / 1000.0, na_regiao, (t3 - t2) / 1000.0, ligados, (t5 - t4) / 1000.0])
	quit()
