extends TesteBase
## Modo Grupos do editor (F3): escolher pelo mapa, agrupar, duplicar, mover, girar, apagar e travar, cada
## ação um passo do Desfazer; o painel mostra a árvore e acompanha a seleção.

const ARQ := "user://teste_editor_grupos.json"
const SOBRADO := "res://mapas/sobrado_teste.json"


func _abrir() -> Node:
	var f := FileAccess.open(ARQ, FileAccess.WRITE)
	f.store_string(FileAccess.get_file_as_string(SOBRADO))
	f.close()
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = ARQ
	arvore.root.add_child(cena)
	ed.abrir()
	ed.trocar_modo("grupos")
	return cena


func _fechar(cena: Node) -> void:
	arvore.root.remove_child(cena)
	cena.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ARQ))


func teste_escolher_agrupar_duplicar_mover_apagar() -> void:
	var cena := _abrir()
	var ed: EditorCena = cena.get_node("Editor")
	var fg: FerramentaGrupos = cena.get_node("Grupos")
	verdade(fg.ativa(), "modo Grupos")
	var cid := String(ed.dados.construcoes[0].id)
	var gcasa := Grupos.pai_de(ed.dados, cid)
	verdade(gcasa != "", "a casa do mapa tem grupo")
	var meio := Grupos.caixa(ed.dados, [cid]).get_center()
	igual(fg.alvo_em(meio), gcasa, "clique na casa escolhe o grupo dela")
	igual(fg.alvo_em(meio, true), cid, "Alt+clique escolhe só a casa")
	igual(fg.alvo_em(meio + Vector2(500, 500)), "", "longe de tudo: nada")
	var antes := Receita.para_texto(ed.dados)
	var passos0: Vector2i = ed.historico.passos()

	# agrupar o grupo da casa com uma tocha nova
	ed.aplicar({"ops": [Operacoes.cria(["luzes"], {"id": "o_teste", "tipo": "tocha", "pos": [meio.x + 8.0, 1.8, meio.y], "alcance_m": 7, "cor": "#ffad5c", "energia": 2.2})], "nome": "Pôr tocha"})
	fg.escolher([gcasa])
	fg.escolher(["o_teste"], true)
	igual(fg.selecao.size(), 2, "Shift soma na seleção")
	verdade(fg.agrupar(), "agrupou")
	var gq := String(fg.selecao[0])
	igual(Grupos.raiz_de(ed.dados, "o_teste"), gq, "a tocha e a casa no grupo novo")
	igual(Grupos.raiz_de(ed.dados, cid), gq)

	# painel: a árvore mostra o grupo novo escolhido
	var painel: PainelEditor = cena.get_node("PainelEditor")
	painel.atualizar()
	verdade(painel.grupos.visible, "seção Grupos aparece no modo")
	var it: TreeItem = painel.grupos._arvore.get_next_selected(null)
	verdade(it != null and String(it.get_metadata(0)) == gq, "árvore marca o grupo escolhido")
	painel.grupos._nome.text = "Quarteirão"
	painel.grupos._nome.text_submitted.emit("Quarteirão")
	igual(String(Grupos.de(ed.dados, gq).get("nome", "")), "Quarteirão", "renomear pelo painel")

	# mover e girar
	var pos0: Array = ed.dados.construcoes[0].pos.duplicate()
	verdade(fg.mover(Vector3(3, 0, 0)), "moveu")
	perto(float(ed.dados.construcoes[0].pos[0]), float(pos0[0]) + 3.0, 1e-3, "casa andou 3 m")
	verdade(fg.mover(Vector3.ZERO, 90.0), "girou")
	perto(fposmod(float(ed.dados.construcoes[0].get("giro", 0.0)), 360.0), 90.0, 1e-3, "casa girou junto")

	# duplicar: grupo novo com cópia de tudo
	var n_casas: int = ed.dados.construcoes.size()
	verdade(fg.duplicar(), "duplicou")
	igual(ed.dados.construcoes.size(), n_casas + 1, "uma casa a mais")
	igual(fg.selecao.size(), 1, "a cópia fica escolhida")
	verdade(String(fg.selecao[0]) != gq, "e é outro grupo")

	# apagar a cópia
	verdade(fg.apagar(), "apagou")
	igual(ed.dados.construcoes.size(), n_casas, "a cópia sumiu")
	igual(fg.selecao, [], "nada escolhido")

	# travar: não se escolhe pelo mapa nem se mexe
	fg.escolher([gq])
	painel.atualizar()
	painel.grupos._travar.toggled.emit(true)
	verdade(bool(Grupos.de(ed.dados, gq).get("travado", false)), "travou pelo painel")
	igual(fg.alvo_em(Grupos.caixa(ed.dados, [cid]).get_center()), "", "travado não se escolhe pelo mapa")
	verdade(not fg.mover(Vector3(1, 0, 0)), "travado não se move")
	verdade(not fg.apagar(), "nem se apaga")

	# tudo volta com Ctrl+Z, passo a passo
	for i in 8:  # tocha, agrupar, renomear, mover, girar, duplicar, apagar, travar
		ed.historico.desfazer()
	igual(Receita.para_texto(ed.dados), antes, "desfazer tudo volta o mapa")
	igual(ed.historico.passos().x, passos0.x, "oito passos, nem mais nem menos")
	_fechar(cena)


