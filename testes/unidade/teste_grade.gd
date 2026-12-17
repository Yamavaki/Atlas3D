extends TesteBase
## Grade: casas ↔ metros com 1 m, 1,5 m e 2 m; tokens; encaixe; distância.


func teste_casas_e_metros() -> void:
	for lado in [1.0, 1.5, 2.0]:
		var g := Grade.new(lado)
		igual(g.casa_de(Vector2(lado * 2.5, lado * 0.1)), Vector2i(2, 0), "casa do ponto (%s m)" % lado)
		perto_v2(g.centro(Vector2i(2, 4)), Vector2(2.5, 4.5) * lado, 1e-9, "centro da casa (%s m)" % lado)
		perto_v2(g.centro(Vector2i(2, 4), 2), Vector2(3, 5) * lado, 1e-9, "centro de token 2 x 2")
		igual(g.casa_de(Vector2(-0.01, -0.01)), Vector2i(-1, -1), "negativos arredondam para baixo")
	var g2 := Grade.new(1.5, Vector2(0.75, 0))
	igual(g2.casa_de(Vector2(0.8, 0)), Vector2i(0, 0), "origem deslocada")


func teste_token_ocupa_casas() -> void:
	var g := Grade.new(1.0)
	igual(g.casas_ocupadas(Vector2i(3, 3), 1).size(), 1)
	var c := g.casas_ocupadas(Vector2i(3, 3), 3)
	igual(c.size(), 9, "token Enorme ocupa 3 x 3")
	verdade(c.has(Vector2i(5, 5)) and not c.has(Vector2i(6, 6)))


func teste_encaixe() -> void:
	var g := Grade.new(1.5)
	perto_v2(g.encaixar(Vector2(1.6, 2.2)), Vector2(1.5, 1.5))
	perto_v2(g.encaixar(Vector2(1.6, 2.2), 2), Vector2(1.5, 2.25), 1e-9, "meia casa")
	perto_v2(g.encaixar_no_centro(Vector2(1.6, 2.2)), Vector2(2.25, 2.25), 1e-9, "centro da casa")
	perto_v2(g.encaixar_no_centro(Vector2(3.1, 3.0), 2), Vector2(3.0, 3.0), 1e-9, "token 2 x 2 encaixa na linha")


func teste_distancia() -> void:
	var g := Grade.new(1.5)
	igual(g.distancia_casas(Vector2i(0, 0), Vector2i(4, 0)), 4)
	igual(g.distancia_casas(Vector2i(0, 0), Vector2i(4, 4)), 4, "diagonal vale 1")
	g.regra_diagonal = "1-2-1"
	igual(g.distancia_casas(Vector2i(0, 0), Vector2i(4, 4)), 6, "diagonal alternada 1-2-1-2")
	igual(g.distancia_casas(Vector2i(0, 0), Vector2i(5, 2)), 6, "3 retas + 2 diagonais (1 + 2)")
	perto(g.metros(6), 9.0)


func teste_receita() -> void:
	var g := Grade.de_receita({"grade": {"lado_m": 2, "origem": [1, 0], "diagonal": "1-2-1"}})
	perto(g.lado_m, 2.0)
	perto_v2(g.origem, Vector2(1, 0))
	igual(g.regra_diagonal, "1-2-1")
	igual(Grade.de_receita({"grade": g.para_dicionario()}).para_dicionario(), g.para_dicionario(), "ida e volta")
