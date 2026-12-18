extends SceneTree
## Print das formas da Etapa 6 (ajustes): círculo + retângulo somados, retângulo com metade tirada por um
## círculo, cantos arredondado e chanfrado, parede curva puxada pelo fim.
## Uso: xvfb-run godot --path . -s res://ferramentas/foto_formas.gd -- nivel prefixo
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var nivel: String = args[0] if args.size() > 0 else "medio"
	var pre: String = args[1] if args.size() > 1 else "/tmp/formas"
	var dados := Receita.nova("Formas", 1.0)
	var ex := Receita.ler("res://mapas/sobrado_teste.json")
	if ex.erros.is_empty():
		dados.materiais = ex.dados.get("materiais", {}).duplicate(true)
	var h := Historico.new(dados)
	var AC := EdicaoParedes.ACABAMENTOS
	var opc := {"acabamentos": [AC.embasamento.duplicate(), AC.cornija.duplicate()]}
	# 1) círculo + retângulo = um cômodo
	var r := EdicaoParedes.sala_redonda(dados, [], Vector2(3, 3), 3.0, opc)
	h.exec(r.ops, r.nome)
	var cam: Array = r.andar
	_faz(h, EdicaoParedes.sala_combinada(dados, cam, {"tipo": "retangulo", "a": Vector2(3, 1), "b": Vector2(10, 5)}, "somar", opc))
	# 2) retângulo com cantos arredondado e chanfrado
	_faz(h, EdicaoParedes.sala(dados, cam, Vector2(13, 0), Vector2(20, 6), opc))
	var A: Dictionary = Receita.resolver(dados, cam)
	_faz(h, EdicaoParedes.canto(dados, cam, String(EdicaoParedes.no_perto(A, Vector2(20, 0), 0.1).id), 2.0, "arco"))
	A = Receita.resolver(dados, cam)
	_faz(h, EdicaoParedes.canto(dados, cam, String(EdicaoParedes.no_perto(A, Vector2(20, 6), 0.1).id), 1.5, "chanfro"))
	# 3) retângulo com um círculo tirado (meia-lua)
	_faz(h, EdicaoParedes.sala(dados, cam, Vector2(0, 9), Vector2(8, 15), opc))
	_faz(h, EdicaoParedes.sala_combinada(dados, cam, {"tipo": "circulo", "c": Vector2(8, 12), "r": 2.5}, "tirar", opc))
	# 4) parede curva puxada pelo fim (meia volta suave)
	_faz(h, EdicaoParedes.desenhar(dados, cam, Vector2(12, 10), Vector2(19, 13), {"curva_m": Arco.flecha_pela_tangente(Vector2(12, 10), Vector2(19, 13), Vector2(1, 1.5))}))
	Receita.gravar("user://foto_formas.json", dados)
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://foto_formas.json"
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
	for v in [[Vector3(10, 0, 7), 0.0, 70.0, 26.0], [Vector3(10, 0, 7), 20.0, 40.0, 24.0]]:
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


func _faz(h: Historico, r: Dictionary) -> void:
	if r.get("ops", []).is_empty():
		push_warning("sem efeito: %s" % r.get("nome", "?"))
		return
	h.exec(r.ops, r.nome)