func teste_desagrupar_solta_as_pecas() -> void:
	var cena := _abrir()
	var ed: EditorCena = cena.get_node("Editor")
	var fg: FerramentaGrupos = cena.get_node("Grupos")
	var cid := String(ed.dados.construcoes[0].id)
	var g := Grupos.pai_de(ed.dados, cid)
	fg.escolher([g])
	verdade(fg.desagrupar(), "desagrupou")
	igual(Grupos.pai_de(ed.dados, cid), "", "a casa ficou solta")
	igual(fg.selecao, [cid], "e fica escolhida")
	ed.historico.desfazer()
	igual(Grupos.pai_de(ed.dados, cid), g, "Ctrl+Z volta o grupo")
	_fechar(cena)


func teste_grupo_desligado_some_e_nao_barra() -> void:
	var cena := _abrir()
	var ed: EditorCena = cena.get_node("Editor")
	var fg: FerramentaGrupos = cena.get_node("Grupos")
	var co: ConstrutorMapa = cena.get_node("Construtor")
	var painel: PainelEditor = cena.get_node("PainelEditor")
	var cid := String(ed.dados.construcoes[0].id)
	var g := Grupos.pai_de(ed.dados, cid)
	var meio := Grupos.caixa(ed.dados, [cid]).get_center()
	verdade(co._construcoes.has(cid), "casa desenhada")
	var segs: int = ed.bloqueios().segmentos.size()
	verdade(segs > 0, "casa barra")
	fg.escolher([g])
	painel.atualizar()
	painel.grupos._visivel.toggled.emit(false)
	igual(Grupos.de(ed.dados, g).get("visivel", true), false, "desligou pelo painel")
	verdade(not co._construcoes.has(cid), "a casa sumiu do desenho")
	igual(ed.bloqueios().segmentos.size(), 0, "e não barra nada no jogo")
	igual(fg.alvo_em(meio), "", "nem se escolhe pelo mapa")
	painel.atualizar()
	painel.grupos._visivel.toggled.emit(true)
	verdade(not Grupos.de(ed.dados, g).has("visivel"), "ligar tira o campo (receita limpa)")
	verdade(co._construcoes.has(cid), "voltou")
	igual(ed.bloqueios().segmentos.size(), segs, "e barra de novo")
	ed.historico.desfazer()
	ed.historico.desfazer()
	verdade(co._construcoes.has(cid), "Ctrl+Z duas vezes: de volta ao começo")
	_fechar(cena)


func teste_arrastar_na_arvore_muda_de_grupo() -> void:
	var cena := _abrir()
	await arvore.process_frame  # o editor termina de abrir e a árvore ganha tamanho
	var ed: EditorCena = cena.get_node("Editor")
	var painel: PainelEditor = cena.get_node("PainelEditor")
	var cid := String(ed.dados.construcoes[0].id)
	var g := Grupos.pai_de(ed.dados, cid)
	ed.aplicar(Grupos.criar(ed.dados, ["l1"], "Tochas"))
	var gt := Grupos.pai_de(ed.dados, "l1")
	painel.atualizar()
	var arv: Tree = painel.grupos._arvore
	var item_casa: TreeItem = null
	var it := arv.get_root().get_first_child()
	while it:
		if String(it.get_metadata(0)) == g:
			item_casa = it
		it = it.get_next()
	verdade(item_casa != null, "grupo da casa na árvore")
	var r := arv.get_item_area_rect(item_casa)
	arv.drop_mode_flags = Tree.DROP_MODE_ON_ITEM | Tree.DROP_MODE_INBETWEEN
	igual(painel.grupos.destino_em(r.get_center()), g, "soltar em cima do grupo: entra nele")
	painel.grupos._soltar(r.get_center(), {"membro": gt})
	igual(Grupos.pai_de(ed.dados, gt), g, "Tochas foi para dentro da casa")
	igual(painel.grupos.destino_em(Vector2(5, arv.size.y - 3)), "", "no vazio: solto")
	ed.historico.desfazer()
	igual(Grupos.pai_de(ed.dados, gt), "", "Ctrl+Z")
	_fechar(cena)
