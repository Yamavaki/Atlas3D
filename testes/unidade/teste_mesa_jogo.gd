extends TesteBase
## Etapa 3, pelo lado de quem usa: pôr porta e janela pelo mouse, abrir a porta e andar com o token.
## Critério de pronto: o token não atravessa parede nem janela, passa pela porta aberta e para na fechada.

const ARQ := "user://teste_mesa_jogo.json"


func _abrir_cena() -> Node:
	if FileAccess.file_exists(ARQ):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ARQ))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = ARQ
	arvore.root.add_child(cena)
	ed.abrir()
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(3, 0, 2))
	cam.giro = 0.0
	cam.inclinacao = 70.0
	cam.distancia = 16.0
	cam._atualizar(1.0)
	return cena


func _fechar(cena: Node) -> void:
	arvore.root.remove_child(cena)
	cena.free()


func _aberturas(ed: EditorCena) -> Array:
	return Receita.resolver(ed.dados, ed.andar).get("aberturas", [])


## Duas salas (0..6 × 0..4, parede no meio em x = 3) desenhadas pelo mouse.
func _duas_salas(ed: EditorCena, m: MouseSimulado) -> void:
	m.tecla(KEY_R)
	m.arrastar(Vector3(0, 0, 0), Vector3(6, 0, 4))
	m.tecla(KEY_P)
	m.clicar(Vector3(3, 0, 0))
	m.clicar(Vector3(3, 0, 4))
	m.tecla(KEY_ESCAPE)
	igual(Planta.do_andar(Receita.resolver(ed.dados, ed.andar)).comodos.size(), 2, "duas salas")


