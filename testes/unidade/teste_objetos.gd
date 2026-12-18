extends TesteBase
## Objetos da Etapa 8: catálogo, migração do campo "modelo", edição com desfazer (EdicaoObjetos), paleta
## de cores das partes e desenho em lote com a cor de cada parte (ConstrutorMapa + LotesInstancias).


func _receita() -> Dictionary:
	var d := Receita.nova("Objetos", 1.5)
	return d


func teste_catalogo_le_e_busca() -> void:
	var c := Catalogo.padrao()
	verdade(c.tem("mesa_taverna"), "os móveis próprios estão no catálogo")
	var e := c.de("mesa_taverna")
	igual(e.partes, ["Tampo", "Pés"], "partes da mesa")
	igual(e.arquivo, "res://assets/proprios/modelos/mesa_taverna", "arquivo com a pasta")
	verdade(c.lista("moveis").size() >= 5, "categoria móveis")
	verdade(c.lista("", "ARMARIO").any(func(x): return x.id == "armario"), "busca sem acento nem caixa")
	verdade(c.lista("natureza", "mesa").is_empty(), "categoria filtra")
	var antigo := c.de("res://caminho/que/nao/existe")
	igual(antigo.partes, ["Tudo"], "asset desconhecido: uma parte só")
	igual(antigo.arquivo, "res://caminho/que/nao/existe", "usa o caminho como arquivo")


func teste_hitbox_automatica() -> void:
	var e := Catalogo.normalizar({"id": "x", "tamanho": [1.0, 0.8, 0.6]})
	igual(Catalogo.hitbox_tipo(e), "sobe", "baixo e largo: sobe")
	e = Catalogo.normalizar({"id": "x", "tamanho": [1.0, 2.0, 0.6]})
	igual(Catalogo.hitbox_tipo(e), "barra", "alto: barra")
	e = Catalogo.normalizar({"id": "x", "tamanho": [2.0, 0.05, 1.0]})
	igual(Catalogo.hitbox_tipo(e), "passa", "rasteiro: passa")
	e = Catalogo.normalizar({"id": "x", "tamanho": [1.0, 0.8, 0.6]})
	igual(Catalogo.hitbox_tipo(e, {"escala": 2}), "barra", "escala conta (1,6 m de altura)")
	igual(Catalogo.hitbox_tipo(e, {"hitbox": {"tipo": "passa"}}), "passa", "o objeto manda")


func teste_migracao_modelo_vira_asset() -> void:
	var d := _receita()
	d.objetos = [{"id": "o1", "modelo": "res://assets/gerados/modelos/barril", "pos": [1, 0, 1]}]
	var m := Migracoes.migrar(d)
	var o: Dictionary = m.dados.objetos[0]
	igual(o.get("asset"), "res://assets/gerados/modelos/barril", "asset = o caminho antigo")
	verdade(not o.has("modelo"), "campo velho sai")
	igual(Catalogo.asset_de({"modelo": "a"}), "a", "asset_de lê o antigo também")


func teste_colocar_editar_e_desfazer() -> void:
	var d := _receita()
	var h := Historico.new(d)
	var r := EdicaoObjetos.colocar(d, "mesa_taverna", Vector3(3, 0, 4.5), {"giro": 370, "escala": 1.0})
	h.exec(r.ops, r.nome)
	igual(d.objetos.size(), 1, "colocou")
	var o: Dictionary = d.objetos[0]
	igual(o.giro, 10.0, "giro em 0..360")
	verdade(not o.has("escala"), "escala 1 não vai para a receita")
	var id := String(o.id)
	h.exec(EdicaoObjetos.girar(d, [id], 350).ops)
	verdade(not d.objetos[0].has("giro"), "volta a 0: sai o campo")
	h.exec(EdicaoObjetos.escalar(d, [id], Vector3(2, 1, 1)).ops)
	igual(d.objetos[0].escala, [2.0, 1.0, 1.0], "escala por eixo vira lista")
	h.exec(EdicaoObjetos.por_escala(d, [id], 1.5).ops)
	igual(d.objetos[0].escala, 1.5, "escala igual vira número")
	h.exec(EdicaoObjetos.colorir(d, [id], 1, "#ff0000").ops)
	igual(d.objetos[0].cores, {"1": "#ff0000"}, "cor da parte 2")
	h.exec(EdicaoObjetos.colorir(d, [id], 1, "").ops)
	verdade(not d.objetos[0].has("cores"), "voltar ao original tira o campo")
	h.exec(EdicaoObjetos.mudar_hitbox(d, [id], {"tipo": "barra", "tapa_visao": true}).ops)
	igual(d.objetos[0].hitbox, {"tipo": "barra", "tapa_visao": true}, "hitbox à mão")
	h.exec(EdicaoObjetos.mudar_hitbox(d, [id], {"tipo": "auto", "tapa_visao": false}).ops)
	verdade(not d.objetos[0].has("hitbox"), "auto tira o campo")
	h.exec(EdicaoObjetos.por_em(d, {id: Vector3(6, 0.5, 1.5)}).ops)
	igual(d.objetos[0].pos, [6.0, 0.5, 1.5], "posição")
	var dup := EdicaoObjetos.duplicar(d, [id], Vector3(1.5, 0, 0))
	h.exec(dup.ops)
	igual(d.objetos.size(), 2, "duplicou")
	igual(d.objetos[1].pos, [7.5, 0.5, 1.5], "cópia deslocada")
	h.exec(EdicaoObjetos.apagar(d, [id]).ops)
	igual(d.objetos.size(), 1, "apagou")
	for i in 11:
		h.desfazer()
	verdade(d.objetos.is_empty(), "desfaz tudo")


