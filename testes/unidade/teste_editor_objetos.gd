extends TesteBase
## Espaço Decorar, modo Objetos (F4): colocar pelo navegador, escolher pelo mapa, girar, escalar, colorir,
## duplicar e apagar (um passo do Desfazer cada), encaixe na grade pelo tamanho e o painel acompanhando.

const ARQ := "user://teste_editor_objetos.json"
const SALA := "res://mapas/sala_teste.json"


func _abrir() -> Node:
	var d: Dictionary = Receita.ler(SALA).dados
	d.objetos = []
	Receita.gravar(ARQ, d)
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = ARQ
	arvore.root.add_child(cena)
	ed.abrir()
	await arvore.process_frame
	ed.trocar_modo("objetos")
	return cena


func _fechar(cena: Node) -> void:
	arvore.root.remove_child(cena)
	cena.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ARQ))


func teste_encaixe_pelo_tamanho() -> void:
	var cena: Node = await _abrir()
	var ed: EditorCena = cena.get_node("Editor")
	var f: FerramentaObjetos = ed.get_node("Objetos")
	var lado := ed.grade.lado_m  # 1,5 m
	# caixote 0,66 m = 1 casa: vai para o centro da casa
	var p := f.encaixar(Vector3(2.0, 0, 2.0), "caixote_simples", 1.0, 0.0)
	perto(p.x, lado * 1.5, 1e-4, "1 casa: centro (x)")
	perto(p.z, lado * 1.5, 1e-4, "1 casa: centro (z)")
	# mesa 1,6 x 0,9 m = 1 x 1 casa de 1,5 m -> centro; com escala 2 (3,2 m = 2 casas) -> na linha da grade em x
	p = f.encaixar(Vector3(2.0, 0, 2.0), "mesa_taverna", 2.0, 0.0)
	perto(p.x, lado, 1e-4, "2 casas em x: na linha")
	perto(p.z, lado * 1.5, 1e-4, "1 casa em z: no centro")
	p = f.encaixar(Vector3(2.0, 0, 2.0), "mesa_taverna", 2.0, 90.0)
	perto(p.z, lado, 1e-4, "girada 90°: as 2 casas vão para z")
	p = f.encaixar(Vector3(2.03, 0.4, 2.07), "mesa_taverna", 1.0, 0.0, "livre")
	igual(p, Vector3(2.03, 0.4, 2.07), "livre: sem encaixe")
	_fechar(cena)


func teste_colocar_escolher_editar_desfazer() -> void:
	var cena: Node = await _abrir()
	var ed: EditorCena = cena.get_node("Editor")
	var f: FerramentaObjetos = ed.get_node("Objetos")
	var painel: PainelEditor = cena.get_node("PainelEditor")
	verdade(f.ativa(), "modo Objetos (espaço Decorar)")
	igual(ed.espaco(), "decorar", "espaço")
	verdade(painel.navegador.visible, "navegador aparece no Decorar")
	verdade(painel.navegador._ids.size() >= 18, "navegador lista os assets")
	f.escolher_asset("mesa_taverna")
	painel.atualizar()
	verdade(painel.objeto.serve(), "painel do objeto aparece ao colocar")
	f.girar(90.0)
	igual(float(f.novo.giro), 90.0, "girar antes de colocar gira o fantasma")
	f.colorir(0, "#336699")
	var id := f.colocar_em(Vector3(4.5, 0, 4.5))
	verdade(id != "", "colocou")
	var o: Dictionary = Receita.resolver(ed.dados, ["objetos", id])
	igual(float(o.giro), 90.0, "saiu girado")
	igual(o.cores, {"0": "#336699"}, "saiu com a cor")
	var id2 := f.colocar_em(Vector3(7.5, 0, 4.5))
	igual(ed.dados.objetos.size(), 2, "continua colocando")
	f.escolher_asset("")
	f.escolher([id])
	painel.atualizar()
	verdade(painel.objeto.serve(), "painel do objeto com a seleção")
	igual(painel.objeto._nome.text, "Mesa de taverna", "nome no painel")
	verdade((painel.objeto._linhas_cor[1].linha as Control).visible and not (painel.objeto._linhas_cor[2].linha as Control).visible, "uma linha de cor por parte (2)")
	f.escolher([id2], true)
	igual(f.selecao.size(), 2, "Shift soma")
	f.escalar(2.0)
	igual(Catalogo.escala_de(Receita.resolver(ed.dados, ["objetos", id2])).x, 2.0, "escala nos dois")
	f.colorir(1, "#aa0000")
	igual(Receita.resolver(ed.dados, ["objetos", id2]).cores, {"0": "#336699", "1": "#aa0000"}, "cor nos dois")
	f.duplicar()
	igual(ed.dados.objetos.size(), 4, "duplicou os dois")
	igual(f.selecao.size(), 2, "a cópia fica escolhida")
	f.apagar()
	igual(ed.dados.objetos.size(), 2, "apagou as cópias")
	verdade(ed.construtor.objeto_no(id) != null, "objeto no mapa")
	for i in 8:
		ed.desfazer()
	verdade(ed.dados.objetos.is_empty(), "desfaz tudo")
	verdade(ed.construtor.objeto_no(id) == null, "e some do mapa")
	_fechar(cena)
