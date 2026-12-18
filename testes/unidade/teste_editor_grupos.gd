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