func teste_porta_janela_e_token_pelo_mouse() -> void:
	var cena := _abrir_cena()
	var ed: EditorCena = cena.get_node("Editor")
	var fj: FerramentaJogo = cena.get_node("Jogo")
	var co: ConstrutorMapa = cena.get_node("Construtor")
	var m := MouseSimulado.new(arvore.root)
	ed.mudar_grade(1.0)
	_duas_salas(ed, m)

	# porta na parede do meio: o mouse em z = 1,7 encaixa no meio da casa (z = 1,5)
	m.tecla(KEY_O)
	igual(ed.modo, "porta", "tecla O escolhe a porta")
	m.clicar(Vector3(3.05, 0, 1.7))
	var abs_ := _aberturas(ed)
	igual(abs_.size(), 1, "uma porta")
	var porta: Dictionary = abs_[0] if abs_.size() > 0 else {}
	igual(String(porta.get("tipo", "")), "porta")
	var centro := EdicaoParedes.abertura_perto(Receita.resolver(ed.dados, ed.andar), Vector2(3, 1.5), 0.05)
	verdade(not centro.is_empty(), "porta centrada na casa (3; 1,5)")
	verdade(co._folhas.has(String(porta.get("id", ""))), "a porta tem folha na cena")
	var pid := String(porta.get("id", ""))
	verdade(not co.porta_cortada(pid), "parede de pé: porta não está cortada")
	var ip := int((co._folhas[pid] as Node3D).get_meta("parede", 0)) if co._folhas.has(pid) else 0
	co.recorte._cortadas[ip] = 0.5
	verdade(ip > 0 and co.porta_cortada(pid), "parede rebaixada: porta cortada (não se clica)")
	co.recorte._cortadas.erase(ip)

	# janela na parede de cima da sala da esquerda
	m.tecla(KEY_J)
	m.clicar(Vector3(1.3, 0, 0.05))
	igual(_aberturas(ed).size(), 2, "porta e janela")
	# não cabe outra janela em cima da primeira
	m.clicar(Vector3(1.5, 0, 0))
	igual(_aberturas(ed).size(), 2, "clicar numa abertura não cria outra")

	# arrasta a porta para z = 2,5
	m.tecla(KEY_O)
	m.arrastar(Vector3(3, 0, 1.5), Vector3(3.02, 0, 2.6))
	var A: Dictionary = Receita.resolver(ed.dados, ed.andar)
	verdade(not EdicaoParedes.abertura_perto(A, Vector2(3, 2.5), 0.05).is_empty(), "porta arrastada para (3; 2,5)")
	m.tecla(KEY_Z, true)
	A = Receita.resolver(ed.dados, ed.andar)
	verdade(not EdicaoParedes.abertura_perto(A, Vector2(3, 1.5), 0.05).is_empty(), "Ctrl+Z devolve a porta")

	# modo Jogar: N põe um token na casa (1, 1)
	m.tecla(KEY_T)
	igual(ed.modo, "jogar")
	m.mover(Vector3(1.5, 0, 1.5))
	m.tecla(KEY_N)
	igual(ed.estado.tokens.size(), 1, "token posto")
	var tk := fj.escolhido
	verdade(tk != "", "o token novo fica escolhido")
	igual(ed.estado.casa_do_token(tk), Vector2i(1, 1))
	verdade(co.token_no(tk) != null, "o token aparece na cena")

	# porta fechada: não passa para a outra sala
	m.clicar(Vector3(4.5, 0, 1.5))
	igual(ed.estado.casa_do_token(tk), Vector2i(1, 1), "porta fechada barra")
	# pela janela também não sai
	m.clicar(Vector3(1.5, 0, -0.5))
	igual(ed.estado.casa_do_token(tk), Vector2i(1, 1), "janela barra o movimento")
	# abre a porta clicando nela
	var id_porta := String(porta.get("id", ""))
	m.clicar(Vector3(3, 0, 1.5))
	verdade(ed.estado.porta_aberta(id_porta), "clique abre a porta")
	verdade(not ed.bloqueios().cruza(Vector2(2.5, 1.5), Vector2(3.5, 1.5)), "porta aberta não barra")
	m.clicar(Vector3(4.5, 0, 1.5))
	igual(ed.estado.casa_do_token(tk), Vector2i(4, 1), "com a porta aberta o token passa")
	var cam: Array = ed.estado.tokens[tk].get("caminho", [])
	verdade(cam.size() >= 2 and Vector2i(2, 1) in cam and Vector2i(3, 1) in cam, "passou pela porta: %s" % [cam])
	# volta e fecha: agora fica preso do lado de cá
	m.clicar(Vector3(3, 0, 1.5))
	verdade(not ed.estado.porta_aberta(id_porta), "clique fecha a porta")
	m.clicar(Vector3(1.5, 0, 1.5))
	igual(ed.estado.casa_do_token(tk), Vector2i(4, 1), "porta fechada de novo barra")

	# abrir porta e andar não entram no histórico: Ctrl+Z desfaz o token posto
	m.tecla(KEY_Z, true)
	igual(ed.estado.tokens.size(), 0, "Ctrl+Z tira o token (pôr token é edição)")
	verdade(not ed.estado.porta_aberta(id_porta), "o estado da porta não mudou com o Ctrl+Z")
	m.tecla(KEY_Y, true)
	igual(ed.estado.tokens.size(), 1, "Ctrl+Y põe de novo (na casa do mapa)")

	# apagar: a porta sai antes da parede
	m.tecla(KEY_X)
	m.clicar(Vector3(3, 0, 1.5))
	igual(_aberturas(ed).size(), 1, "X apagou a porta, não a parede")
	igual(Planta.do_andar(Receita.resolver(ed.dados, ed.andar)).comodos.size(), 2, "a parede continua")
	verdade(ed.estado.portas.is_empty(), "o estado esqueceu a porta apagada")
	_fechar(cena)