func teste_paleta_numera_cores() -> void:
	var p := PaletaCores.new()
	var a := p.indice(Color.RED)
	var b := p.indice(Color.BLUE)
	verdade(a > 0 and b > 0 and a != b, "cores ganham números a partir de 1")
	igual(p.indice(Color.RED), a, "mesma cor, mesmo número")
	var c := p.custom_de({"0": "#ff0000", "2": "#0000ff"})
	igual(c, Color(a, 0, b, 0), "4 números, um por parte")
	igual(p.custom_de(null), Color(0, 0, 0, 0), "sem cores: tudo 0")
	verdade(p.cor(a).is_equal_approx(Color.RED), "a textura guarda a cor")


func teste_mapa_desenha_objeto_com_cor_da_parte() -> void:
	var d := _receita()
	d.objetos = [
		{"id": "o1", "asset": "mesa_taverna", "pos": [3, 0, 3], "cores": {"1": "#2050ff"}},
		{"id": "o2", "asset": "mesa_taverna", "pos": [6, 0, 3]},
	]
	var cm := ConstrutorMapa.new()
	cm.receita = ""
	arvore.root.add_child(cm)
	cm.estado = EstadoMesa.new()
	cm.estado.sincronizar(d)
	cm.montar(d)
	cm.folhas_lote.atualizar()
	verdade(cm.objeto_no("o1") != null and cm.objeto_no("o2") != null, "os dois objetos montados")
	var it1: Array = cm.folhas_lote._de_folha.get("o1", [])
	var it2: Array = cm.folhas_lote._de_folha.get("o2", [])
	igual(it1.size(), 1, "mesa = uma malha no lote")
	igual((it1[0].mi as MeshInstance3D).mesh.get_surface_count(), 2, "com 2 superfícies (as partes)")
	var azul := PaletaCores.padrao().indice(Color.from_string("#2050ff", Color.WHITE))
	igual(it1[0].custom, Color(0, azul, 0, 0), "o1 leva a cor da parte 2")
	igual(it2[0].custom, Color(0, 0, 0, 0), "o2 como veio")
	verdade(it1[0].mm == it2[0].mm, "cores diferentes no mesmo lote")
	var mat := (it1[0].mi as MeshInstance3D).mesh.surface_get_material(1) as ShaderMaterial
	verdade(mat != null and mat.shader == BibliotecaAssets.SHADER, "superfície com o material_asset")
	igual(mat.get_shader_parameter("parte"), 1, "2ª superfície = parte 2")
	# mudar a cor refaz só aquele objeto
	var no_o2 := cm.objeto_no("o2")
	var h := Historico.new(d)
	h.mudou.connect(cm.atualizar)
	h.exec(EdicaoObjetos.colorir(d, ["o1"], 0, "#ffffff").ops)
	verdade(cm.objeto_no("o2") == no_o2, "o2 não foi refeito")
	cm.folhas_lote.atualizar()
	var novo: Array = cm.folhas_lote._de_folha.get("o1", [])
	var branco := PaletaCores.padrao().indice(Color.WHITE)
	igual(novo[0].custom, Color(branco, azul, 0, 0), "o1 com as duas cores")
	h.exec(EdicaoObjetos.apagar(d, ["o2"]).ops)
	verdade(cm.objeto_no("o2") == null, "apagado sai do mapa")
	h.desfazer()
	verdade(cm.objeto_no("o2") != null, "desfazer volta")
	cm.queue_free()
