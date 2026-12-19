extends SceneTree
## Etapa 8B na cidade de estresse: 50 formas (8 peças cada, com subtrair), 200 decals e 5 mil detalhes.
## Mede abrir, assar (pior quadro enquanto assa) e os desenhos numa rua.
##   xvfb-run godot --path . -s res://ferramentas/medir_8b.gd -- nivel


func _aplicar(dados: Dictionary, r: Dictionary) -> void:
	for o in r.get("ops", []):
		Operacoes.aplicar(dados, o, 1)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var dados: Dictionary = Receita.ler("res://mapas/cidade_estresse.json").dados
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	# 50 formas: base + 7 peças (2 subtraem), cada uma diferente (sem cache em comum)
	var n_formas := int(args[1]) if args.size() > 1 else 50
	for i in n_formas:
		var p := Vector3(20 + (i % 10) * 16, 0, 20 + floori(i / 10.0) * 30 + 8)
		var r := EdicaoFormas.criar(dados, "caixa", p, {"peca": {"pos": [0, 1, 0], "tam": [3, 2, 3 + i * 0.01]}})
		_aplicar(dados, r)
		var fid := String(r.novos[0])
		var tipos := ["cilindro", "esfera", "cone", "caixa", "cilindro", "prisma", "esfera"]
		for k in tipos.size():
			var o := {"pos": [rng.randf_range(-1.2, 1.2), rng.randf_range(0.5, 2.5), rng.randf_range(-1.2, 1.2)]}
			if k in [1, 4]:
				o.op = "subtrair"
			_aplicar(dados, EdicaoFormas.por_peca(dados, fid, String(tipos[k]), o))
	# 200 decals no chão das ruas
	var lista: Array = []
	for i in 200:
		lista.append({"imagem": String(Decals.IMAGENS[i % Decals.IMAGENS.size()][0]), "pos": Vector3(rng.randf_range(5, 195), 0.0, rng.randf_range(5, 195)),
			"normal": Vector3.UP, "tamanho": rng.randf_range(0.5, 1.5)})
	_aplicar(dados, Decals.criar_varios(dados, lista))
	# 5 mil detalhes
	var pontos: Array = []
	for i in 5000:
		pontos.append({"pos": Vector3(rng.randf_range(2, 198), 0.0, rng.randf_range(2, 198)), "normal": Vector3.UP, "camada": ""})
	_aplicar(dados, Detalhes.pincel(dados, pontos, {"distancia": 0.05}))
	print("formas %d, decals %d, detalhes %d" % [dados.get("formas", []).size(), dados.get("decals", []).size(), Detalhes.contar(dados)])
	Receita.gravar("user://medir_8b.json", dados)
	AssarFormas.esquecer()
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://medir_8b.json"
	var cm: ConstrutorMapa = cena.get_node("Construtor")
	cm.nivel = nivel
	cm.assar_formas.com_disco = false
	var t0 := Time.get_ticks_usec()
	root.add_child(cena)
	await process_frame
	print("abrir + 1º quadro: %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	for ct in cena.find_children("*", "Control", true, false):
		(ct as Control).visible = false
	var pior := 0.0
	var tempos: Array = []
	var quadros := 0
	var ta := Time.get_ticks_usec()
	var t := Time.get_ticks_usec()
	while (cm.assar_formas.pendentes() > 0 or cm.formas_m.esperando() > 0 or quadros < 5) and quadros < 2000:
		await process_frame
		var agora := Time.get_ticks_usec()
		pior = maxf(pior, (agora - t) / 1000.0)
		tempos.append(snappedf((agora - t) / 1000.0, 1.0))
		t = agora
		quadros += 1
	print("assar 50 formas: %d quadros, %.0f ms ao todo, pior quadro %.1f ms" % [quadros, (Time.get_ticks_usec() - ta) / 1000.0, pior])
	print("   quadros: ", tempos.slice(0, 30))
	print("decals %d, detalhes %d, desenhos dos lotes %d" % [cm.decals.quantos(), cm.decals.quantos_detalhes(), cm.decals.desenhos()])
	if DisplayServer.get_name() == "headless":  # sem placa: só as contas
		quit()
		return
	var cmr: CameraMesa = cena.get_node("Camera")
	cmr.centralizar(Vector3(100, 0, 100))
	cmr.giro = 45.0
	cmr.inclinacao = 40.0
	cmr.distancia = 30.0
	cmr._atualizar(1.0)
	for k in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/tmp/medir_8b_%s.png" % nivel)
	print("rua: %d desenhos, %d triângulos" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	var pf := 0.0
	t = Time.get_ticks_usec()
	for k in 60:
		await process_frame
		var agora := Time.get_ticks_usec()
		pf = maxf(pf, (agora - t) / 1000.0)
		t = agora
	print("parado 60 quadros: pior %.1f ms" % pf)
	quit()