func teste_porta_na_grade_de_1_5_e_2_m() -> void:
	for lado in [1.5, 2.0]:
		var cena := _abrir_cena()
		var ed: EditorCena = cena.get_node("Editor")
		var m := MouseSimulado.new(arvore.root)
		ed.mudar_grade(lado)
		m.tecla(KEY_R)
		m.arrastar(Vector3(0, 0, 0), Vector3(lado * 4, 0, lado * 3))
		m.tecla(KEY_O)
		# mouse um pouco fora do meio da 2ª casa da parede de cima
		m.clicar(Vector3(lado * 1.5 + 0.2, 0, 0.05))
		var A: Dictionary = Receita.resolver(ed.dados, ed.andar)
		verdade(not EdicaoParedes.abertura_perto(A, Vector2(lado * 1.5, 0), 0.02).is_empty(), "grade %s m: porta no meio da casa" % lado)
		# token dentro, porta fechada: sair pela porta não dá; aberta dá
		m.tecla(KEY_T)
		m.mover(Vector3(lado * 1.5, 0, lado * 0.5))
		m.tecla(KEY_N)
		var fj: FerramentaJogo = cena.get_node("Jogo")
		verdade(not fj.andar_ate(Vector2i(1, -1)), "grade %s m: porta fechada barra" % lado)
		ed.estado.abrir_porta(String(A.aberturas[0].id), true)
		verdade(fj.andar_ate(Vector2i(1, -1)), "grade %s m: porta aberta deixa sair" % lado)
		igual(Caminho.casas(ed.grade, ed.estado.tokens[fj.escolhido].caminho), 1, "grade %s m: 1 casa até lá fora" % lado)
		_fechar(cena)


func teste_porta_dupla_e_medidas_pelo_painel() -> void:
	var cena := _abrir_cena()
	var ed: EditorCena = cena.get_node("Editor")
	var fa: FerramentaAberturas = cena.get_node("Aberturas")
	var co: ConstrutorMapa = cena.get_node("Construtor")
	var m := MouseSimulado.new(arvore.root)
	ed.mudar_grade(1.0)
	_duas_salas(ed, m)
	# porta dupla escolhida no painel antes de pôr
	m.tecla(KEY_O)
	verdade(fa.escolher_modelo(1), "modelo Porta dupla")
	igual(int(fa.medidas().folhas), 2)
	m.clicar(Vector3(3.05, 0, 2.0))
	var ab: Dictionary = _aberturas(ed)[0] if _aberturas(ed).size() > 0 else {}
	igual(int(ab.get("folhas", 0)), 2, "porta posta com 2 folhas")
	perto(float(ab.get("largura_m", 0)), 1.8, 1e-6, "largura da porta dupla")
	var id := String(ab.get("id", ""))
	var no: Node3D = co._folhas.get(id)
	var giros := no.get_children().filter(func(c): return c.has_meta("sentido")) if no else []
	igual(giros.size(), 2, "duas folhas na cena")
	ed.estado.abrir_porta(id, true)
	co._por_folha(id, false)
	if giros.size() == 2:
		perto(giros[0].rotation.y, -PI * 0.5, 1e-4, "1ª folha abre")
		perto(giros[1].rotation.y, PI * 0.5, 1e-4, "2ª folha abre para o mesmo lado")
	verdade(not ed.bloqueios().cruza(Vector2(2.5, 1.5), Vector2(3.5, 1.5)), "porta dupla aberta deixa passar")
	verdade(not ed.bloqueios().cruza(Vector2(2.5, 2.5), Vector2(3.5, 2.5)), "nas duas casas")

	# clique sem arrastar escolhe; o painel muda a largura (ajustes seguidos = um passo)
	m.clicar(Vector3(3, 0, 2.0))
	igual(fa.selecionada, id, "clique escolhe a porta")
	var antes := Receita.para_texto(ed.dados)
	fa.mudar_medidas({"largura_m": 1.2})
	fa.mudar_medidas({"largura_m": 1.4})
	fa.mudar_medidas({"altura_m": 2.0})
	ab = _aberturas(ed)[0]
	perto(float(ab.largura_m), 1.4, 1e-6, "largura mudada depois de pôr")
	perto(float(ab.altura_m), 2.0, 1e-6, "altura mudada")
	fa.mudar_medidas({"folhas": 1})
	igual(int(_aberturas(ed)[0].folhas), 1, "virou porta simples")
	# grande demais para a parede de 4 m: não muda
	verdade(not fa.mudar_medidas({"largura_m": 5.0}), "largura que não cabe é recusada")
	perto(float(_aberturas(ed)[0].largura_m), 1.4, 1e-6)
	# janela: peitoril e altura
	m.tecla(KEY_J)
	fa.escolher_modelo(1)
	m.clicar(Vector3(1.5, 0, 0))
	var jan: Dictionary = {}
	for x in _aberturas(ed):
		if x.tipo == "janela":
			jan = x
	igual(int(jan.get("folhas", 0)), 2, "janela dupla")
	perto(float(jan.get("peitoril_m", 0)), 0.9, 1e-6)
	# Ctrl+Z: janela, folhas, altura e as duas larguras (um passo só) = 4 passos até antes das medidas
	for i in 4:
		m.tecla(KEY_Z, true)
	igual(Receita.para_texto(ed.dados), antes, "Ctrl+Z desfaz janela, folhas e medidas")
	_fechar(cena)


