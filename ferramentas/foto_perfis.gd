extends SceneTree
## Print dos perfis e acabamentos (Etapa 6.5): torre redonda com ameias, muralha, casa com embasamento,
## cornija e friso, terraço com balaustrada e meia parede.
## Uso: xvfb-run godot --path . -s res://ferramentas/foto_perfis.gd -- nivel prefixo
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/perfis"
	var dados := Receita.nova("Perfis", 1.0)
	var exemplo := Receita.ler("res://mapas/sobrado_teste.json")
	if exemplo.erros.is_empty():
		dados.materiais = exemplo.dados.get("materiais", {}).duplicate(true)
	var h := Historico.new(dados)
	var AC := EdicaoParedes.ACABAMENTOS
	# casa 6 x 5 com embasamento, friso e cornija; porta e janela
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(6, 5), {
		"acabamentos": [AC.embasamento.duplicate(), AC.cornija.duplicate(), AC.friso.duplicate(), AC.rodape.duplicate()]})
	h.exec(r.ops, r.nome)
	var cam: Array = r.andar
	var A: Dictionary = Receita.resolver(dados, cam)
	var nos := Planta.pontos(A)
	for t in A.trechos:
		var a: Vector2 = nos[String(t.de)]
		var b: Vector2 = nos[String(t.para)]
		if absf(a.y - 5) < 1e-4 and absf(b.y - 5) < 1e-4:
			var rp := EdicaoParedes.por_abertura(dados, cam, String(t.id), 2.0, "porta")
			h.exec(rp.ops, rp.nome)
			var rj := EdicaoParedes.por_abertura(dados, cam, String(t.id), 4.5, "janela")
			h.exec(rj.ops, rj.nome)
	# torre redonda com ameias (muralha de 5 m) e cornija
	var rt := EdicaoParedes.sala_redonda(dados, cam, Vector2(11, 2.5), 2.5, {"perfil": "ameia", "altura_m": 5.0,
		"espessura_m": 0.5, "acabamentos": [AC.cornija.duplicate(), AC.embasamento.duplicate()]})
	h.exec(rt.ops, rt.nome)
	# muralha reta ligando a torre
	var rm := EdicaoParedes.desenhar(dados, cam, Vector2(13.5, 2.5), Vector2(20, 2.5), {"perfil": "ameia", "altura_m": 4.0, "espessura_m": 0.6})
	h.exec(rm.ops, rm.nome)
	# terraço: balaustrada e meia parede
	var rb := EdicaoParedes.desenhar(dados, cam, Vector2(0, 8), Vector2(6, 8), {"perfil": "balaustrada"})
	h.exec(rb.ops, rb.nome)
	var rmp := EdicaoParedes.desenhar(dados, cam, Vector2(8, 8), Vector2(14, 8), {"perfil": "meia"})
	h.exec(rmp.ops, rmp.nome)
	Receita.gravar("user://foto_perfis.json", dados)
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://foto_perfis.json"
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
	for v in [[Vector3(10, 0, 5), 20.0, 40.0, 24.0], [Vector3(10, 0, 4), 160.0, 35.0, 22.0], [Vector3(11, 1.5, 2.5), 160.0, 15.0, 7.0], [Vector3(3, 0, 6), 20.0, 30.0, 13.0]]:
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
