extends TesteBase
## Etapa 8B B3: espaço Modelar (criar primitiva, forma e peças, gizmo de mover/girar/escalar, painel).

const ARQ := "user://teste_editor_formas.json"


func _abrir() -> Node:
	if FileAccess.file_exists(ARQ):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ARQ))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = ARQ
	arvore.root.add_child(cena)
	ed.abrir()
	await arvore.process_frame
	ed.trocar_modo("formas")
	return cena


func _tela(cam: Camera3D, p: Vector3) -> Vector2:
	return cam.unproject_position(p)


func teste_gizmo_contas() -> void:
	var cam := Camera3D.new()
	arvore.root.add_child(cam)
	cam.look_at_from_position(Vector3(6, 8, 10), Vector3.ZERO)
	var g := Gizmo3D.new()
	arvore.root.add_child(g)
	g.mostrar(Transform3D.IDENTITY, cam)
	var s := g.escala_mundo(cam)
	igual(g.eixo_em(_tela(cam, Vector3(s * 0.7, 0, 0)), cam), "x", "pega a seta x")
	igual(g.eixo_em(_tela(cam, Vector3(0, s * 0.7, 0)), cam), "y", "pega a seta y")
	igual(g.eixo_em(_tela(cam, Vector3(3, 3, -3)), cam), "", "longe não pega")
	g.comecar("x", _tela(cam, Vector3(s * 0.7, 0, 0)), cam)
	var r := g.arrasto(_tela(cam, Vector3(s * 0.7 + 1.23, 0, 0)), cam)
	perto((r.delta as Vector3).x, 1.2, 1e-4, "mover x com passo 0,1")
	perto((g.arrasto(_tela(cam, Vector3(s * 0.7 + 1.23, 0, 0)), cam, true).delta as Vector3).x, 1.23, 0.011, "Shift: livre")
	g.soltar()
	g.modo = "girar"
	g.mostrar(Transform3D.IDENTITY, cam)
	var anel_y := Vector3(s * 0.9, 0, 0)
	igual(g.eixo_em(_tela(cam, anel_y), cam), "y", "pega o anel y")
	g.comecar("y", _tela(cam, anel_y), cam)
	var r2 := g.arrasto(_tela(cam, Vector3(0, 0, -s * 0.9)), cam)
	perto(absf(float(r2.angulo)), 90.0, 1e-3, "girou 90°")
	g.soltar()
	g.modo = "escalar"
	g.mostrar(Transform3D(Basis.IDENTITY, Vector3(1, 0, 0)), cam)
	g.comecar("z", _tela(cam, Vector3(1, 0, s)), cam)
	var r3 := g.arrasto(_tela(cam, Vector3(1, 0, s * 2)), cam)
	perto((r3.fator as Vector3).z, 2.0, 1e-3, "escala 2x em z")
	perto((r3.fator as Vector3).x, 1.0, 1e-6, "x fica")
	g.free()
	cam.free()


func teste_criar_e_mexer() -> void:
	var cena: Node = await _abrir()
	var ed: EditorCena = cena.get_node("Editor")
	var f: FerramentaFormas = ed.get_node("Formas")
	verdade(f.ativa(), "modo Formas")
	igual(EditorCena.espaco_de("formas"), "modelar", "no espaço Modelar")
	f.escolher_tipo("caixa")
	var fid := f.criar_em(Vector3(2, 0, 2))
	verdade(fid != "", "criou a forma")
	igual(f.forma_id, fid, "forma escolhida")
	var fm := f.forma()
	perto(float(fm.pecas[0].pos[1]), 0.5, 1e-6, "caixa em cima do chão")
	# peças: Tab e cilindro de subtrair
	f.trocar_edicao()
	verdade(f.editando_pecas, "editando peças")
	f.op_nova = "subtrair"
	f.escolher_tipo("cilindro")
	var pid := f.criar_em(Vector3(2.5, 0, 2))
	igual(f.pecas_sel, [pid], "peça nova escolhida")
	igual(Formas.op(f.peca()), "subtrair", "subtrai")
	perto(float(f.peca().pos[0]), 0.5, 1e-4, "lugar dentro da forma")
	f.escolher_tipo("")
	# gizmo na peça: mover 1 m em x só muda ao soltar
	var xf: Transform3D = f.xf_alvo()
	perto(xf.origin.x, 2.5, 1e-4, "gizmo na peça")
	f._antes = {"forma": f.forma().duplicate(true), "peca": f.peca().duplicate(true)}
	f._arrasto = {"delta": Vector3(1, 0, 0)}
	f._aplicar_arrasto("")
	perto(float(f.peca().pos[0]), 1.5, 1e-4, "peça andou")
	# girar a forma inteira 90° em y: a peça fica no lugar dela dentro da forma
	f.trocar_edicao()
	f._antes = {"forma": f.forma().duplicate(true), "peca": {}}
	f._arrasto = {"eixo": Vector3.UP, "angulo": 90.0}
	f._aplicar_arrasto("")
	perto(float(f.forma().giro[1]), 90.0, 1e-3, "forma girou")
	perto(float((Receita.resolver(ed.dados, Formas.caminho(fid, [pid])) as Dictionary).pos[0]), 1.5, 1e-4, "peça não mudou")
	# escala da peça pelo gizmo
	f.trocar_edicao()
	f.escolher_pecas([pid])
	f._antes = {"forma": f.forma().duplicate(true), "peca": f.peca().duplicate(true)}
	f._arrasto = {"fator": Vector3(1, 2, 1)}
	f._aplicar_arrasto("")
	perto(Formas.xf_da_peca(f.peca()).basis.get_scale().y, 2.0, 1e-3, "escala y 2")
	# painel
	var painel: PainelEditor = cena.get_node("PainelEditor")
	painel.atualizar()
	var sec := painel.secao_formas
	verdade(sec.serve(), "seção no modo Formas")
	igual(sec._lista.item_count, 2, "duas peças na lista")
	sec._mudar({"raio": 0.8}, "raio")
	perto(float(f.peca().raio), 0.8, 1e-6, "raio pelo painel")
	sec._mover(-1)
	igual(f.forma().pecas[0].id, pid, "peça subiu")
	ed.desfazer()
	# duplicar e apagar a forma
	f.trocar_edicao()
	f.duplicar()
	verdade(f.forma_id != fid, "cópia escolhida")
	igual(ed.dados.formas.size(), 2, "duas formas")
	f.apagar()
	igual(ed.dados.formas.size(), 1, "apagou a cópia")
	verdade(Receita.validar(ed.dados).erros.is_empty(), "receita válida: %s" % [Receita.validar(ed.dados).erros])
	arvore.root.remove_child(cena)
	cena.free()
