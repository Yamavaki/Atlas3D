extends TesteBase
## Etapa 8B B1: núcleo das formas (peças, hash, caixa, edição com desfazer) e perfis 2D (Bézier, booleanas).


func _receita() -> Dictionary:
	return Receita.nova("Formas", 1.5)


func _exec(h: Historico, r: Dictionary) -> void:
	verdade(not r.ops.is_empty(), "%s tem operações" % r.get("nome", "?"))
	h.exec(r.ops, r.nome)


func teste_criar_por_mudar_desfazer() -> void:
	var d := _receita()
	var h := Historico.new(d)
	var r := EdicaoFormas.criar(d, "caixa", Vector3(2, 0, 3), {"peca": {"tam": [3, 3, 0.6]}})
	_exec(h, r)
	var fid: String = r.novos[0]
	var f := EdicaoFormas.forma(d, fid)
	igual(f.pos, [2.0, 0.0, 3.0], "lugar da forma")
	igual(f.pecas.size(), 1, "uma peça")
	var furo := EdicaoFormas.por_peca(d, fid, "cilindro", {"raio": 1.0, "giro": [90, 0, 0], "op": "subtrair"})
	_exec(h, furo)
	var pid: String = furo.novos[0]
	igual(Formas.op(f.pecas[1]), "subtrair", "furo subtrai")
	perto(float(Formas.param(f.pecas[1], "altura")), 1.0, 1e-6, "altura padrão")
	var hash_antes := Formas.hash_forma(f)
	_exec(h, EdicaoFormas.mudar_forma(d, fid, {"pos": Vector3(9, 0, 9), "nome": "Arco"}))
	igual(Formas.hash_forma(f), hash_antes, "mover a forma não muda a malha")
	_exec(h, EdicaoFormas.mudar_peca(d, fid, pid, {"raio": 1.2}))
	verdade(Formas.hash_forma(f) != hash_antes, "mudar a peça muda a malha")
	verdade(Formas.hash_forma(f, true) != Formas.hash_forma(f), "nível baixo tem outro cache")
	h.desfazer()
	igual(Formas.hash_forma(EdicaoFormas.forma(d, fid)), hash_antes, "desfazer volta a malha")
	verdade(Receita.validar(d).erros.is_empty(), "receita válida: %s" % [Receita.validar(d).erros])


func teste_ordem_grupo_duplicar_apagar() -> void:
	var d := _receita()
	var h := Historico.new(d)
	var r := EdicaoFormas.criar(d, "caixa", Vector3.ZERO)
	_exec(h, r)
	var fid: String = r.novos[0]
	var a: String = r.peca
	var b: String = EdicaoFormas.por_peca(d, fid, "esfera", {"pos": [1, 0, 0]}).novos[0]
	_exec(h, EdicaoFormas.por_peca(d, fid, "esfera", {"pos": [1, 0, 0]}))
	var c: String = EdicaoFormas.por_peca(d, fid, "cone", {"pos": [0, 2, 0], "op": "subtrair"}).novos[0]
	_exec(h, EdicaoFormas.por_peca(d, fid, "cone", {"pos": [0, 2, 0], "op": "subtrair"}))
	var ids := func(): return EdicaoFormas.forma(d, fid).pecas.map(func(p): return p.id)
	igual(ids.call(), [a, b, c], "três peças em ordem")
	_exec(h, EdicaoFormas.mover_peca(d, fid, c, 0))
	igual(ids.call(), [c, a, b], "ordem mudou")
	h.desfazer()
	# grupo: b e c juntos, giro do grupo passa para as peças ao desagrupar
	var g := EdicaoFormas.agrupar(d, fid, [b, c])
	_exec(h, g)
	var gid: String = g.novos[0]
	igual(ids.call(), [a, gid], "grupo no lugar")
	igual(Formas.contar(EdicaoFormas.forma(d, fid).pecas), 4, "conta as de dentro")
	igual(Formas.achar(EdicaoFormas.forma(d, fid).pecas, c), [gid, c], "acha dentro do grupo")
	_exec(h, EdicaoFormas.mudar_peca(d, fid, gid, {"pos": [0, 1, 0]}))
	_exec(h, EdicaoFormas.mudar_peca(d, fid, c, {"raio": 0.3}))
	perto(float(Formas.param(Receita.resolver(d, Formas.caminho(fid, [gid, c])), "raio")), 0.3, 1e-6, "muda dentro do grupo")
	_exec(h, EdicaoFormas.desagrupar(d, fid, gid))
	igual(ids.call(), [a, b, c], "desagrupou na ordem")
	var pc: Dictionary = Receita.resolver(d, Formas.caminho(fid, [c]))
	perto((Formas.xf_da_peca(pc).origin - Vector3(0, 3, 0)).length(), 0.0, 1e-4, "posição do grupo somada")
	igual(Formas.op(pc), "subtrair", "operação mantida")
	var dup := EdicaoFormas.duplicar_pecas(d, fid, [a], Vector3(0, 0, 2))
	_exec(h, dup)
	igual(ids.call()[1], dup.novos[0], "cópia logo depois")
	_exec(h, EdicaoFormas.apagar_pecas(d, fid, ids.call()))
	verdade(EdicaoFormas.forma(d, fid).is_empty(), "sem peças a forma some")
	h.desfazer()
	igual(ids.call().size(), 4, "desfazer volta tudo")
	verdade(Receita.validar(d).erros.is_empty(), "receita válida")


