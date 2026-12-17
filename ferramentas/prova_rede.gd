extends SceneTree
## Prova de rede: duas cópias do app no mesmo PC trocando comandos (rodar as duas ao mesmo tempo).
##   godot --headless --path . -s res://ferramentas/prova_rede.gd -- mestre
##   godot --headless --path . -s res://ferramentas/prova_rede.gd -- jogador
## O mestre desenha uma sala com porta; o jogador põe um token, anda e abre a porta. As duas imprimem
## a impressão digital (md5) da receita e o estado: têm que sair iguais.

const PORTA := 24691


func _initialize() -> void:
	var papel: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "mestre"
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://prova_rede_%s.json" % papel
	if FileAccess.file_exists(ed.arquivo):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ed.arquivo))
	root.add_child(cena)
	await process_frame
	ed.abrir()
	if papel == "mestre":
		ed.sala.hospedar(PORTA)
		print("[mestre] esperando o jogador na porta %d" % PORTA)
		if not await _esperar(func(): return ed.sala.pares().size() > 0, 15000):
			return _fim(ed, papel, "ninguém entrou")
		await _esperar(func(): return false, 300)
		var r := EdicaoParedes.sala(ed.dados, ed.andar, Vector2(0, 0), Vector2(6, 4))
		ed.aplicar(r)
		var A: Dictionary = Receita.resolver(ed.dados, ed.andar)
		var t := EdicaoParedes.trecho_perto(A, Vector2(3.75, 0), 0.01)
		var nos := Planta.pontos(A)
		var d: float = nos[String(EdicaoParedes._trecho(A, t.id).de)].distance_to(Vector2(3.75, 0))  # meio da casa 2 (grade de 1,5 m)
		ed.aplicar(EdicaoParedes.por_abertura(ed.dados, ed.andar, t.id, d, "porta"))
		print("[mestre] desenhei a sala com porta")
		await _esperar(func(): return ed.estado.tokens.has("k1") and ed.estado.casa_do_token("k1") == Vector2i(2, -1), 10000)
	else:
		await _esperar(func(): return false, 500)
		ed.sala.entrar("127.0.0.1", PORTA)
		if not await _esperar(func(): return ed.sala.conectado(), 10000):
			return _fim(ed, papel, "não conectou")
		print("[jogador] conectado")
		if not await _esperar(func(): return not ed.estado.portas.is_empty(), 10000):
			return _fim(ed, papel, "não chegou a sala do mestre")
		print("[jogador] recebi a sala do mestre")
		ed.aplicar({"ops": [Operacoes.cria(["tokens_iniciais"], {"id": "k1", "nome": "Jogador", "casa": [2, 1], "tamanho": 1})], "nome": "token"})
		var porta: String = ed.estado.portas.keys()[0]
		ed.estado.abrir_porta(porta, true)
		var cam := Caminho.achar(ed.bloqueios(), ed.grade, Vector2i(2, 1), Vector2i(2, -1))
		ed.estado.por_token("k1", Vector2i(2, -1), cam)
		print("[jogador] abri a porta e saí por ela (%d casas)" % Caminho.casas(ed.grade, cam))
	await _esperar(func(): return false, 1000)
	_fim(ed, papel, "")


func _fim(ed: EditorCena, papel: String, erro: String) -> void:
	if erro != "":
		print("[%s] ERRO: %s" % [papel, erro])
	var portas := []
	for id in ed.estado.portas:
		portas.append("%s=%s" % [id, "aberta" if ed.estado.portas[id] else "fechada"])
	var onde := "-"
	if ed.estado.tokens.has("k1"):
		onde = str(ed.estado.casa_do_token("k1"))
	print("[%s] receita %s · portas %s · token k1 %s" % [papel, Receita.para_texto(ed.dados).md5_text().left(10), ",".join(portas), onde])
	ed.sala.sair()
	quit(1 if erro != "" else 0)


func _esperar(cond: Callable, ms: int) -> bool:
	var fim := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < fim:
		if cond.call():
			return true
		await process_frame
	return bool(cond.call())
