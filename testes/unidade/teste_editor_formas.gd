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


## B4: modo Vetor (desenhar curvas no plano e virar extrusão, torno e varredura).
func teste_vetor() -> void:
	var cena: Node = await _abrir()
	var ed: EditorCena = cena.get_node("Editor")
	ed.trocar_modo("vetor")
	var v: FerramentaVetor = ed.get_node("Vetor")
	verdade(v.ativa(), "modo Vetor")
	igual(EditorCena.espaco_de("vetor"), "modelar", "Vetor no Modelar")
	# extrusão no chão
	v.plano_tipo = "chao"
	v.comecar_plano(Vector3(3, 0, 3))
	verdade(v.extrudar() == "", "sem curva não extruda")
	verdade(v.aviso != "", "avisa por quê")
	for q in [Vector2(0, 0), Vector2(2, 0), Vector2(2, 1), Vector2(0, 1)]:
		v.por_ponto(q)
	v.fechar()
	igual(v.curvas.size(), 1, "uma curva")
	verdade(bool(v.curvas[0].fechado), "fechada")
	v.op_curva = "subtrair"
	for q in [Vector2(0.5, 0.25), Vector2(1, 0.25), Vector2(1, 0.75)]:
		v.por_ponto(q)
	v.puxar_alcas(Vector2(0.2, 0))
	igual((v.curvas[1].pontos[-1] as Array).size(), 6, "ponto com alças")
	v.fechar()
	igual(String(v.curvas[1].get("op", "")), "subtrair", "buraco")
	var polys := Perfil2D.poligonos(v.perfil())
	var buracos := polys.filter(func(x: Dictionary) -> bool: return bool(x.buraco))
	igual(polys.size() - buracos.size(), 1, "um contorno")
	verdade(buracos.size() >= 1, "com buraco")
	v.profundidade = 0.4
	var fid := v.extrudar()
	verdade(fid != "", "extrudou")
	igual(v.curvas.size(), 0, "desenho limpo")
	var f := EdicaoFormas.forma(ed.dados, fid)
	var p: Dictionary = f.pecas[0]
	igual(String(p.tipo), "extrusao", "peça de extrusão")
	perto(float(p.giro[0]), -90.0, 1e-6, "deitada no chão")
	perto(float(p.pos[1]), 0.2, 1e-6, "em cima do chão")
	var cx := Formas.caixa(f.pecas)
	perto(cx.position.y, 0.0, 1e-3, "base no chão")
	perto(cx.size.y, 0.4, 1e-3, "altura = espessura")
	perto(cx.position.z, -1.0, 1e-3, "v do plano = -z")
	# editar o perfil da peça
	verdade(v.editar_peca(fid, String(p.id)), "editar perfil")
	igual(v.curvas.size(), 2, "curvas da peça")
	v.curvas.remove_at(1)
	v.aplicar_na_peca()
	p = EdicaoFormas.forma(ed.dados, fid).pecas[0]
	igual((p.perfil.curvas as Array).size(), 1, "buraco tirado")
	ed.desfazer()
	p = EdicaoFormas.forma(ed.dados, fid).pecas[0]
	igual((p.perfil.curvas as Array).size(), 2, "desfazer volta o buraco")
	v.limpar()
	# torno só na parede
	v.comecar_plano(Vector3(6, 0, 0))
	for q in [Vector2(0, 0), Vector2(0.5, 0), Vector2(0.3, 1)]:
		v.por_ponto(q)
	v.fechar()
	igual(v.tornear(), "", "torno no chão não")
	v.limpar()
	v.plano_tipo = "parede"
	v.comecar_plano(Vector3(6, 0, 0))
	for q in [Vector2(0, 0), Vector2(0.5, 0), Vector2(0.3, 1), Vector2(0, 1)]:
		v.por_ponto(q)
	v.fechar()
	var tid := v.tornear()
	verdade(tid != "", "torneou")
	var tc := Formas.caixa(EdicaoFormas.forma(ed.dados, tid).pecas)
	perto(tc.size.y, 1.0, 0.02, "torno de 1 m")
	verdade(tc.size.x > 0.98 and tc.size.x < 1.42, "raio 0,5 (caixa girada): %s" % tc.size.x)
	# varredura aberta no chão
	v.plano_tipo = "chao"
	v.comecar_plano(Vector3(0, 0, 8))
	for q in [Vector2(0, 0), Vector2(2, 0), Vector2(2, 2)]:
		v.por_ponto(q)
	v.terminar()
	verdade(not bool(v.curvas[0].fechado), "curva aberta")
	v.raio_varredura = 0.15
	var sid := v.varrer()
	verdade(sid != "", "varreu")
	var sp: Dictionary = EdicaoFormas.forma(ed.dados, sid).pecas[0]
	igual(String(sp.tipo), "varredura", "peça de varredura")
	perto(float(sp.caminho.pontos[2][1]), -2.0, 1e-6, "caminho em z da peça")
	# editar o caminho
	verdade(v.editar_peca(sid, String(sp.id), "caminho"), "editar caminho")
	igual(v.curvas.size(), 1, "uma curva de caminho")
	v.curvas[0].pontos.append([0.0, -2.0])
	v.aplicar_na_peca()
	sp = EdicaoFormas.forma(ed.dados, sid).pecas[0]
	igual((sp.caminho.pontos as Array).size(), 4, "caminho com 4 pontos")
	# painel
	var painel: PainelEditor = cena.get_node("PainelEditor")
	painel.atualizar()
	verdade(painel.secao_vetor.serve(), "seção Vetor no modo")
	verdade(Receita.validar(ed.dados).erros.is_empty(), "receita válida: %s" % [Receita.validar(ed.dados).erros])
	arvore.root.remove_child(cena)
	cena.free()