func teste_caixa_da_forma() -> void:
	var pecas: Array = [{"id": "p1", "tipo": "caixa", "tam": [2, 1, 4], "pos": [0, 0.5, 0]},
		{"id": "p2", "tipo": "esfera", "raio": 3, "op": "subtrair"},
		{"id": "p3", "tipo": "cilindro", "raio": 0.5, "altura": 2, "pos": [3, 1, 0], "giro": [0, 0, 90]}]
	var cx := Formas.caixa(pecas)
	perto(cx.position.x, -1.0, 1e-4, "esquerda da caixa")
	perto(cx.end.x, 4.0, 1e-4, "cilindro deitado vai até x 4")
	perto(cx.end.y, 1.5, 1e-4, "alto do cilindro deitado")
	perto(cx.size.z, 4.0, 1e-4, "subtrair não aumenta")


func teste_curvas_bezier() -> void:
	var quadrado := Perfil2D.retangulo(Vector2(2, 2))
	igual(Perfil2D.pontos(quadrado).size(), 4, "retângulo sem alças = 4 pontos")
	var circ := Perfil2D.circulo(1.0)
	var pts := Perfil2D.pontos(circ, 8)
	igual(pts.size(), 32, "4 trechos curvos x 8")
	var pior := 0.0
	for q in pts:
		pior = maxf(pior, absf(q.length() - 1.0))
	verdade(pior < 0.003, "círculo por Béziers (erro %.4f)" % pior)
	var aberta := {"pontos": [[0, 0], [1, 0, -0.3, 0, 0.3, 0.5], [2, 1]], "fechado": false}
	var pa := Perfil2D.pontos(aberta, 4)
	igual(pa.size(), 4 + 4 + 1, "dois trechos curvos (alças do meio) + último ponto")
	perto(Perfil2D.caixa({"curvas": [quadrado]}).size.x, 2.0, 1e-5, "caixa do perfil")


func teste_booleanas_2d() -> void:
	var a := Perfil2D.retangulo(Vector2(4, 2))
	var b := Perfil2D.retangulo(Vector2(2, 2), Vector2(2, 0))
	b["op"] = "somar"
	var u := Perfil2D.poligonos({"curvas": [a, b]})
	igual(u.size(), 1, "somar encostados = um polígono")
	perto(absf(Perfil2D._area(u[0].pontos)), 10.0, 1e-3, "área da união")
	var furo := Perfil2D.circulo(0.5)
	furo["op"] = "subtrair"
	var r := Perfil2D.poligonos({"curvas": [a, furo]})
	igual(r.filter(func(x): return x.buraco).size(), 1, "furo no meio vira buraco")
	var corte := Perfil2D.retangulo(Vector2(2, 4), Vector2(-2, 0))
	corte["op"] = "subtrair"
	var r2 := Perfil2D.poligonos({"curvas": [a, corte]})
	igual(r2.size(), 1, "subtrair na borda corta o de fora")
	perto(absf(Perfil2D._area(r2[0].pontos)), 6.0, 1e-3, "sobrou 3x2")
	var cruz := Perfil2D.retangulo(Vector2(2, 2), Vector2(2, 1))
	cruz["op"] = "cruzar"
	var r3 := Perfil2D.poligonos({"curvas": [a, cruz]})
	perto(absf(Perfil2D._area(r3[0].pontos)), 1.0, 1e-3, "cruzar = só o que os dois têm")
	# somar por cima do furo tapa o furo
	var tampa := Perfil2D.retangulo(Vector2(2, 2))
	tampa["op"] = "somar"
	var r4 := Perfil2D.poligonos({"curvas": [a, furo, tampa]})
	igual(r4.filter(func(x2): return x2.buraco).size(), 0, "somar tapa o furo")
