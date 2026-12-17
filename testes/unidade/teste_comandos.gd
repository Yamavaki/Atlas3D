extends TesteBase
## Comandos: cada operação faz e desfaz; 200 comandos aleatórios desfeitos voltam a receita byte a byte.


func _receita() -> Dictionary:
	return Receita.ler("res://mapas/sala_teste.json").dados


func teste_cria_apaga_muda_move() -> void:
	var d := _receita()
	var h := Historico.new(d)
	var antes := Receita.para_texto(d)
	h.exec([Operacoes.cria(["objetos"], {"id": "o99", "modelo": "x", "pos": [1, 0, 1]})], "pôr objeto")
	igual(d.objetos.size(), 8)
	h.exec([Operacoes.muda(d, ["objetos", "o99"], {"giro": 45, "pos": [2, 0, 2]})], "girar")
	igual(int(Receita.resolver(d, ["objetos", "o99"]).giro), 45)
	h.exec([Operacoes.muda(d, ["objetos", "o99"], {"giro": null})], "tirar giro")
	verdade(not Receita.resolver(d, ["objetos", "o99"]).has("giro"), "null apaga o campo")
	h.exec([Operacoes.move(d, ["objetos"], "o99", 0)], "mandar para trás")
	igual(d.objetos[0].id, "o99")
	h.exec([Operacoes.apaga(d, ["construcoes", "c1", "andares", "a0", "trechos"], "t3")], "apagar parede")
	igual(d.construcoes[0].andares[0].trechos.size(), 3)
	igual(h.nome_desfazer(), "apagar parede")
	for i in 5:
		h.desfazer()
	igual(Receita.para_texto(d), antes, "desfazer tudo volta ao original")
	for i in 5:
		h.refazer()
	igual(d.construcoes[0].andares[0].trechos.size(), 3, "refazer tudo")
	igual(h.passos(), Vector2i(5, 0))


func teste_lote_falho_nao_muda_nada() -> void:
	var d := _receita()
	var h := Historico.new(d)
	var antes := Receita.para_texto(d)
	var lote := h.exec([
		Operacoes.cria(["objetos"], {"id": "o50"}),
		Operacoes.cria(["objetos"], {"id": "o1"}),  # id já existe: o lote inteiro falha
	])
	verdade(lote.is_empty(), "lote recusado")
	igual(Receita.para_texto(d), antes, "o primeiro passo foi desfeito")
	igual(h.passos(), Vector2i(0, 0))


func teste_junta_arrasto() -> void:
	var d := _receita()
	var h := Historico.new(d)
	for x in [1.0, 2.0, 3.0]:
		h.exec([Operacoes.muda(d, ["objetos", "o2"], {"pos": [x, 0, 1]})], "mover", "arrasto_o2")
	igual(h.passos().x, 1, "três ajustes seguidos viram um passo")
	h.desfazer()
	perto(float(d.objetos[1].pos[0]), 0.9, 1e-9, "volta para antes do primeiro ajuste")


func teste_limite_e_refazer_some() -> void:
	var d := _receita()
	var h := Historico.new(d, 10)
	for i in 15:
		h.exec([Operacoes.muda(d, ["objetos", "o1"], {"giro": i})])
	igual(h.passos().x, 10, "guarda só os últimos 10")
	h.desfazer()
	h.exec([Operacoes.muda(d, ["objetos", "o1"], {"giro": 99})])
	igual(h.passos().y, 0, "fazer algo novo apaga o refazer")


func teste_sinal_e_alcance() -> void:
	var d := _receita()
	var h := Historico.new(d)
	var recebidos: Array = []
	h.mudou.connect(func(l, s): recebidos.append([Historico.alcance(l), s]))
	h.exec([Operacoes.muda(d, ["construcoes", "c1", "andares", "a0", "nos", "n1"], {"p": [0, 0]})])
	h.desfazer()
	igual(recebidos.size(), 2)
	igual(recebidos[0][0].secoes, ["construcoes"])
	verdade(recebidos[0][0].ids.has("c1") and recebidos[0][0].ids.has("n1"))
	igual(recebidos[1][1], -1)


func teste_lote_vai_e_volta_como_texto() -> void:
	# o lote é dado puro: pode ser gravado ou mandado pela rede e aplicado em outra cópia
	var a := _receita()
	var b := _receita()
	var h := Historico.new(a)
	var lote := h.exec([Operacoes.cria(["luzes"], {"id": "l2", "tipo": "tocha", "pos": [3, 2, 3]}), Operacoes.muda(a, ["grade"], {"lado_m": 1.0})])
	var texto := Receita.para_texto(lote.ops)
	var hb := Historico.new(b)
	hb.exec(JSON.parse_string(texto))
	igual(Receita.para_texto(b), Receita.para_texto(a), "a outra cópia ficou igual")


func teste_200_comandos_aleatorios() -> void:
	var d := _receita()
	var original := Receita.para_texto(d)
	var h := Historico.new(d, 1000)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var feitos := 0
	var tentativas := 0
	while feitos < 200 and tentativas < 2000:
		tentativas += 1
		var ops: Array = []
		match rng.randi_range(0, 5):
			0:
				ops = [Operacoes.cria(["objetos"], {"id": Receita.novo_id(d, "o"), "modelo": "teste", "pos": [rng.randf() * 10, 0, rng.randf() * 10]}, rng.randi_range(-1, d.objetos.size()))]
			1:
				if d.objetos.size() > 0:
					ops = [Operacoes.apaga(d, ["objetos"], d.objetos[rng.randi() % d.objetos.size()].id)]
			2:
				if d.objetos.size() > 0:
					ops = [Operacoes.muda(d, ["objetos", d.objetos[rng.randi() % d.objetos.size()].id], {"giro": rng.randi_range(-180, 180), "escala": [null, 0.5, 2.0][rng.randi() % 3]})]
			3:
				var nos: Array = d.construcoes[0].andares[0].nos
				ops = [Operacoes.muda(d, ["construcoes", "c1", "andares", "a0", "nos", nos[rng.randi() % nos.size()].id], {"p": [rng.randf() * 12, rng.randf() * 12]})]
			4:
				if d.objetos.size() > 1:
					ops = [Operacoes.move(d, ["objetos"], d.objetos[rng.randi() % d.objetos.size()].id, rng.randi() % d.objetos.size())]
			5:
				ops = [Operacoes.muda(d, [], {"nome": "Nome %d" % rng.randi()}), Operacoes.muda(d, ["grade"], {"lado_m": [1.0, 1.5, 2.0][rng.randi() % 3]})]
		if ops.is_empty():
			continue
		if not h.exec(ops, "aleatório %d" % feitos).is_empty():
			feitos += 1
		if rng.randf() < 0.1:
			h.desfazer()
			feitos -= 1
	igual(feitos, 200, "200 comandos guardados")
	var depois := Receita.para_texto(d)
	while h.pode_desfazer():
		h.desfazer()
	igual(Receita.para_texto(d), original, "desfazer os 200 volta byte a byte ao original")
	while h.pode_refazer():
		h.refazer()
	igual(Receita.para_texto(d), depois, "refazer os 200 chega ao mesmo resultado")
