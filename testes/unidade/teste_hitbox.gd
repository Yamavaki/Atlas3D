extends TesteBase
## Hitbox dos objetos (Etapa 8, A4): o que barra vira borda nos Bloqueios (movimento; visão se tapa), o que
## sobe ou passa não barra, e com_objetos troca só os objetos (sem remontar as casas).

func _receita() -> Dictionary:
	var d := Receita.nova("Hitbox", 1.0)
	d.objetos = [{"id": "o1", "asset": "armario", "pos": [5.5, 0, 5.5], "hitbox": {"tapa_visao": false}}]
	return d


func teste_armario_barra_e_cadeira_nao() -> void:
	var d := _receita()
	var bl := Bloqueios.da_receita(d)
	verdade(bl.cruza(Vector2(4.5, 5.5), Vector2(6.5, 5.5)), "armário barra quem passa por ele")
	verdade(not bl.cruza(Vector2(4.5, 8.5), Vector2(6.5, 8.5)), "longe dele, livre")
	verdade(not bl.cruza(Vector2(4.5, 5.5), Vector2(6.5, 5.5), Bloqueios.VISAO), "sem tapa_visao, não tapa")
	d.objetos[0]["hitbox"] = {"tapa_visao": true}
	bl = Bloqueios.da_receita(d)
	verdade(bl.cruza(Vector2(4.5, 5.5), Vector2(6.5, 5.5), Bloqueios.VISAO), "com tapa_visao, tapa")
	d.objetos = [{"id": "o2", "asset": "cadeira", "pos": [5.5, 0, 5.5]}, {"id": "o3", "asset": "tapete", "pos": [5.5, 0, 5.5]}]
	bl = Bloqueios.da_receita(d)
	verdade(not bl.cruza(Vector2(4.5, 5.5), Vector2(6.5, 5.5)), "cadeira e tapete não barram")
	d.objetos[0]["hitbox"] = {"tipo": "barra"}
	bl = Bloqueios.da_receita(d)
	verdade(bl.cruza(Vector2(4.5, 5.5), Vector2(6.5, 5.5)), "cadeira marcada como barra, barra")


func teste_caminho_contorna() -> void:
	var d := _receita()
	var bl := Bloqueios.da_receita(d)
	var g := Grade.de_receita(d)
	var c: Array[Vector2i] = Caminho.achar(bl, g, Vector2i(3, 5), Vector2i(8, 5))
	verdade(not c.is_empty(), "há caminho")
	verdade(not Vector2i(5, 5) in c, "não passa pela casa do armário")


func teste_com_objetos_troca_so_eles() -> void:
	var d := _receita()
	var bl := Bloqueios.da_receita(d)
	var n := bl.segmentos.size()
	d.objetos[0].pos = [10.5, 0, 10.5]
	var novo: Bloqueios = bl.com_objetos(d)
	verdade(bl.cruza(Vector2(4.5, 5.5), Vector2(6.5, 5.5)), "os de antes não mudam")
	verdade(not novo.cruza(Vector2(4.5, 5.5), Vector2(6.5, 5.5)), "saiu de lá")
	verdade(novo.cruza(Vector2(9.5, 10.5), Vector2(11.5, 10.5)), "barra no lugar novo")
	igual(bl.segmentos.size(), n, "a lista de antes ficou igual")
	var cx: Rect2 = novo.get_meta("caixa_mudou")
	verdade(cx.has_point(Vector2(5.5, 5.5)) and cx.has_point(Vector2(10.5, 10.5)), "caixa cobre o lugar velho e o novo")
	d.objetos = []
	var vazio: Bloqueios = novo.com_objetos(d)
	verdade(not vazio.cruza(Vector2(9.5, 10.5), Vector2(11.5, 10.5)), "apagado não barra")
	verdade(novo.cruza(Vector2(9.5, 10.5), Vector2(11.5, 10.5)), "a cópia de antes continua")