func teste_limpar_o_mapa_e_desfazer() -> void:
	var cena := _abrir_cena()
	var ed: EditorCena = cena.get_node("Editor")
	var co: ConstrutorMapa = cena.get_node("Construtor")
	var m := MouseSimulado.new(arvore.root)
	_duas_salas(ed, m)
	m.tecla(KEY_T)
	m.mover(Vector3(1.5, 0, 1.5))
	m.tecla(KEY_N)
	m.mover(Vector3(4.5, 0, 1.5))
	m.tecla(KEY_L)
	var antes := Receita.para_texto(ed.dados)
	var topo: BarraTopo = (cena.get_node("PainelEditor") as PainelEditor).topo
	var menu := topo._mapa.get_popup()
	var item := -1
	for i in menu.item_count:
		if menu.get_item_text(i).begins_with("Limpar"):
			item = i
	verdade(item >= 0, "o menu Mapa tem Limpar mapa")
	if item >= 0:
		menu.id_pressed.emit(menu.get_item_id(item))
	igual(ed.dados.construcoes.size(), 0, "sem construções")
	igual(ed.dados.tokens_iniciais.size(), 0, "sem tokens")
	igual(ed.dados.luzes.size(), 0, "sem tochas")
	verdade(ed.estado.tokens.is_empty() and co.ids_tokens().is_empty(), "o estado e a cena acompanham")
	verdade(ed.andar.is_empty(), "sem andar ativo")
	# depois de limpar dá para desenhar de novo
	m.tecla(KEY_R)
	m.arrastar(Vector3(0, 0, 0), Vector3(3, 0, 3))
	igual(ed.dados.construcoes.size(), 1, "desenha do zero")
	m.tecla(KEY_Z, true)
	m.tecla(KEY_Z, true)
	igual(Receita.para_texto(ed.dados), antes, "Ctrl+Z devolve o mapa inteiro")
	verdade(not ed.andar.is_empty(), "e o andar ativo volta")
	_fechar(cena)


func teste_escolher_token_mostra_a_visao_dele() -> void:
	var cena := _abrir_cena()
	var ed: EditorCena = cena.get_node("Editor")
	var fj: FerramentaJogo = cena.get_node("Jogo")
	var m := MouseSimulado.new(arvore.root)
	ed.mudar_grade(1.0)
	_duas_salas(ed, m)
	m.tecla(KEY_T)
	m.mover(Vector3(1.5, 0, 1.5))
	m.tecla(KEY_N)
	var a := fj.escolhido
	igual(ed.ver_como, a, "token novo escolhido: a tela já mostra a visão dele")
	m.tecla(KEY_ESCAPE)
	igual(ed.ver_como, "", "Esc solta: o mestre vê tudo")
	m.mover(Vector3(4.5, 0, 1.5))
	m.tecla(KEY_N)
	var b := fj.escolhido
	m.clicar(Vector3(1.5, 0, 1.5))
	igual(ed.ver_como, a, "clicar no outro token troca a visão")
	m.clicar(Vector3(1.5, 0, 1.5))
	igual(ed.ver_como, "", "clicar de novo no mesmo solta")
	m.tecla(KEY_F)
	m.clicar(Vector3(4.5, 0, 1.5))
	igual(fj.escolhido, b)
	igual(ed.ver_como, "", "com F desligado o mestre continua vendo tudo")
	m.tecla(KEY_F)
	igual(ed.ver_como, b, "F liga de novo: segue o escolhido")
	m.tecla(KEY_P)
	igual(ed.ver_como, "", "fora do modo Jogar a visão volta ao mestre")
	_fechar(cena)