## B5: a forma barra no editor e o Bloqueios acompanha mover e trocar "No jogo".
func teste_forma_barra_no_editor() -> void:
	var cena: Node = await _abrir()
	var ed: EditorCena = cena.get_node("Editor")
	var f: FerramentaFormas = ed.get_node("Formas")
	f.escolher_tipo("caixa")
	var fid := f.criar_em(Vector3(20.5, 0, 20.5))
	f.escolher_tipo("")
	f.mudar_forma({"escala": [1, 2.5, 1]})
	verdade(ed.bloqueios().cruza(Vector2(18.5, 20.5), Vector2(22.5, 20.5)), "caixa de 2,5 m barra")
	f.mudar_forma({"pos": [25.5, 0, 20.5]})
	verdade(not ed.bloqueios().cruza(Vector2(18.5, 20.5), Vector2(22.5, 20.5)), "moveu: livre")
	verdade(ed.bloqueios().cruza(Vector2(23.5, 20.5), Vector2(27.5, 20.5)), "barra no lugar novo")
	var painel: PainelEditor = cena.get_node("PainelEditor")
	painel.atualizar()
	var sec := painel.secao_formas
	sec._barra.select(3)
	sec._barra.item_selected.emit(3)
	igual(String(f.forma().barra), "nada", "No jogo: nada")
	verdade(not ed.bloqueios().cruza(Vector2(23.5, 20.5), Vector2(27.5, 20.5)), "nada não barra")
	sec._barra.item_selected.emit(0)
	verdade(not f.forma().has("barra"), "auto tira o campo")
	f.mudar_forma({"escala": [1, 0.4, 1]})
	var t := ed.bloqueios().topos_em(Vector2(25.5, 20.5))
	igual(t.size(), 1, "baixa vira chão")
	igual(String(t[0].id), fid, "o chão é da forma")
	arvore.root.remove_child(cena)
	cena.free()


