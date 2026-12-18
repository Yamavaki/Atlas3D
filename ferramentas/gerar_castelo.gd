extends SceneTree
## Grava o castelo de teste da Etapa 6 em res://mapas/castelo_teste.json: pátio cercado por muralha com
## ameias, duas torres de canto com terraço e ameias, duas torres de canto com cone, portão na muralha
## de baixo e um salão com embasamento e cornija ligado a uma torre redonda alta com cone. Telhado
## automático. Montado com as mesmas funções do editor.
##   godot --headless --path . -s res://ferramentas/gerar_castelo.gd


func _initialize() -> void:
	var dados := Receita.nova("Castelo de teste", 1.0)
	dados.nome = "Etapa 6 - castelo"
	var exemplo := Receita.ler("res://mapas/sobrado_teste.json")
	if exemplo.erros.is_empty():
		dados.materiais = exemplo.dados.get("materiais", {}).duplicate(true)
	var h := Historico.new(dados)
	var AC := EdicaoParedes.ACABAMENTOS
	var cam: Array = []
	var R := 2.5
	var muralha := {"perfil": "ameia", "altura_m": 5.0, "espessura_m": 0.8}
	var torre_ameia := {"perfil": "ameia", "altura_m": 7.0, "espessura_m": 0.6,
		"acabamentos": [AC.embasamento.duplicate()]}
	var torre_cone := {"altura_m": 7.0, "espessura_m": 0.6,
		"acabamentos": [AC.embasamento.duplicate(), AC.friso.duplicate()]}
	# torres nos cantos de um pátio 20 x 20
	var cantos := [Vector2(0, 0), Vector2(20, 0), Vector2(20, 20), Vector2(0, 20)]
	for i in 4:
		var opc: Dictionary = torre_ameia if i % 2 == 0 else torre_cone
		cam = _faz(h, dados, EdicaoParedes.sala_redonda(dados, cam, cantos[i], R, opc), cam)
	# muralhas de torre a torre (pontas nos nós das torres)
	cam = _faz(h, dados, EdicaoParedes.desenhar(dados, cam, Vector2(R, 0), Vector2(20 - R, 0), muralha), cam)
	cam = _faz(h, dados, EdicaoParedes.desenhar(dados, cam, Vector2(20, R), Vector2(20, 20 - R), muralha), cam)
	cam = _faz(h, dados, EdicaoParedes.desenhar(dados, cam, Vector2(20 - R, 20), Vector2(R, 20), muralha), cam)
	cam = _faz(h, dados, EdicaoParedes.desenhar(dados, cam, Vector2(0, 20 - R), Vector2(0, R), muralha), cam)
	# portão no meio da muralha de baixo
	var A: Dictionary = Receita.resolver(dados, cam)
	var nos := Planta.pontos(A)
	for t in A.trechos:
		var a: Vector2 = nos[String(t.de)]
		var b: Vector2 = nos[String(t.para)]
		if absf(a.y) < 1e-3 and absf(b.y) < 1e-3 and float(t.get("curva_m", 0.0)) == 0.0:
			_faz(h, dados, EdicaoParedes.por_abertura(dados, cam, String(t.id), a.distance_to(b) * 0.5, "porta",
				{"largura_m": 3.0, "altura_m": 3.2, "folhas": 2}), cam)
	# salão no fundo do pátio, com torre redonda alta (cone) no canto
	var salao := {"acabamentos": [AC.embasamento.duplicate(), AC.cornija.duplicate()]}
	cam = _faz(h, dados, EdicaoParedes.sala(dados, cam, Vector2(5, 11), Vector2(15, 17), salao), cam)
	cam = _faz(h, dados, EdicaoParedes.sala_redonda(dados, cam, Vector2(17, 11), 2.0, {"altura_m": 9.0}), cam)
	A = Receita.resolver(dados, cam)
	nos = Planta.pontos(A)
	for t in A.trechos:
		var a: Vector2 = nos[String(t.de)]
		var b: Vector2 = nos[String(t.para)]
		if absf(a.y - 11) < 1e-3 and absf(b.y - 11) < 1e-3 and a.x < 15.1 and b.x < 15.1:
			_faz(h, dados, EdicaoParedes.por_abertura(dados, cam, String(t.id), a.distance_to(b) * 0.5, "porta",
				{"largura_m": 1.8, "altura_m": 2.4, "folhas": 2}), cam)
	# o pátio é descoberto; telhado automático no resto
	_faz(h, dados, EdicaoTelhado.alternar_descoberto(dados, cam, Vector2(4, 4)), cam)
	_faz(h, dados, EdicaoTelhado.automatico(dados, cam), cam)
	var c: Dictionary = Receita.resolver(dados, cam.slice(0, 2))
	var tipos: Array = c.get("telhados", [{}])[0].get("alas", []).map(func(x): return String(x.tipo))
	print("alas: ", tipos)
	var err := Receita.gravar("res://mapas/castelo_teste.json", dados)
	print("castelo_teste.json: ", "ok" if err == OK else "erro %d" % err, " · ", Receita.validar(dados).erros)
	quit()


func _faz(h: Historico, _dados: Dictionary, r: Dictionary, cam: Array) -> Array:
	if r.get("ops", []).is_empty():
		push_warning("sem efeito: %s" % r.get("nome", "?"))
		return cam
	h.exec(r.ops, r.nome)
	return r.get("andar", cam) if cam.is_empty() else cam