## A prévia do caminho roda em outro núcleo: o mouse pede, a conta volta depois e o caminho aparece.
func teste_previa_do_caminho_em_outro_nucleo() -> void:
	var cena := _abrir_cena()
	var ed: EditorCena = cena.get_node("Editor")
	var fj: FerramentaJogo = cena.get_node("Jogo")
	var m := MouseSimulado.new(arvore.root)
	ed.mudar_grade(1.0)
	m.tecla(KEY_R)
	m.arrastar(Vector3(0, 0, 0), Vector3(6, 0, 4))
	m.tecla(KEY_T)
	m.mover(Vector3(0.5, 0, 0.5))
	m.tecla(KEY_N)
	verdade(fj.escolhido != "", "token posto e escolhido")
	verdade(fj.em_outro_nucleo, "a prévia vai para outro núcleo por padrão")
	perto(fj.visao_do_escolhido(), CamadaVisao.VISAO_PADRAO_M, 0.01, "visão padrão do token")
	verdade(fj.mudar_visao(35.0), "muda a visão do token")
	perto(fj.visao_do_escolhido(), 35.0, 0.01, "visão nova na receita")
	m.tecla(KEY_Z, true)
	perto(fj.visao_do_escolhido(), CamadaVisao.VISAO_PADRAO_M, 0.01, "Ctrl+Z volta a visão")
	m.mover(Vector3(4.5, 0, 2.5))
	fj._contas_em_outro_nucleo()  # pede a conta (o _process faz isso a cada quadro)
	verdade(fj._tarefa >= 0, "a conta foi para o WorkerThreadPool")
	fj._esperar_conta()
	verdade(fj.caminho.size() >= 2, "o caminho da prévia chegou")
	igual(fj.caminho[-1] if fj.caminho.size() > 0 else Vector2i(-1, -1), Vector2i(4, 2), "até a casa do mouse")
	# clicar espera a conta que estiver rodando e anda na hora
	m.mover(Vector3(5.5, 0, 3.5))
	fj._contas_em_outro_nucleo()
	verdade(fj.andar_ate(Vector2i(5, 3), 0.0), "anda com uma conta rodando")
	igual(fj._tarefa, -1, "a conta terminou antes do clique usar o caminho")
	_fechar(cena)


## Porta achada pelo raio do mouse (de qualquer casa): pelo meio da folha, de lado pelo piso, e não fora dela.
func teste_porta_pelo_raio() -> void:
	var A := {
		"nos": [{"id": "n1", "p": [0, 0]}, {"id": "n2", "p": [4, 0]}],
		"trechos": [{"id": "t1", "de": "n1", "para": "n2", "espessura_m": 0.2}],
		"aberturas": [{"id": "p1", "tipo": "porta", "trecho": "t1", "d": 2.0, "largura_m": 1.0, "altura_m": 2.1, "peitoril_m": 0.0}],
	}
	var portas := {"p1": false}
	var o := Vector3(2.2, 3.0, 6.0)
	var r := EdicaoParedes.abertura_no_raio(A, o, (Vector3(2.2, 1.0, 0.0) - o).normalized(), portas)
	igual(String(r.get("id", "")), "p1", "raio pelo meio da folha acha a porta")
	r = EdicaoParedes.abertura_no_raio(A, o, (Vector3(3.6, 1.0, 0.0) - o).normalized(), portas)
	verdade(r.is_empty(), "raio na parede ao lado não acha")
	r = EdicaoParedes.abertura_no_raio(A, o, (Vector3(2.2, 2.6, 0.0) - o).normalized(), portas)
	verdade(r.is_empty(), "raio acima da porta não acha")
	verdade(EdicaoParedes.abertura_no_raio(A, o, (Vector3(2.2, 1.0, 0.0) - o).normalized(), {}).is_empty(), "só as ids pedidas")
	# câmera bem em cima da parede (raio no plano dela): vale o ponto do piso perto da porta
	var cima := Vector3(2.1, 10.0, 0.0)
	r = EdicaoParedes.abertura_no_raio(A, cima, Vector3.DOWN, portas, 0.3)
	igual(String(r.get("id", "")), "p1", "de cima, pelo piso")
