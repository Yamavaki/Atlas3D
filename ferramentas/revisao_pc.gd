extends Node
## Revisão no PC (com placa de vídeo): abre a cidade de estresse com formas, decals e detalhes, passa por
## cada modo do editor e pelo Jogar (escolher token, prévia, andar), mede os quadros e grava prints.
## Rodar a cena ferramentas/revisao_pc.tscn (nível na propriedade "nivel"). Saída: res://_revisao/
## (com .gdignore: o Godot não importa) e o resumo no Output. Fecha sozinho no fim.

@export var nivel := "medio"

const PASTA := "res://_revisao/"
var cena: Node
var ed: EditorCena
var cm: ConstrutorMapa
var cam: CameraMesa
var linhas: Array[String] = []


func _diz(s: String) -> void:
	print(s)
	linhas.append(s)


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PASTA))
	var gi := FileAccess.open(PASTA + ".gdignore", FileAccess.WRITE)
	gi.close()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	await get_tree().process_frame
	_diz("== Revisão no PC, nível %s, %s, %d threads ==" % [nivel, RenderingServer.get_video_adapter_name(), OS.get_processor_count()])
	var dados := _receita()
	Receita.gravar("user://revisao_pc.json", dados)
	cena = load("res://cenas/editor_paredes.tscn").instantiate()
	ed = cena.get_node("Editor")
	ed.arquivo = "user://revisao_pc.json"
	cm = cena.get_node("Construtor")
	cm.nivel = nivel
	cam = cena.get_node("Camera")
	cm.mapa_construido.connect(func(i: Dictionary) -> void: _diz("fases da montagem (ms): %s" % str(i.get("fases_ms", {}))), CONNECT_ONE_SHOT)
	var t0 := Time.get_ticks_usec()
	add_child(cena)
	await get_tree().process_frame
	_diz("abrir (montar + 1º quadro): %.0f ms" % _ms(t0))
	var t1 := Time.get_ticks_usec()
	var tempos: Array = []
	while cm.assar_formas.pendentes() > 0 or cm.formas_m.esperando() > 0 or tempos.size() < 10:
		var t := Time.get_ticks_usec()
		await get_tree().process_frame
		tempos.append(_ms(t))
		if tempos.size() > 600:
			break
	_diz("assentar (formas assadas): %d quadros, %.0f ms; %s; primeiros %s" % [tempos.size(), _ms(t1), _stats(tempos), str(tempos.slice(0, 4).map(func(x): return roundi(x)))])
	# vistas fixas no modo Parede
	ed.trocar_modo("parede")
	await _vista("cidade_inteira", Vector3(100, 0, 100), 20.0, 55.0, 200.0)
	await _vista("rua", Vector3(100, 0, 70), 45.0, 40.0, 30.0)
	await _vista("formas", Vector3(100, 0, 68), 200.0, 35.0, 22.0)
	await _vista("decals_detalhes", Vector3(92, 0, 66), 30.0, 50.0, 9.0)
	for m in ["terreno", "grupos", "objetos", "espalhar", "materiais", "formas", "vetor", "pintar", "detalhes"]:
		var t := Time.get_ticks_usec()
		ed.trocar_modo(m)
		var custo := _ms(t)
		await _vista("modo_" + m, Vector3(100, 0, 70), 45.0, 40.0, 30.0, "trocar %.1f ms" % custo)
	await _jogar()
	var f := FileAccess.open(PASTA + "relatorio_%s.txt" % nivel, FileAccess.WRITE)
	f.store_string("\n".join(linhas))
	f.close()
	_diz("FIM")
	get_tree().quit()


func _ms(t0: int) -> float:
	return (Time.get_ticks_usec() - t0) / 1000.0


func _stats(t: Array) -> String:
	if t.is_empty():
		return "-"
	var o := t.duplicate()
	o.sort()
	return "mediana %.1f ms, p90 %.1f, pior %.1f" % [o[floori(o.size() / 2.0)], o[floori(o.size() * 0.9)], o[-1]]


func _quadros(n: int) -> Array:
	var tempos: Array = []
	for i in n:
		var t := Time.get_ticks_usec()
		await get_tree().process_frame
		tempos.append(_ms(t))
	return tempos


func _vista(nome: String, centro: Vector3, giro: float, incl: float, dist: float, extra := "") -> void:
	cam.centralizar(centro)
	cam.giro = giro
	cam.inclinacao = incl
	cam.distancia = dist
	cam._atualizar(1.0)
	await _quadros(20)
	var tempos := await _quadros(60)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(PASTA + "%s_%s.png" % [nivel, nome]))
	_diz("%-22s %s; %d desenhos, %d mil tri; CPU render %.1f ms, GPU %.1f ms %s" % [nome, _stats(tempos),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		roundi(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0),
		RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()),
		RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()), extra])


