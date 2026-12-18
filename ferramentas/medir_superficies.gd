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
	var s := Superficies.de(bl, g)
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
	print("área %s casas, %d chãos | montar %.1f ms | chãos %.1f ms | região %d nós %.1f ms | ligados=%s %.3f ms" % [
		s.area.size, s.calculados(), (t1 - t0) / 1000.0, (t2 - t1) / 1000.0, na_regiao, (t3 - t2) / 1000.0, ligados, (t5 - t4) / 1000.0])
	quit()
