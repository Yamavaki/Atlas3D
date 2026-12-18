extends SceneTree
## Print das paredes curvas: sala com parede curva e porta, e uma torre redonda (4 quartos de círculo).
## Uso: xvfb-run godot --path . -s res://ferramentas/foto_parede_curva.gd -- nivel prefixo
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/parede_curva"
	var dados := Receita.nova("Paredes curvas", 1.0)
	var h := Historico.new(dados)
	# sala 6 x 5 com a parede da frente curvada para fora e uma porta no meio dela
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(6, 5))
	h.exec(r.ops, r.nome)
	var cam: Array = r.andar
	_curvar(dados, h, cam, func(a: Vector2, b: Vector2) -> bool: return absf(a.y - 5) < 1e-4 and absf(b.y - 5) < 1e-4, Vector2(3, 6.5))
	var A: Dictionary = Receita.resolver(dados, cam)
	for t in A.trechos:
		if absf(float(t.get("curva_m", 0))) > 0.1:
			var nos := Planta.pontos(A)
			var L := Arco.comprimento(nos[String(t.de)], nos[String(t.para)], float(t.curva_m))
			var rp := EdicaoParedes.por_abertura(dados, cam, String(t.id), L * 0.5, "porta")
			h.exec(rp.ops, rp.nome)
			var rj := EdicaoParedes.por_abertura(dados, cam, String(t.id), L * 0.2, "janela")
			h.exec(rj.ops, rj.nome)
	# torre redonda: quadrado 4 x 4 com as 4 paredes em quarto de círculo (raio 2,83)
	var r2 := EdicaoParedes.sala(dados, cam, Vector2(9, 0), Vector2(13, 4))
	h.exec(r2.ops, r2.nome)
	var centro := Vector2(11, 2)
	var raio := 2.0 * sqrt(2.0)
	_curvar(dados, h, cam, func(a: Vector2, b: Vector2) -> bool: return a.x > 8.5 and b.x > 8.5, centro, raio)
	Receita.gravar("user://foto_curva.json", dados)
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://foto_curva.json"
	(cena.get_node("Construtor") as ConstrutorMapa).nivel = nivel
	root.add_child(cena)
	await process_frame
	await process_frame
	ed.ver_tudo = true
	ed._atualizar_corte()
	for ct in cena.find_children("*", "Control", true, false):
		(ct as Control).visible = false
	var cmr: CameraMesa = cena.get_node("Camera")
	var i := 0
	for v in [[Vector3(6.5, 0, 3), 200.0, 50.0, 18.0], [Vector3(6.5, 0, 3), 20.0, 40.0, 16.0]]:
		cmr.centralizar(v[0])
		cmr.giro = v[1]
		cmr.inclinacao = v[2]
		cmr.distancia = v[3]
		cmr._atualizar(1.0)
		for k in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_%s_%d.png" % [pre, nivel, i])
		i += 1
	quit()


## Curva as paredes que passam no filtro. Com raio > 0: arco do círculo de centro alvo; senão a alça vai em alvo.
func _curvar(dados: Dictionary, h: Historico, cam: Array, filtro: Callable, alvo: Vector2, raio := 0.0) -> void:
	var A: Dictionary = Receita.resolver(dados, cam)
	var nos := Planta.pontos(A)
	for t in A.trechos:
		var a: Vector2 = nos[String(t.de)]
		var b: Vector2 = nos[String(t.para)]
		if not filtro.call(a, b):
			continue
		var f := 0.0
		if raio > 0.0:
			var meio := (a + b) * 0.5
			var fora := meio + (meio - alvo).normalized() * (raio - meio.distance_to(alvo))
			f = Arco.flecha_pela_alca(a, b, fora)
		else:
			f = Arco.flecha_pela_alca(a, b, alvo)
		var rc := EdicaoParedes.mudar_trecho(dados, cam, String(t.id), {"curva_m": f})
		h.exec(rc.ops, rc.nome)
