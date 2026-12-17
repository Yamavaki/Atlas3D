extends RefCounted
## Sobrado de teste da Etapa 5, montado pelas mesmas funções que o editor usa:
## térreo 10 x 8 m com 3 cômodos, duas portas e dois pilares redondos segurando a varanda;
## andar de cima com mezanino (guarda-corpo em z = 3), sala de pé-direito duplo (sem piso)
## e varanda em balanço (x de 10 a 12) com guarda-corpo e porta. Escada reta do salão ao mezanino
## (por um vão no guarda-corpo) e escada caracol do cômodo do fundo ao quarto de cima.
## montar() devolve {dados, h, terreo, cima, varanda (id do trecho com a porta)}.


static func montar() -> Dictionary:
	var dados := Receita.nova("Sobrado de teste", 1.0)
	dados.nome = "Etapa 5 - sobrado com mezanino e varanda"
	var exemplo := Receita.ler("res://mapas/sala_teste.json")
	if exemplo.erros.is_empty():
		dados.materiais = exemplo.dados.get("materiais", {}).duplicate(true)
	var h := Historico.new(dados)
	var faz := func(res: Dictionary) -> Dictionary:
		h.exec(res.ops, res.nome)
		return res
	var r: Dictionary = faz.call(EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(10, 8)))
	var terreo: Array = r.andar
	faz.call(EdicaoParedes.desenhar(dados, terreo, Vector2(6, 0), Vector2(6, 8)))
	faz.call(EdicaoParedes.desenhar(dados, terreo, Vector2(6, 4), Vector2(10, 4)))
	var A: Dictionary = Receita.resolver(dados, terreo)
	var frente := EdicaoParedes.trecho_perto(A, Vector2(3.5, 0), 0.01)
	faz.call(EdicaoParedes.por_abertura(dados, terreo, frente.id, _d(A, frente.id, Vector2(3.5, 0)), "porta"))
	var lado := EdicaoParedes.trecho_perto(A, Vector2(0, 5.5), 0.01)
	faz.call(EdicaoParedes.por_abertura(dados, terreo, lado.id, _d(A, lado.id, Vector2(0, 5.5)), "janela", {"largura_m": 1.2}))
	A = Receita.resolver(dados, terreo)
	var meio := EdicaoParedes.trecho_perto(A, Vector2(6, 6.5), 0.01)
	faz.call(EdicaoParedes.por_abertura(dados, terreo, meio.id, _d(A, meio.id, Vector2(6, 6.5)), "porta"))
	for p in [Vector2(11.8, 0.2), Vector2(11.8, 3.8)]:
		faz.call(EdicaoAndares.por_pilar(dados, terreo, p, {"tam_m": 0.3, "forma": "redondo"}))
	# andar de cima: paredes de fora copiadas do térreo
	r = faz.call(EdicaoAndares.novo(dados, terreo))
	var cima: Array = r.andar
	faz.call(EdicaoParedes.desenhar(dados, cima, Vector2(6, 0), Vector2(6, 8)))
	var guarda := {"perfil": "guarda_corpo", "espessura_m": 0.1}
	faz.call(EdicaoParedes.desenhar(dados, cima, Vector2(0, 3), Vector2(6, 3), guarda))
	faz.call(EdicaoAndares.alternar_vazio(dados, cima, Vector2(3, 5.5)))
	faz.call(EdicaoParedes.desenhar_linha(dados, cima, [Vector2(10, 0), Vector2(12, 0), Vector2(12, 4), Vector2(10, 4)], false, guarda))
	A = Receita.resolver(dados, cima)
	var varanda := EdicaoParedes.trecho_perto(A, Vector2(10, 2), 0.01)
	faz.call(EdicaoParedes.por_abertura(dados, cima, varanda.id, _d(A, varanda.id, Vector2(10, 2)), "porta"))
	var fundo := EdicaoParedes.trecho_perto(A, Vector2(3, 8), 0.01)
	faz.call(EdicaoParedes.por_abertura(dados, cima, fundo.id, _d(A, fundo.id, Vector2(3, 8)), "janela", {"largura_m": 1.2}))
	# escadas: reta no salão (pé-direito duplo) chegando no mezanino por um vão no guarda-corpo,
	# e caracol no cômodo do fundo chegando no quarto de cima
	var gc := EdicaoParedes.trecho_perto(A, Vector2(0.65, 3), 0.01)
	faz.call(EdicaoParedes.por_abertura(dados, cima, gc.id, _d(A, gc.id, Vector2(0.65, 3)), "vao", {"largura_m": 1.0}))
	var reta: Dictionary = faz.call(EdicaoEscadas.por_linha(dados, terreo, [Vector2(0.65, 7.4), Vector2(0.65, 3.05)], {"largura_m": 1.0}))
	var caracol: Dictionary = faz.call(EdicaoEscadas.por_caracol(dados, terreo, Vector2(9, 6.9), {"raio_m": 0.9, "inicio_graus": 180.0}))
	return {"dados": dados, "h": h, "terreo": terreo, "cima": cima, "varanda": varanda.id,
		"reta": reta.ops[-1].item.id, "caracol": caracol.ops[-1].item.id}


## Distância do ponto ao começo (nó "de") do trecho.
static func _d(A: Dictionary, id_trecho: String, p: Vector2) -> float:
	var t: Dictionary = EdicaoParedes._trecho(A, id_trecho)
	return Planta.pontos(A)[String(t.de)].distance_to(p)
