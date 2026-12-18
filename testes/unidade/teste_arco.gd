extends TesteBase
## Arco de círculo da parede curva (Etapa 6.1).


func teste_reta_quando_flecha_zero() -> void:
	var a := Vector2(0, 0)
	var b := Vector2(4, 0)
	verdade(Arco.circulo(a, b, 0.0).is_empty(), "flecha 0 é reta")
	perto(Arco.comprimento(a, b, 0.0), 4.0)
	perto_v2(Arco.ponto(a, b, 0.0, 0.25), Vector2(1, 0))
	igual(Arco.pontos(a, b, 0.0).size(), 2, "reta = 2 pontos")
	perto_v2(Arco.tangente(a, b, 0.0, 0.5), Vector2(1, 0))


func teste_meio_circulo() -> void:
	var a := Vector2(0, 0)
	var b := Vector2(4, 0)
	var k := Arco.circulo(a, b, 2.0)
	perto_v2(k.centro, Vector2(2, 0), 1e-5, "centro no meio da corda")
	perto(float(k.raio), 2.0)
	perto(absf(float(k.varredura)), PI, 1e-5, "180°")
	perto(Arco.comprimento(a, b, 2.0), PI * 2.0, 1e-4, "comprimento = pi r")
	perto_v2(Arco.ponto(a, b, 2.0, 0.5), Vector2(2, 2), 1e-5, "flecha positiva = esquerda de a→b (y+)")
	perto_v2(Arco.ponto(a, b, -2.0, 0.5), Vector2(2, -2), 1e-5, "negativa = direita")
	perto(Arco.flecha_valida(a, b, 5.0), 2.0, 1e-6, "no máximo meio círculo")
	perto_v2(Arco.ponto(a, b, 9.0, 0.5), Vector2(2, 2), 1e-5, "flecha maior fica presa")


func teste_quarto_de_circulo_e_tangente() -> void:
	# quarto de círculo de raio 3 com centro na origem: de (3, 0) até (0, 3)
	var a := Vector2(3, 0)
	var b := Vector2(0, 3)
	var h := a.distance_to(b) * 0.5
	var flecha := -(3.0 - sqrt(9.0 - h * h))  # o arco passa por fora, à direita de a→b
	var k := Arco.circulo(a, b, flecha)
	perto_v2(k.centro, Vector2.ZERO, 1e-4, "centro na origem")
	perto(float(k.raio), 3.0, 1e-4)
	perto(Arco.comprimento(a, b, flecha), PI * 1.5, 1e-3, "2πr/4")
	perto_v2(Arco.tangente(a, b, flecha, 0.0), Vector2(0, 1), 1e-4, "sai de a subindo")
	perto_v2(Arco.tangente(a, b, flecha, 1.0), Vector2(-1, 0), 1e-4, "chega em b indo para a esquerda")
	perto_v2(Arco.ponto(a, b, flecha, 0.0), a, 1e-6, "começa em a")
	perto_v2(Arco.ponto(a, b, flecha, 1.0), b, 1e-4, "termina em b")


func teste_pedacinhos_pelo_angulo() -> void:
	var a := Vector2(0, 0)
	var b := Vector2(4, 0)
	var P := Arco.pontos(a, b, 2.0, 6)
	igual(P.size(), 13, "meio círculo com 6 por quarto = 12 pedaços")
	perto_v2(P[0], a, 1e-6)
	perto_v2(P[P.size() - 1], b, 1e-6, "pontas exatas")
	for p in P:
		perto(p.distance_to(Vector2(2, 0)), 2.0, 1e-4, "no círculo")
	# o mesmo ângulo num arco 10x maior tem o mesmo número de pedaços
	igual(Arco.pontos(a * 10, b * 10, 20.0, 6).size(), 13, "número de pedaços não depende do tamanho")
	# para o jogo: pedaços de até 0,5 m
	var J := Arco.pontos_por_metro(a, b, 2.0, 0.5)
	for i in J.size() - 1:
		verdade(J[i].distance_to(J[i + 1]) <= 0.5 + 1e-4, "pedaço do jogo <= 0,5 m")


func teste_arco_por_tres_pontos_e_alca() -> void:
	var a := Vector2(0, 0)
	var b := Vector2(6, 0)
	# círculo pelo ponto (1, 2): o meio do arco fica onde a flecha diz
	var f := Arco.flecha_por_ponto(a, b, Vector2(1, 2))
	var k := Arco.circulo(a, b, f)
	perto((k.centro as Vector2).distance_to(Vector2(1, 2)), float(k.raio), 1e-4, "passa pelo ponto")
	verdade(f > 0.0, "ponto à esquerda = flecha positiva")
	verdade(Arco.flecha_por_ponto(a, b, Vector2(3, -1)) < 0.0, "à direita = negativa")
	perto(Arco.flecha_por_ponto(a, b, Vector2(3, -1)), -1.0, 1e-5, "ponto no meio = a própria flecha")
	perto(Arco.flecha_pela_alca(a, b, Vector2(5, 1.5)), 1.5, 1e-6, "alça: só conta a distância da corda")
	perto(Arco.flecha_pela_alca(a, b, Vector2(3, 8)), 3.0, 1e-6, "alça presa ao meio círculo")


func teste_projeta_no_arco() -> void:
	var a := Vector2(4, 0)
	var b := Vector2(-4, 0)
	# meio círculo de cima (de a para b, à esquerda fica y-... a→b vai para -x, esquerda = (0,-1))
	var f := -4.0
	perto_v2(Arco.ponto(a, b, f, 0.5), Vector2(0, 4), 1e-5, "flecha negativa de a→b (para -x) sobe")
	var pr := Arco.projeta(a, b, f, Vector2(0, 10))
	perto(float(pr.t), 0.5, 1e-5, "projeta no meio")
	perto(float(pr.d), PI * 2.0, 1e-4, "metros desde a")
	perto(float(pr.dist), 6.0, 1e-4)
	var fora := Arco.projeta(a, b, f, Vector2(5, -3))
	perto(float(fora.t), 0.0, 1e-6, "fora do arco: a ponta mais perto")
	perto_v2(Arco.ponto_na_distancia(a, b, f, PI), Arco.ponto(a, b, f, 0.25), 1e-5, "distância ao longo do arco")
