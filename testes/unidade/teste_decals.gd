extends TesteBase
## Etapa 8B B7: decals soltos (Decals no núcleo, LotesDecals, modo Detalhes com o raio nas paredes).


func _dados() -> Dictionary:
	return {"formato": Receita.FORMATO, "versao": Receita.VERSAO, "grade": {"lado_m": 1.0}, "construcoes": []}


func teste_lugar_e_orientacao() -> void:
	var d := {"pos": [1, 2, 3], "normal": [0, 0, 1], "tamanho": 2.0, "giro": 90}
	var xf: Transform3D = Decals.xf(d, {})
	perto(xf.origin.z, 3.0 + Decals.AFASTAR, 1e-5, "afasta 1 cm da parede")
	verdade(xf.basis.z.normalized().is_equal_approx(Vector3(0, 0, 1)), "olha para a normal")
	perto(xf.basis.x.length(), 2.0, 1e-5, "tamanho 2 m")
	perto(absf(xf.basis.x.normalized().y), 1.0, 1e-4, "giro 90°: x virou vertical")
	var chao: Transform3D = Decals.xf({"pos": [0, 0, 0], "normal": [0, 1, 0]}, {})
	verdade(chao.basis.z.normalized().is_equal_approx(Vector3.UP), "no chão deitado")
	igual(Decals.xf({"preso_a": "f9"}, {}), null, "preso a forma que não existe: nada")
	igual(Decals.indice("runa"), 8, "quadro do atlas")


func teste_criar_preso_e_apagar() -> void:
	var dados := _dados()
	dados["formas"] = [{"id": "f1", "pos": [10, 0, 0], "giro": [0, 90, 0], "pecas": [{"id": "p1", "tipo": "caixa"}]}]
	var r := Decals.criar_varios(dados, [{"imagem": "musgo", "pos": Vector3(10.5, 0.5, 0), "normal": Vector3.RIGHT, "preso_a": "f1"},
		{"imagem": "sangue", "pos": Vector3(3, 0, 3), "normal": Vector3.UP, "cor": "#ff0000"}])
	igual(r.novos.size(), 2, "dois de uma vez")
	_aplicar(dados, r.ops)
	igual(dados.decals.size(), 2, "na receita")
	var d1 := Decals.achar(dados, String(r.novos[0]))
	igual(String(d1.preso_a), "f1", "preso à forma")
	perto(float(d1.pos[2]), 0.5, 1e-3, "pos no espaço da forma (girada)")
	dados.formas[0].pos = [20, 0, 0]
	var xf: Transform3D = Decals.xf(d1, Decals.xfs_das_formas(dados))
	perto(xf.origin.x, 20.5 + Decals.AFASTAR, 1e-3, "segue a forma")
	igual(Decals.perto(dados, Vector3(3, 0, 3), 0.5), [String(r.novos[1])], "perto")
	_aplicar(dados, Decals.apagar(dados, [r.novos[1]]).ops)
	igual(dados.decals.size(), 1, "apagou")
	verdade(Receita.validar(dados).erros.is_empty(), "receita válida: %s" % [Receita.validar(dados).erros])


func _aplicar(dados: Dictionary, ops: Array) -> bool:
	for op in ops:
		Operacoes.aplicar(dados, op, 1)
	return true


func teste_lotes_por_regiao() -> void:
	var dados := _dados()
	var lista: Array = []
	for i in 50:
		lista.append({"imagem": "folhas", "pos": Vector3(i * 2.0, 0, 0), "normal": Vector3.UP})
	_aplicar(dados, Decals.criar_varios(dados, lista).ops)
	var ld := LotesDecals.new()
	arvore.root.add_child(ld)
	ld.montar(dados)
	igual(ld.quantos(), 50, "todos")
	igual(ld.desenhos(), 4, "100 m em regiões de 32 m: 4 desenhos")
	_aplicar(dados, Decals.apagar(dados, [dados.decals[0].id]).ops)
	ld.atualizar(dados, ["dc1"])
	igual(ld.desenhos(), 4, "a região continua")
	igual(ld.quantos(), 49, "tirou um")
	ld.free()


## O modo Detalhes acerta o piso e a forma pelo triângulo, cola, tira e desfaz.
func teste_editor_detalhes() -> void:
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "res://mapas/sala_teste.json"
	arvore.root.add_child(cena)
	await arvore.process_frame
	await arvore.process_frame
	ed.trocar_modo("detalhes")
	var dt: FerramentaDetalhes = ed.get_node("Detalhes")
	verdade(dt.ativa(), "modo Detalhes")
	var a := dt.acertar(Vector3(5, 10, 5), Vector3.DOWN)
	verdade(not a.is_empty(), "acerta o piso da sala")
	verdade(String(a.get("camada", "")).begins_with("c1/"), "camada do andar: %s" % a.get("camada", ""))
	dt.giro_aleatorio = false
	dt.escolher_imagem("runa")
	var id := dt.colar(a)
	verdade(id != "", "colou")
	var d := Decals.achar(ed.dados, id)
	igual(String(d.imagem), "runa", "imagem")
	var cm := ed.construtor
	igual(cm.decals.quantos(), 1, "desenhado")
	# parede: raio de fora na direção da parede de x = 10,65
	var w := dt.acertar(Vector3(14, 1.2, 5), Vector3.LEFT)
	verdade(not w.is_empty() and absf((w.normal as Vector3).x) > 0.9, "acerta a parede de lado: %s" % [w])
	igual(dt.tirar(a), 1, "Ctrl tira")
	igual(cm.decals.quantos(), 0, "sumiu da tela")
	ed.desfazer()
	igual(cm.decals.quantos(), 1, "desfazer volta")
	var painel: PainelEditor = cena.get_node("PainelEditor")
	painel.atualizar()
	verdade(painel.secao_detalhes.serve(), "seção Detalhes")
	verdade((painel.secao_detalhes._botoes["runa"] as Button).button_pressed, "runa escolhida no painel")
	arvore.root.remove_child(cena)
	cena.free()


