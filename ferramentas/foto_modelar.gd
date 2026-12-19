extends SceneTree
## Formas modeladas (8B): arco (caixa - cilindro), coluna torneada, portal extrudado com furo, cano
## varrido e torre (cilindro + cone).
##   xvfb-run godot --path . -s res://ferramentas/foto_modelar.gd -- medio /tmp/modelar


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/modelar"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "res://mapas/sala_teste.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(4.0, 1.0, 13.0))
	cam.giro = 0.0
	cam.inclinacao = 25.0
	cam.distancia = 16.0
	cam._atualizar(1.0)
	var t0 := Time.get_ticks_msec()
	_criar(ed, "caixa", Vector3(0, 1.5, 12), {"tam": [3, 3, 0.6]}, [
		["cilindro", {"raio": 1.0, "altura": 1.0, "giro": [90, 0, 0], "pos": [0, -0.6, 0], "op": "subtrair"}],
		["caixa", {"tam": [2, 1.6, 1], "pos": [0, -1.4, 0], "op": "subtrair"}]])
	var perfil_coluna := {"curvas": [{"pontos": [[0, 0], [0.35, 0], [0.35, 0.15], [0.22, 0.25, 0, -0.05, 0, 0.3], [0.2, 2.2], [0.3, 2.3], [0.3, 2.45], [0, 2.45]], "fechado": true}]}
	_criar(ed, "torno", Vector3(4, 0, 12), {"perfil": perfil_coluna, "lados": 20}, [])
	var portal := {"curvas": [Perfil2D.retangulo(Vector2(2, 2.6), Vector2(0, 1.3)),
		_com_op(Perfil2D.circulo(0.5, Vector2(0, 1.6)), "subtrair")]}
	_criar(ed, "extrusao", Vector3(7, 0, 12), {"perfil": portal, "profundidade": 0.3}, [])
	_criar(ed, "varredura", Vector3(0, 0.3, 15), {"perfil": {"curvas": [Perfil2D.circulo(0.12)]},
		"caminho": {"pontos": [[0, 0], [3, 0, -1, 0, 1, 0], [5, 2]], "fechado": false}, "material": "madeira"}, [])
	_criar(ed, "cilindro", Vector3(9, 1.5, 15), {"raio": 1.0, "altura": 3.0, "lados": 16}, [
		["cone", {"raio": 1.3, "altura": 1.5, "pos": [0, 2.25, 0], "material": "telhado"}]])
	var assar: AssarFormas = (cena.get_node("Construtor") as ConstrutorMapa).assar_formas
	while assar.pendentes() > 0:
		await process_frame
	print("formas assadas em %d ms" % (Time.get_ticks_msec() - t0))
	await _foto("%s.png" % pre)
	# espaço Modelar: o arco escolhido, nas peças, com o furo escolhido e o gizmo de girar
	ed.trocar_modo("formas")
	var f: FerramentaFormas = ed.get_node("Formas")
	f.escolher_forma(String(ed.dados.formas[0].id))
	f.trocar_edicao()
	f.escolher_pecas([String(ed.dados.formas[0].pecas[1].id)])
	f.modo_gizmo("girar")
	await _foto("%s_modelar.png" % pre)
	# modo Vetor: estrela no chão com um furo (curva de Bézier) e extrudada ao lado
	ed.trocar_modo("vetor")
	var v: FerramentaVetor = ed.get_node("Vetor")
	v.comecar_plano(Vector3(2, 0.01, 18))
	for i in 10:
		var a := TAU * i / 10.0
		var r := 1.5 if i % 2 == 0 else 0.7
		v.por_ponto(Vector2(cos(a), sin(a)) * r)
	v.fechar()
	v.op_curva = "subtrair"
	v.por_ponto(Vector2(-0.3, 0))
	v.puxar_alcas(Vector2(0, -0.3))
	v.por_ponto(Vector2(0.3, 0))
	v.puxar_alcas(Vector2(0, 0.3))
	v.por_ponto(Vector2(0, 0.35))
	v.fechar()
	var pf := v.perfil()
	v.profundidade = 0.5
	v.extrudar()
	v.comecar_plano(Vector3(6, 0.01, 18))
	v.curvas = pf.curvas
	v.terminar()
	while assar.pendentes() > 0:
		await process_frame
	await _foto("%s_vetor.png" % pre)
	# modo Pintar: musgo na base da torre e no arco, fuligem no portal, neve no topo da coluna
	v.limpar()
	ed.trocar_modo("pintar")
	var pt: FerramentaPintar = ed.get_node("Pintar")
	pt.raio = 0.5
	pt.forca = 0.6
	var tf0 := Time.get_ticks_usec()
	var toques := 0
	for alvo in [[Vector3(9, 0.4, 13.9), 0], [Vector3(1.2, 0.4, 12.3), 0], [Vector3(7.6, 0.5, 12.15), 2], [Vector3(4, 2.35, 12.2), 3]]:
		pt.camada = alvo[1]
		var a := pt.acertar((alvo[0] as Vector3) + Vector3(0, 2, 6), ((alvo[0] as Vector3) - ((alvo[0] as Vector3) + Vector3(0, 2, 6))).normalized())
		if a.is_empty():
			print("pintar: errou ", alvo[0])
			continue
		pt.comecar_traco(a)
		for k in 12:
			var b := pt.acertar((alvo[0] as Vector3) + Vector3(-1.2 + k * 0.2, 2, 6), ((alvo[0] as Vector3) + Vector3(-1.2 + k * 0.2, 0, 0) - ((alvo[0] as Vector3) + Vector3(-1.2 + k * 0.2, 2, 6))).normalized())
			if not b.is_empty() and pt.tocar(b):
				toques += 1
		pt.fim_traco()
	print("pintar: %d toques em %.1f ms" % [toques, (Time.get_ticks_usec() - tf0) / 1000.0])
	await _foto("%s_pintar.png" % pre)
	# modo Detalhes: decals na parede, no chão e na torre
	ed.trocar_modo("detalhes")
	var dt: FerramentaDetalhes = ed.get_node("Detalhes")
	dt.giro_aleatorio = false
	for it in [["rachadura", Vector3(2.5, 1.6, 16), Vector3.FORWARD, 1.4], ["fuligem", Vector3(6.5, 1.4, 16), Vector3.FORWARD, 1.6],
			["limo", Vector3(9.5, 2.3, 16), Vector3.FORWARD, 1.2], ["sangue", Vector3(3.5, 3, 15.5), Vector3.DOWN, 1.0],
			["runa", Vector3(6, 3, 16.5), Vector3.DOWN, 1.4], ["folhas", Vector3(1, 3, 17.5), Vector3.DOWN, 1.5],
			["musgo", Vector3(9, 2.2, 20), Vector3.FORWARD, 1.2], ["pegadas", Vector3(4.5, 3, 18), Vector3.DOWN, 1.2]]:
		dt.escolher_imagem(it[0])
		dt.tamanho = it[3]
		var a := dt.acertar(it[1], it[2])
		if a.is_empty() or dt.colar(a) == "":
			print("detalhes: errou ", it[0])
	print("decals: %d" % ed.construtor.decals.quantos())
	await _foto("%s_detalhes.png" % pre)
	# pincel de detalhes: musgo e sujeira na torre e no arco, folhas no chão
	dt.pincel = true
	var tp0 := Time.get_ticks_usec()
	for it in [[["musgo", "sujeira"], Vector3(9, 0.8, 20), Vector3.FORWARD, 0.9], [["musgo", "limo"], Vector3(-0.6, 0.8, 16), Vector3.FORWARD, 0.8],
			[["folhas"], Vector3(2, 3, 14.5), Vector3.DOWN, 1.6], [["folhas"], Vector3(5, 3, 14), Vector3.DOWN, 1.6]]:
		dt.imagens_pincel = it[0]
		dt.raio_pincel = it[3]
		var a := dt.acertar(it[1], it[2])
		if a.is_empty():
			print("pincel: errou ", it[1])
			continue
		dt.comecar_traco(a)
		dt.fim_traco()
	print("pincel: %d detalhes em %.1f ms" % [Detalhes.contar(ed.dados), (Time.get_ticks_usec() - tp0) / 1000.0])
	await _foto("%s_pincel.png" % pre)
	quit()


func _com_op(c: Dictionary, op: String) -> Dictionary:
	c["op"] = op
	return c


func _criar(ed: EditorCena, tipo: String, pos: Vector3, peca: Dictionary, outras: Array) -> void:
	var r := EdicaoFormas.criar(ed.dados, tipo, pos, {"peca": peca})
	ed.aplicar(r)
	for o in outras:
		var opc: Dictionary = o[1]
		ed.aplicar(EdicaoFormas.por_peca(ed.dados, r.novos[0], String(o[0]), opc))


func _foto(caminho: String) -> void:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(caminho)
