extends TesteBase
## Etapa 8B B5: formas que barram o token e formas onde se sobe (OcupacaoFormas + Bloqueios).


func _forma(id: String, pos: Vector3, pecas: Array, barra := "", giro := 0.0) -> Dictionary:
	var f := {"id": id, "pos": [pos.x, pos.y, pos.z], "pecas": pecas}
	if barra != "":
		f["barra"] = barra
	if giro != 0.0:
		f["giro"] = [0, giro, 0]
	return f


func _bl(formas: Array) -> Bloqueios:
	return Bloqueios.da_receita({"formas": formas})


func teste_plataforma_baixa_vira_chao() -> void:
	var bl := _bl([_forma("f1", Vector3(5, 0, 5), [{"id": "a", "tipo": "caixa", "tam": [2, 0.4, 2], "pos": [0, 0.2, 0]}])])
	igual(bl.segmentos.size(), 0, "não barra")
	var t := bl.topos_em(Vector2(5.2, 4.7))
	igual(t.size(), 1, "um tampo")
	perto(float(t[0].y), 0.4, 0.051, "na altura do topo")
	igual(String(t[0].id), "f1", "da forma")
	igual(bl.topos_em(Vector2(6.3, 5)).size(), 0, "fora da caixa não")


func teste_coluna_alta_barra() -> void:
	var bl := _bl([_forma("f1", Vector3(5, 0, 5), [{"id": "a", "tipo": "caixa", "tam": [1, 3, 1], "pos": [0, 1.5, 0]}])])
	igual(bl.topos.size(), 0, "não é chão")
	igual(bl.segmentos.size(), 4, "quatro bordas juntadas")
	verdade(bl.cruza(Vector2(3, 5), Vector2(7, 5)), "barra o caminho")
	verdade(not bl.cruza(Vector2(3, 6), Vector2(7, 6)), "ao lado passa")
	verdade(bl.cruza(Vector2(3, 5), Vector2(7, 5), Bloqueios.VISAO), "tapa a visão")
	perto(float(bl.segmentos[0].y1), 3.0, 0.11, "até o topo")


func teste_arco_deixa_passar() -> void:
	var arco := _forma("arco", Vector3(10, 0, 10), [
		{"id": "a", "tipo": "caixa", "tam": [4, 3, 0.6], "pos": [0, 1.5, 0]},
		{"id": "b", "tipo": "caixa", "tam": [1.6, 2.2, 1], "pos": [0, 1.1, 0], "op": "subtrair"}])
	var bl := _bl([arco])
	verdade(not bl.cruza(Vector2(10, 8), Vector2(10, 12)), "passa debaixo do arco")
	verdade(bl.cruza(Vector2(11.5, 8), Vector2(11.5, 12)), "a parede do lado barra")
	# girado 90°: o arco fica no eixo x
	arco["giro"] = [0, 90, 0]
	var bl2 := _bl([arco])
	verdade(not bl2.cruza(Vector2(8, 10), Vector2(12, 10)), "girado: passa em x")
	verdade(bl2.cruza(Vector2(8, 11.5), Vector2(12, 11.5)), "girado: barra do lado")
	verdade(OcupacaoFormas.da_forma(arco) == OcupacaoFormas.da_forma(_forma("x", Vector3.ZERO, arco.pecas)), "girar em y e mover usam o cache")


func teste_modos() -> void:
	var torre := [{"id": "a", "tipo": "cilindro", "raio": 1.0, "altura": 2.0, "pos": [0, 1, 0]}]
	igual(_bl([_forma("f", Vector3(0, 0, 0), torre, "nada")]).segmentos.size(), 0, "nada não barra")
	var sobe := _bl([_forma("f", Vector3(0, 0, 0), torre, "sobe")])
	igual(sobe.segmentos.size(), 0, "sobe: alto também é chão")
	perto(float(sobe.topos_em(Vector2(0.1, 0.1))[0].y), 2.0, 0.051, "topo em 2 m")
	var baixa := [{"id": "a", "tipo": "caixa", "tam": [2, 0.3, 2], "pos": [0, 0.15, 0]}]
	verdade(_bl([_forma("f", Vector3(0, 0, 0), baixa, "barra")]).cruza(Vector2(-2, 0), Vector2(2, 0)), "barra: baixo também barra")
	igual(_bl([_forma("f", Vector3(0, 0, 0), torre)]).topos.size(), 0, "auto: torre de 2 m barra")
	verdade(_bl([_forma("f", Vector3(0, 0, 0), torre)]).cruza(Vector2(-2, 0), Vector2(2, 0)), "auto: torre barra")


func teste_viga_alta_nao_barra_e_mesa_tapa_embaixo() -> void:
	# viga a 2,5 m: passa por baixo
	var viga := [{"id": "a", "tipo": "caixa", "tam": [4, 0.3, 0.3], "pos": [0, 2.5, 0]}, {"id": "b", "tipo": "caixa", "tam": [0.3, 0.2, 0.3], "pos": [3, 0.1, 0]}]
	verdade(not _bl([_forma("f", Vector3(0, 0, 0), viga)]).cruza(Vector2(0, -2), Vector2(0, 2)), "debaixo da viga passa")
	# esfera e torno com perfil
	var torno := [{"id": "a", "tipo": "torno", "perfil": {"curvas": [{"pontos": [[0, 0], [0.5, 0], [0.5, 0.3], [0, 0.3]], "fechado": true}]}}]
	var bl := _bl([_forma("f", Vector3(0, 0, 0), torno)])
	perto(float(bl.topos_em(Vector2(0.1, 0))[0].y), 0.3, 0.051, "torno baixo vira chão")
	var esfera := [{"id": "a", "tipo": "esfera", "raio": 1.0, "pos": [0, 1, 0]}]
	verdade(_bl([_forma("f", Vector3(0, 0, 0), esfera)]).cruza(Vector2(-2, 0), Vector2(2, 0)), "esfera barra")


func teste_com_objetos_troca_formas() -> void:
	var d := {"formas": [_forma("f1", Vector3(5, 0, 5), [{"id": "a", "tipo": "caixa", "tam": [1, 3, 1], "pos": [0, 1.5, 0]}])]}
	var bl := Bloqueios.da_receita(d)
	d.formas[0].pos = [9, 0, 5]
	var novo := bl.com_objetos(d)
	verdade(bl.cruza(Vector2(3, 5), Vector2(7, 5)), "o de antes não muda")
	verdade(not novo.cruza(Vector2(3, 5), Vector2(7, 5)), "saiu de lá")
	verdade(novo.cruza(Vector2(7, 5), Vector2(11, 5)), "barra no lugar novo")
	verdade((novo.get_meta("caixa_mudou") as Rect2).has_point(Vector2(5, 5)), "caixa do que mudou")


func teste_custo() -> void:
	var pecas: Array = [{"id": "a", "tipo": "caixa", "tam": [6, 4, 6], "pos": [0, 2, 0]}]
	for i in 30:
		pecas.append({"id": "s%d" % i, "tipo": "esfera", "raio": 0.4, "pos": [-2.5 + (i % 6), 3.8, -2.5 + floorf(i / 6.0)], "op": "subtrair"})
	var t0 := Time.get_ticks_usec()
	var oc := OcupacaoFormas.calcular(pecas, Transform3D.IDENTITY, "auto")
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("    ocupação de 31 peças 6x4x6 m: %.1f ms, %d bordas, %d tampos" % [ms, oc.bordas.size(), oc.topos.size()])
	verdade(ms < 1500.0, "conta termina")