## B8: pincel de detalhes (12 bytes por decal, blocos de 32 m).
func teste_detalhes_bytes() -> void:
	var dados := _dados()
	var pontos: Array = []
	for i in 40:
		pontos.append({"pos": Vector3(30.0 + i * 0.1, 1.234, -5.0), "normal": Vector3(0.6, 0.0, 0.8), "camada": "c1/Andar_0" if i < 20 else ""})
	var r := Detalhes.pincel(dados, pontos, {"imagens": ["musgo"], "distancia": 0.25})
	verdade(not r.is_empty(), "pôs")
	_aplicar(dados, r.ops)
	var n := Detalhes.contar(dados)
	verdade(n >= 13 and n <= 17, "distância mínima de 25 cm em 4 m: %d" % n)
	igual(dados.detalhes.size(), 2, "x = 30..34: dois blocos")
	var it: Dictionary = Detalhes.itens(dados.detalhes[0])[0]
	perto((it.pos as Vector3).y, 1.23, 0.006, "altura em cm")
	verdade((it.normal as Vector3).angle_to(Vector3(0.6, 0, 0.8)) < deg_to_rad(2.0), "normal em 2 bytes")
	igual(it.quadro, Decals.indice("musgo"), "quadro")
	igual(String(it.camada), "c1/Andar_0", "camada pela lista do bloco")
	# de novo no mesmo lugar: não amontoa
	verdade(Detalhes.pincel(dados, pontos, {"imagens": ["musgo"], "distancia": 0.25}).is_empty(), "passar de novo não amontoa")
	for nn in [Vector3.UP, Vector3.DOWN, Vector3(-1, -1, 0).normalized(), Vector3(0, -0.2, -1).normalized()]:
		verdade(Detalhes._de_octa(Detalhes._octa(nn)).angle_to(nn) < 0.01, "octaedro %s" % nn)
	_aplicar(dados, Detalhes.apagar(dados, Vector3(31, 1.2, -5), 0.6).ops)
	verdade(Detalhes.contar(dados) < n, "apagou perto")
	verdade(Receita.validar(dados).erros.is_empty(), "receita válida: %s" % [Receita.validar(dados).erros])


func teste_detalhes_cinco_mil() -> void:
	var dados := _dados()
	var t0 := Time.get_ticks_usec()
	for bx in 10:
		var pontos: Array = []
		for i in 500:
			pontos.append({"pos": Vector3(bx * 12.0 + (i % 25) * 0.45, 0.0, floorf(i / 25.0) * 0.45), "normal": Vector3.UP})
		_aplicar(dados, Detalhes.pincel(dados, pontos, {"imagens": ["folhas", "musgo"], "distancia": 0.3}).ops)
	var ms_pincel := (Time.get_ticks_usec() - t0) / 10000.0
	var n := Detalhes.contar(dados)
	var ld := LotesDecals.new()
	arvore.root.add_child(ld)
	var t1 := Time.get_ticks_usec()
	ld.montar_detalhes(dados)
	var ms := (Time.get_ticks_usec() - t1) / 1000.0
	print("    %d detalhes: toque de 500 pontos %.1f ms, montar tudo %.1f ms, %d desenhos" % [n, ms_pincel, ms, ld.desenhos()])
	igual(ld.quantos_detalhes(), n, "todos desenhados")
	verdade(n == 5000, "5 mil")
	ld.free()


func teste_editor_pincel() -> void:
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "res://mapas/sala_teste.json"
	arvore.root.add_child(cena)
	await arvore.process_frame
	await arvore.process_frame
	ed.trocar_modo("detalhes")
	var dt: FerramentaDetalhes = ed.get_node("Detalhes")
	dt.pincel = true
	dt.raio_pincel = 0.8
	var a := dt.acertar(Vector3(14, 1.2, 5), Vector3.LEFT)
	verdade(not a.is_empty(), "acerta a parede")
	var t0 := Time.get_ticks_usec()
	dt.comecar_traco(a)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	dt.fim_traco()
	var n := Detalhes.contar(ed.dados)
	print("    pincel na parede: %d detalhes em %.1f ms" % [n, ms])
	verdade(n > 3, "espalhou na parede")
	var it: Dictionary = Detalhes.itens(ed.dados.detalhes[0])[0]
	verdade((it.normal as Vector3).x > 0.9, "na face de fora")
	verdade(String(it.camada).begins_with("c1/"), "com a camada do andar")
	igual(ed.construtor.decals.quantos_detalhes(), n, "desenhados")
	dt.comecar_traco(a, true)
	dt.fim_traco()
	verdade(Detalhes.contar(ed.dados) < n, "Ctrl apaga")
	ed.desfazer()
	igual(Detalhes.contar(ed.dados), n, "desfazer volta")
	var painel: PainelEditor = cena.get_node("PainelEditor")
	painel.atualizar()
	verdade(painel.secao_detalhes._caixa_pincel.visible, "painel do pincel")
	arvore.root.remove_child(cena)
	cena.free()