## B6: pintar camadas numa forma (pincel, receita, desfazer, material da forma).
func teste_pintar() -> void:
	var cena: Node = await _abrir()
	var ed: EditorCena = cena.get_node("Editor")
	var f: FerramentaFormas = ed.get_node("Formas")
	f.escolher_tipo("caixa")
	var fid := f.criar_em(Vector3(20.5, 0, 20.5))
	f.escolher_tipo("")
	var assar := ed.construtor.assar_formas
	for i in 20:
		if assar.pendentes() == 0 and ed.construtor.formas_m.no(fid).mesh != null:
			break
		await arvore.process_frame
	ed.trocar_modo("pintar")
	var p: FerramentaPintar = ed.get_node("Pintar")
	verdade(p.ativa(), "modo Pintar")
	var a := p.acertar(Vector3(20.5, 5, 20.5), Vector3.DOWN)
	igual(String(a.get("forma", "")), fid, "acerta a forma pelo triângulo")
	perto(float((a.get("ponto", Vector3.ZERO) as Vector3).y), 1.0, 1e-3, "no topo da caixa")
	verdade(p.acertar(Vector3(22.5, 5, 20.5), Vector3.DOWN).is_empty(), "fora não acerta")
	p.camada = 1
	p.comecar_traco(a)
	var mi := ed.construtor.formas_m.no(fid)
	verdade(ed.construtor.formas_m.textura_pintura(fid) != null, "pintura ao vivo antes da receita")
	var mp := mi.get_surface_override_material(0)
	verdade(mp is ShaderMaterial and (mp as ShaderMaterial).get_shader_parameter("com_pintura") == true, "material pintado")
	p.tocar(p.acertar(Vector3(20.7, 5, 20.5), Vector3.DOWN))
	verdade(not PinturaFormas.tem(EdicaoFormas.forma(ed.dados, fid)), "receita só no fim")
	p.fim_traco()
	var fm := EdicaoFormas.forma(ed.dados, fid)
	verdade(PinturaFormas.tem(fm), "pintura na receita")
	var uso := PinturaFormas.uso(PinturaFormas.bytes(fm.pintura))
	verdade(float(uso[1]) > 0.0 and float(uso[0]) == 0.0, "só a camada 2: %s" % [uso])
	verdade(Receita.validar(ed.dados).erros.is_empty(), "receita válida")
	# camadas: cor
	p.mudar_camada(1, {"cor": "#ff0000"})
	igual(String(EdicaoFormas.forma(ed.dados, fid).pintura.camadas[1].cor), "#ff0000", "cor da camada")
	var painel: PainelEditor = cena.get_node("PainelEditor")
	painel.atualizar()
	verdade(painel.secao_pintar.serve(), "seção Pintar")
	verdade(not painel.secao_pintar._tirar.disabled, "pode tirar")
	# apagar com Ctrl
	p.comecar_traco(a, true)
	p.forca = 1.0
	p.raio = 2.0
	p.tocar(a)
	p.fim_traco()
	perto(float(PinturaFormas.uso(PinturaFormas.bytes(EdicaoFormas.forma(ed.dados, fid).pintura))[1]), 0.0, 1e-6, "apagou")
	ed.desfazer()
	verdade(float(PinturaFormas.uso(PinturaFormas.bytes(EdicaoFormas.forma(ed.dados, fid).pintura))[1]) > 0.0, "desfazer volta a tinta")
	p.tirar_pintura()
	verdade(not PinturaFormas.tem(EdicaoFormas.forma(ed.dados, fid)), "tirou")
	await arvore.process_frame
	var m0 := mi.get_surface_override_material(0) as ShaderMaterial
	verdade(m0 == null or m0.get_shader_parameter("com_pintura") != true, "material do mapa de volta")
	arvore.root.remove_child(cena)
	cena.free()


func teste_salvar_como_asset() -> void:
	var cena: Node = await _abrir()
	var ed: EditorCena = cena.get_node("Editor")
	var f: FerramentaFormas = ed.get_node("Formas")
	verdade(f.salvar_como_asset().has("erro"), "sem forma escolhida: erro")
	f.escolher_tipo("caixa")
	var fid := f.criar_em(Vector3(30.5, 0, 30.5))
	f.escolher_tipo("")
	f.escolher_forma(fid)
	f.mudar_forma({"escala": 2.0, "nome": "Bloco teste"})
	var assar := ed.construtor.assar_formas
	for i in 20:
		if assar.pendentes() == 0 and ed.construtor.formas_m.no(fid).mesh != null:
			break
		await arvore.process_frame
	var r := f.salvar_como_asset("moveis")
	igual(r.get("erro", ""), "", "salvou")
	var id := String(r.get("id", ""))
	var e := Catalogo.padrao().de(id)
	igual(String(e.get("nome", "")), "Bloco teste", "nome da forma")
	igual(e.get("partes", []), ["pedra"], "parte pelo material do mapa")
	verdade("forma" in e.get("tags", []), "tag forma")
	perto(float(e.tamanho[0]), 2.0, 0.02, "escala da forma entra no tamanho")
	perto(float(e.tamanho[1]), 2.0, 0.02, "altura")
	var mod := BibliotecaAssets.modelo(id)
	verdade(not mod.is_empty(), "o modelo carrega")
	var cx: AABB = mod.caixa
	perto(cx.position.y, 0.0, 0.01, "base no chão")
	perto(cx.get_center().x, 0.0, 0.01, "meio no centro")
	var m: Mesh = mod.pecas[0].malha
	var uv: PackedVector2Array = m.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	verdade(uv.size() > 0, "tem UV em metros")
	# a forma no mapa fica como estava
	verdade(not EdicaoFormas.forma(ed.dados, fid).is_empty(), "forma continua no mapa")
	verdade(ImportarAsset.apagar(id), "tirou o asset do teste")
	arvore.root.remove_child(cena)
	cena.free()
