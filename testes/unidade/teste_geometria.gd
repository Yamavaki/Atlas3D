extends TesteBase
## Geometria 2D: os resultados têm de bater com o vetor.js do Atlas (testes/dados/vetor_atlas.json,
## gerado rodando o vetor.js no Node com as mesmas entradas).

var G: Dictionary


func _init() -> void:
	G = ler_json("res://testes/dados/vetor_atlas.json")


func _pts(a: Array) -> PackedVector2Array:
	var P := PackedVector2Array()
	for p in a:
		P.append(Vector2(p[0], p[1]))
	return P


func _iguais(obtido: PackedVector2Array, esperado: Array, msg: String) -> void:
	igual(obtido.size(), esperado.size(), msg + " (quantidade de pontos)")
	if obtido.size() != esperado.size():
		return
	var pior := 0.0
	for i in obtido.size():
		pior = maxf(pior, obtido[i].distance_to(Vector2(esperado[i][0], esperado[i][1])))
	perto(pior, 0.0, 1e-5, msg)


## O número de pontos de um arco pode diferir em 1 do Atlas (arredondamento de 32 bits num arco
## de 90° exatos); por isso aqui a conferência é da forma: cada ponto de uma cai na linha da outra.
func _mesma_linha(obtido: PackedVector2Array, esperado: Array, laco: bool, msg: String) -> void:
	var E := _pts(esperado)
	verdade(absi(obtido.size() - E.size()) <= 4, msg + " (quantidade parecida de pontos)")
	var pior := 0.0
	for p in obtido:
		pior = maxf(pior, Vetor2D.dist_poli(E, p, laco))
	for p in E:
		pior = maxf(pior, Vetor2D.dist_poli(obtido, p, laco))
	perto(pior, 0.0, 1e-2, msg)  # 1 cm: a diferença de um segmento a mais num arco pequeno


func teste_arredonda() -> void:
	_mesma_linha(Vetor2D.arredonda(_pts(G.P1), 0.5, false), G.arredonda_aberto, false, "linha aberta")
	_mesma_linha(Vetor2D.arredonda(_pts(G.Q), 0.4, true), G.arredonda_laco, true, "laço")
	_mesma_linha(Vetor2D.arredonda(_pts(G.Q), 0.0, true, PackedFloat32Array([1, 0, 0.2, 0])), G.arredonda_raios, true, "raio por canto")


func teste_fita() -> void:
	var f := Vetor2D.fita(_pts(G.P1), 0.6, false)
	_iguais(f.E, G.fita_aberta.E, "borda esquerda")
	_iguais(f.D, G.fita_aberta.D, "borda direita")
	var g := Vetor2D.fita(_pts(G.Q), 0.3, true)
	_iguais(g.E, G.fita_laco.E, "laço esquerda")
	_iguais(g.D, G.fita_laco.D, "laço direita")


func teste_medidas() -> void:
	perto(Vetor2D.comprimento(_pts(G.P1)), G.comprimento, 1e-5, "comprimento")
	perto(Vetor2D.comprimento(_pts(G.Q), true), G.comprimento_laco, 1e-5, "comprimento do laço")
	perto(Vetor2D.maior_virada(_pts(G.P1)), G.maior_virada, 1e-6, "maior virada")
	for c in G.ponto_em:
		var r := Vetor2D.ponto_em(_pts(G.P1), c.d)
		perto_v2(r.p, Vector2(c.r[0], c.r[1]), 1e-5, "ponto_em %s" % c.d)
		perto_v2(r.dir, Vector2(c.r[2], c.r[3]), 1e-5, "direção em %s" % c.d)
	for c in G.projeta:
		var r := Vetor2D.projeta(_pts(G.P1), Vector2(c.x[0], c.x[1]))
		perto(r.d, c.r.d, 1e-5, "projeta d %s" % str(c.x))
		perto(r.dist, c.r.dist, 1e-5, "projeta dist %s" % str(c.x))


func teste_dentro() -> void:
	for c in G.dentro:
		igual(Vetor2D.dentro(_pts(G.Q), Vector2(c.x[0], c.x[1])), c.r, "dentro %s" % str(c.x))


func teste_curva_e_simplifica() -> void:
	_iguais(Vetor2D.curva(_pts(G.P1), _pts(G.curva_cv)), G.curva, "curva de Bézier")
	_iguais(Vetor2D.simplifica(_pts(G.Z)), G.simplifica, "simplifica")
	var sem := Vetor2D.curva(_pts(G.P1), PackedVector2Array())
	igual(sem.size(), 5, "sem alças a linha fica igual")


func teste_area_caixa_forma() -> void:
	perto(Vetor2D.area(_pts(G.Q)), 20.0, 1e-5, "área do retângulo 5 x 4")
	var cx := Vetor2D.caixa(_pts(G.P1), 0.5)
	perto_v2(cx.position, Vector2(-0.5, -0.5))
	perto_v2(cx.end, Vector2(7.5, 8.5))
	igual(Vetor2D.forma_pontos("ret", Vector2(2, 3), Vector2(0, 0)).size(), 4)
	var circ := Vetor2D.forma_pontos("circ", Vector2.ZERO, Vector2(3, 0))
	verdade(circ.size() >= 16, "círculo com pelo menos 16 lados")
	perto(circ[0].length(), 3.0, 1e-3, "raio do círculo")


func teste_grafo_faces() -> void:
	# dois cômodos lado a lado: 4 x 3 e 2 x 3, parede do meio compartilhada, e uma parede solta
	var nos := {"a": Vector2(0, 0), "b": Vector2(4, 0), "c": Vector2(6, 0), "d": Vector2(6, 3), "e": Vector2(4, 3), "f": Vector2(0, 3), "g": Vector2(8, 5)}
	var lig := [["a", "b"], ["b", "c"], ["c", "d"], ["d", "e"], ["e", "f"], ["f", "a"], ["b", "e"], ["d", "g"]]
	var F := GrafoPlanar.faces(nos, lig)
	igual(F.size(), 2, "duas faces fechadas")
	perto(F[0].area, 12.0, 1e-5, "cômodo maior")
	perto(F[1].area, 6.0, 1e-5, "cômodo menor")
	var q := GrafoPlanar.face_do_ponto(F, Vector2(5, 1))
	perto(q.area, 6.0, 1e-5, "ponto cai no cômodo da direita")
	verdade(GrafoPlanar.face_do_ponto(F, Vector2(9, 9)).is_empty(), "ponto fora não acha cômodo")