func _jogar() -> void:
	var fj: FerramentaJogo = cena.get_node("Jogo")
	var t := Time.get_ticks_usec()
	ed.trocar_modo("jogar")
	_diz("trocar para Jogar: %.1f ms" % _ms(t))
	await _quadros(10)
	var id := "k4"
	t = Time.get_ticks_usec()
	fj.escolhido = id
	ed.ver_como_token(id)
	var custo := _ms(t)
	var depois := await _quadros(30)
	_diz("escolher token: %.1f ms; depois: %s; primeiros %s" % [custo, _stats(depois), str(depois.slice(0, 4).map(func(x): return roundi(x)))])
	var tk: Dictionary = ed.estado.tokens[id]
	var bl := ed.bloqueios()
	var pior_previa := 0.0
	for k in 6:
		var casa: Vector2i = tk.casa + Vector2i(k - 3, -6)
		var p := ed.grade.centro(casa, 1)
		fj.mouse_tela = cam.camera.unproject_position(Vector3(p.x, bl.chao_em(p), p.y))
		t = Time.get_ticks_usec()
		fj._ultima_previa_ms = -100000
		fj._ao_mover()
		pior_previa = maxf(pior_previa, _ms(t))
		await _quadros(4)
	_diz("prévia do caminho (6 casas do mouse): pior %.1f ms" % pior_previa)
	t = Time.get_ticks_usec()
	var foi := fj.andar_ate(fj._casa, fj._cota)
	_diz("andar_ate %s: %.1f ms" % [foi, _ms(t)])
	var andando := await _quadros(45)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(PASTA + "%s_jogar_andando.png" % nivel))
	andando.append_array(await _quadros(45))
	_diz("andando (90 quadros): %s" % _stats(andando))
	await _vista("jogar_rua", Vector3(100, 0, 70), 45.0, 40.0, 30.0)
	await _vista("jogar_formas", Vector3(100, 0, 68), 200.0, 35.0, 22.0)


## Cidade de estresse + 20 formas (com subtrair, uma pintada) na praça, 120 decals e 3 mil detalhes.
func _receita() -> Dictionary:
	var dados: Dictionary = Receita.ler("res://mapas/cidade_estresse.json").dados
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	var tipos := ["cilindro", "esfera", "cone", "caixa", "prisma"]
	var n := 0
	for x in [88.0, 92.0, 108.0, 112.0]:
		for z in [60.0, 64.0, 68.0, 76.0, 80.0]:
			var r := EdicaoFormas.criar(dados, "caixa", Vector3(x, 0, z), {"nome": "Forma %d" % n, "peca": {"pos": [0, 0.75, 0], "tam": [2.4, 1.5 + n * 0.02, 2.4]}})
			_aplicar(dados, r)
			var fid := String(r.novos[0])
			for k in 4:
				var o := {"pos": [rng.randf_range(-0.8, 0.8), rng.randf_range(1.0, 2.2), rng.randf_range(-0.8, 0.8)]}
				if k == 1:
					o.op = "subtrair"
				_aplicar(dados, EdicaoFormas.por_peca(dados, fid, String(tipos[(n + k) % tipos.size()]), o))
			if n == 0:
				var f: Dictionary = dados.formas[-1]
				var p := PinturaFormas.nova(Formas.caixa(f.pecas))
				var b := PinturaFormas.bytes(p)
				PinturaFormas.pincel(p, b, Vector3(0, 1.5, 0), 1.2, 0, 1.0)
				p.dados = PinturaFormas.codificar(b)
				f["pintura"] = p
			n += 1
	var lista: Array = []
	for i in 120:
		lista.append({"imagem": String(Decals.IMAGENS[i % Decals.IMAGENS.size()][0]), "pos": Vector3(rng.randf_range(84, 116), 0.0, rng.randf_range(56, 84)),
			"normal": Vector3.UP, "tamanho": rng.randf_range(0.5, 1.5)})
	_aplicar(dados, Decals.criar_varios(dados, lista))
	var pontos: Array = []
	for i in 3000:
		pontos.append({"pos": Vector3(rng.randf_range(84, 116), 0.0, rng.randf_range(56, 84)), "normal": Vector3.UP, "camada": ""})
	_aplicar(dados, Detalhes.pincel(dados, pontos, {"distancia": 0.05}))
	_diz("receita: %d casas, %d formas, %d decals, %d detalhes, %d objetos" % [dados.construcoes.size(), dados.formas.size(),
		dados.decals.size(), Detalhes.contar(dados), dados.get("objetos", []).size()])
	return dados


func _aplicar(dados: Dictionary, r: Dictionary) -> void:
	for o in r.get("ops", []):
		Operacoes.aplicar(dados, o, 1)