func teste_editor_troca_sem_remontar() -> void:
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	var d: Dictionary = Receita.ler("res://mapas/sala_teste.json").dados
	d.objetos = []
	Receita.gravar("user://teste_hitbox.json", d)
	ed.arquivo = "user://teste_hitbox.json"
	arvore.root.add_child(cena)
	ed.abrir()
	await arvore.process_frame
	var bl := ed.bloqueios()
	ed.aplicar(EdicaoObjetos.colocar(ed.dados, "armario", Vector3(5.25, 0, 5.25)))
	var bl2 := ed.bloqueios()
	verdade(bl2 != bl, "Bloqueios trocados")
	igual(bl2.ligacoes, bl.ligacoes, "o resto é o mesmo (não remontou)")
	verdade(bl2.cruza(Vector2(4.25, 5.25), Vector2(6.25, 5.25)), "o armário barra no editor")
	ed.aplicar(EdicaoObjetos.colocar(ed.dados, "tapete", Vector3(2.25, 0, 2.25)))
	verdade(ed.bloqueios() == bl2, "tapete não mexe nos Bloqueios")
	ed.desfazer()
	ed.desfazer()
	verdade(not ed.bloqueios().cruza(Vector2(4.25, 5.25), Vector2(6.25, 5.25)), "desfazer tira")
	arvore.root.remove_child(cena)
	cena.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://teste_hitbox.json"))


func _chao_plano(dados: Dictionary) -> void:
	var t := Terreno.de(dados)
	for j in range(-2, 15):
		for i in range(-2, 15):
			t.por_ponto(i, j, 0.0)
	t.por_ponto(200, 200, 0.01)
	Historico.new(dados).exec(t.ops_para(dados), "chão")


func _tipos(s: Superficies, casa: Vector2i) -> Array:
	return s.chaos(casa).map(func(c): return "%s %.2f" % [c.tipo, float(c.y)])


func teste_sobe_na_mesa_pela_cadeira() -> void:
	var d := Receita.nova("Subir", 1.0)
	_chao_plano(d)
	d.objetos = [{"id": "c", "asset": "cadeira", "pos": [5.5, 0, 5.5]}, {"id": "m", "asset": "mesa_taverna", "pos": [7.0, 0, 5.5]}]
	var g := Grade.de_receita(d)
	var bl := Bloqueios.da_receita(d)
	var s := Superficies.de(bl, g)
	igual(_tipos(s, Vector2i(5, 5)), ["objeto 0.48"], "cadeira: o assento é o chão (e tapa o terreno)")
	igual(_tipos(s, Vector2i(6, 5)), ["objeto 0.78"], "mesa cobre a casa 6")
	igual(_tipos(s, Vector2i(7, 5)), ["objeto 0.78"], "e a 7")
	igual(_tipos(s, Vector2i(6, 4)), ["terreno 0.00"], "ao lado, o terreno")
	verdade(s.ligados(s.no_em(Vector2i(3, 5), 0.0), s.no_em(Vector2i(7, 5), 0.78)), "do chão à mesa pela cadeira")
	var c := Caminho.achar_andares(bl, g, Vector2i(3, 5), 0.0, Vector2i(7, 5), 0.78)
	verdade(Vector2i(5, 5) in c.get("casas", []), "o caminho passa pela cadeira")
	d.objetos.remove_at(0)
	var sem: Bloqueios = bl.com_objetos(d)
	var cx: Rect2 = sem.get_meta("caixa_mudou")
	verdade(cx.has_point(Vector2(5.5, 5.5)), "tirar a cadeira muda a caixa")
	var s2 := s.para(sem, cx)
	igual(_tipos(s2, Vector2i(5, 5)), ["terreno 0.00"], "sem cadeira, terreno")
	verdade(not s2.ligados(s2.no_em(Vector2i(3, 5), 0.0), s2.no_em(Vector2i(7, 5), 0.78)), "sem cadeira, a mesa é alta demais")
	d.objetos[0]["hitbox"] = {"topo": 0.4}
	var baixa := Superficies.de(Bloqueios.da_receita(d), g)
	igual(_tipos(baixa, Vector2i(6, 5)), ["objeto 0.40"], "topo ajustado à mão")
