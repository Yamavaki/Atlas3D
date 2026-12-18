extends TesteBase
## Materiais das estruturas (Etapa 8, M1): EdicaoMateriais (criar, mudar, renomear com os usos, apagar só
## sem uso), o ConstrutorMapa acertando o material na hora (sem refazer malha) e as luzes refeitas uma a uma.


func _receita() -> Dictionary:
	var d := Receita.nova("Materiais", 1.5)
	d.materiais = {"parede": {"tinta": "#d8d0c4"}, "madeira": {"tinta": "#8a6a48"}}
	d.construcoes = [{"id": "c1", "material_a": "parede", "material_b": "parede",
		"andares": [{"id": "a1", "comodos": [{"id": "k1", "piso": "madeira"}]}]}]
	return d


func teste_mudar_tira_padrao_e_desfaz() -> void:
	var d := _receita()
	var h := Historico.new(d)
	h.exec(EdicaoMateriais.mudar(d, "parede", {"giro": 45.0, "repeticao": [2.0, 1.0], "contraste": 1.0}).ops)
	var m := EdicaoMateriais.de(d, "parede")
	igual(float(m.giro), 45.0, "giro guardado")
	igual(m.repeticao, [2.0, 1.0], "repetição guardada")
	verdade(not m.has("contraste"), "valor igual ao padrão não vai para a receita")
	verdade(not EdicaoMateriais.tem_ajustes(EdicaoMateriais.com_padrao(m)), "giro não é ajuste de cor")
	h.exec(EdicaoMateriais.mudar(d, "parede", {"saturacao": 0.0}).ops)
	verdade(EdicaoMateriais.tem_ajustes(EdicaoMateriais.com_padrao(EdicaoMateriais.de(d, "parede"))), "saturação é ajuste")
	h.desfazer()
	h.desfazer()
	verdade(not EdicaoMateriais.de(d, "parede").has("giro"), "desfazer volta")
	igual(EdicaoMateriais.mudar(d, "nao_existe", {"giro": 1.0}).ops, [], "material desconhecido: nada")


func teste_criar_duplicar_renomear_apagar() -> void:
	var d := _receita()
	var h := Historico.new(d)
	var r := EdicaoMateriais.duplicar(d, "parede")
	igual(r.material, "parede 2", "nome livre")
	h.exec(r.ops)
	igual(EdicaoMateriais.de(d, "parede 2").tinta, "#d8d0c4", "cópia leva os campos")
	igual(EdicaoMateriais.usos(d, "parede").size(), 2, "os dois lados da parede usam")
	igual(EdicaoMateriais.usos(d, "madeira")[0].caminho, ["construcoes", "c1", "andares", "a1", "comodos", "k1"], "uso no piso do cômodo")
	h.exec(EdicaoMateriais.renomear(d, "parede", "reboco").ops)
	verdade(EdicaoMateriais.de(d, "parede").is_empty() and not EdicaoMateriais.de(d, "reboco").is_empty(), "renomeado")
	igual(d.construcoes[0].material_a, "reboco", "quem usava acompanha")
	igual(EdicaoMateriais.apagar(d, "reboco").ops, [], "em uso: não apaga")
	h.exec(EdicaoMateriais.apagar(d, "parede 2").ops)
	verdade(not d.materiais.has("parede 2"), "sem uso: apaga")
	h.exec(EdicaoMateriais.aplicar_em(d, [{"caminho": ["construcoes", "c1"], "chave": "material_b"}], "madeira").ops)
	igual(d.construcoes[0].material_b, "madeira", "aplicar num lado")
	h.desfazer()
	h.desfazer()
	h.desfazer()
	igual(d.construcoes[0].material_a, "parede", "desfazer tudo volta o nome")


func teste_mapa_acerta_material_sem_refazer() -> void:
	var d := _receita()
	d.construcoes = []
	d.luzes = [{"id": "l1", "tipo": "tocha", "pos": [2, 2, 2]}]
	var cm := ConstrutorMapa.new()
	cm.receita = ""
	arvore.root.add_child(cm)
	cm.estado = EstadoMesa.new()
	cm.estado.sincronizar(d)
	cm.montar(d)
	var mat: ShaderMaterial = cm._mats["parede"]
	var tocha: Node3D = cm._luzes["l1"]
	var h := Historico.new(d)
	h.mudou.connect(cm.atualizar)
	h.exec(EdicaoMateriais.mudar(d, "parede", {"giro": 90.0, "tinta": "#ff0000", "saturacao": 0.5}).ops)
	verdade(cm._mats["parede"] == mat, "mesmo material (nada refeito)")
	perto(float(mat.get_shader_parameter("giro")), PI / 2.0, 1e-4)
	verdade(bool(mat.get_shader_parameter("com_ajustes")), "ajustes ligados")
	h.exec(EdicaoMateriais.criar(d, "nova").ops)
	verdade(cm._mats.has("nova"), "material novo criado na hora")
	h.exec([Operacoes.cria(["luzes"], {"id": "l2", "tipo": "tocha", "pos": [5, 2, 5]})])
	verdade(cm._luzes.get("l1") == tocha, "pôr tocha não refaz as outras")
	verdade(cm._luzes.has("l2"), "tocha nova no mapa")
	h.desfazer()
	verdade(not cm._luzes.has("l2"), "desfazer tira")
	cm.queue_free()
