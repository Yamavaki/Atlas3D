extends TesteBase
## Modo Materiais (Decorar): o que o mouse acerta (AlvoMaterial: parede pelo lado, piso, telhado, corte),
## pintar (um lado, o cômodo, a casa toda), conta-gotas, desfazer, painel e Bloqueios intactos.

const ARQ := "user://teste_editor_materiais.json"
const SALA := "res://mapas/sala_teste.json"


func teste_alvo_parede_piso_telhado() -> void:
	var d: Dictionary = Receita.ler(SALA).dados
	# de fora (x = -5), na altura de 1,5 m, olhando para +x: parede t4 (de n4 para n1), lado B
	var a := AlvoMaterial.achar(d, Vector3(-5, 1.5, 5), Vector3(1, 0, 0))
	igual(a.get("tipo"), "parede", "acerta a parede")
	igual(a.get("caminho"), ["construcoes", "c1", "andares", "a0", "trechos", "t4"], "a parede de x = -0,15")
	igual(a.get("chave"), "material_b", "o lado de fora é o B")
	perto(float(a.ponto.x), -0.15, 1e-3)
	igual((a.contorno as PackedVector3Array).size(), 4, "contorno do lado")
	# de dentro, olhando para -x: lado A
	a = AlvoMaterial.achar(d, Vector3(5, 1.5, 5), Vector3(-1, 0, 0))
	igual(a.get("chave"), "material_a", "de dentro: lado A")
	# de cima, no meio: piso do cômodo
	a = AlvoMaterial.achar(d, Vector3(5, 20, 5), Vector3(0, -1, 0))
	igual(a.get("tipo"), "piso", "piso")
	igual(a.get("material"), "piso", "material do piso")
	# acima das paredes, de lado: nada
	verdade(AlvoMaterial.achar(d, Vector3(-5, 4.0, 5), Vector3(1, 0, 0)).is_empty(), "acima da parede não acerta")


func teste_alvo_telhado_e_corte() -> void:
	var d: Dictionary = Receita.ler("res://mapas/cidade_estresse.json").dados
	var c: Dictionary = {}
	for x in d.construcoes:
		if not x.get("telhados", []).is_empty() and x.get("andares", []).size() == 1:
			c = x
			break
	verdade(not c.is_empty(), "casa térrea com telhado")
	var r := Construcoes.caixa(c, 0.0)
	var meio := r.get_center()
	var a := AlvoMaterial.achar(d, Vector3(meio.x, 80, meio.y), Vector3(0, -1, 0))
	igual(a.get("tipo"), "telhado", "de cima: o telhado")
	igual(a.get("construcao"), c.id, "da casa certa")
	igual(a.get("chave"), "material", "chave do telhado")
	var cortes := {String(c.id): Construcoes.cota_mundo(c, c.andares[0])}
	a = AlvoMaterial.achar(d, Vector3(meio.x, 80, meio.y), Vector3(0, -1, 0), cortes)
	verdade(a.get("tipo") in ["piso", "parede"], "casa cortada: sem telhado, acerta dentro")


func teste_pintar_conta_gotas_e_painel() -> void:
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	Receita.gravar(ARQ, Receita.ler(SALA).dados)
	ed.arquivo = ARQ
	arvore.root.add_child(cena)
	ed.abrir()
	await arvore.process_frame
	ed.trocar_modo("materiais")
	igual(EditorCena.espaco_de("materiais"), "decorar", "no espaço Decorar")
	var f: FerramentaMateriais = ed.get_node("Materiais")
	var bl := ed.bloqueios()
	var fora := AlvoMaterial.achar(ed.dados, Vector3(-5, 1.5, 5), Vector3(1, 0, 0))
	f.escolher_material("piso")
	verdade(f.pintar(fora), "pintou o lado de fora")
	var t4: Dictionary = Receita.resolver(ed.dados, fora.caminho)
	igual(t4.material_b, "piso", "lado B trocou")
	igual(t4.material_a, "parede", "lado A ficou")
	verdade(ed.bloqueios() == bl, "trocar material não refaz os Bloqueios")
	ed.desfazer()
	igual(Receita.resolver(ed.dados, fora.caminho).material_b, "parede", "desfazer volta")
	# casa toda: tudo o que usa "parede" vira "piso"
	f.pintar(fora, true)
	igual(EdicaoMateriais.usos(ed.dados, "parede").size(), 0, "casa toda trocou")
	ed.desfazer()
	# piso do cômodo
	var chao := AlvoMaterial.achar(ed.dados, Vector3(5, 20, 5), Vector3(0, -1, 0))
	f.escolher_material("parede")
	f.pintar(chao)
	igual(AlvoMaterial.achar(ed.dados, Vector3(5, 20, 5), Vector3(0, -1, 0)).material, "parede", "piso pintado")
	# conta-gotas
	f.pegar(fora)
	igual(f.material_escolhido, "parede", "pegou o material da parede")
	# painel mostra o material e muda a receita
	var painel: PainelEditor = cena.get_node("PainelEditor")
	painel.atualizar()
	verdade(painel.secao_materiais.serve(), "seção aparece no modo")
	verdade(painel.secao_materiais.visible, "seção visível")
	painel.secao_materiais._mudar({"giro": 30.0}, "giro")
	igual(float(EdicaoMateriais.de(ed.dados, "parede").giro), 30.0, "painel mudou o giro")
	# separar: a peça pega (Alt) ganha uma cópia só dela; mudar a cópia não mexe nas outras paredes
	var outras := EdicaoMateriais.usos(ed.dados, "parede").size()
	verdade(not painel.secao_materiais._so_peca.disabled, "botão Só nesta peça ativo depois de pegar")
	verdade(f.separar(), "separou")
	var copia := f.material_escolhido
	verdade(copia != "parede", "escolhido virou a cópia")
	igual(Receita.resolver(ed.dados, fora.caminho).material_b, copia, "a peça usa a cópia")
	igual(EdicaoMateriais.usos(ed.dados, "parede").size(), outras - 1, "as outras continuam no original")
	painel.secao_materiais._mudar({"tinta": "#ff0000"})
	verdade(String(EdicaoMateriais.de(ed.dados, "parede").get("tinta", "")) != "#ff0000", "original intacto")
	igual(String(EdicaoMateriais.de(ed.dados, copia).tinta), "#ff0000", "só a cópia ficou vermelha")
	ed.desfazer()
	ed.desfazer()
	igual(Receita.resolver(ed.dados, fora.caminho).material_b, "parede", "desfazer junta cópia e pintura num passo")
	verdade(EdicaoMateriais.de(ed.dados, copia).is_empty(), "desfazer tira a cópia")
	arvore.root.remove_child(cena)
	cena.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ARQ))
