extends TesteBase
## Etapa 2, pelo lado de quem usa: a cena do editor recebe mouse e teclado simulados e desenha uma casa.

const ARQ := "user://teste_editor_paredes.json"


func _abrir_cena(apagar_arquivo := true) -> Node:
	if apagar_arquivo and FileAccess.file_exists(ARQ):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ARQ))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = ARQ
	arvore.root.add_child(cena)
	ed.abrir()
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(5, 0, 4))
	cam.giro = 0.0
	cam.inclinacao = 70.0
	cam.distancia = 22.0
	cam._atualizar(1.0)
	return cena


func _comodos(ed: EditorCena) -> int:
	if ed.andar.is_empty():
		return 0
	return Planta.do_andar(Receita.resolver(ed.dados, ed.andar)).comodos.size()


func teste_casa_de_4_comodos_pelo_mouse() -> void:
	var cena := _abrir_cena()
	var ed: EditorCena = cena.get_node("Editor")
	var fe: FerramentaParedes = cena.get_node("Ferramenta")
	var m := MouseSimulado.new(arvore.root)
	var texto0 := Receita.para_texto(ed.dados)
	igual(ed.grade.lado_m, 1.5, "cena nova com grade de 1,5 m")
	# grade de 1 m pelo editor (vira um passo do histórico)
	ed.mudar_grade(1.0)
	igual(ed.grade.lado_m, 1.0)
	# sala 10 x 8 arrastando de canto a canto (pontos fora da grade são encaixados)
	m.tecla(KEY_R)
	igual(fe.modo, "sala", "tecla R escolhe a sala")
	m.arrastar(Vector3(0.1, 0, -0.1), Vector3(9.9, 0, 8.2))
	igual(_comodos(ed), 1, "a sala virou um cômodo")
	var A: Dictionary = Receita.resolver(ed.dados, ed.andar)
	var cantos := []
	for n in A.nos:
		cantos.append(Vector2(n.p[0], n.p[1]))
	verdade(Vector2(10, 8) in cantos and Vector2(0, 0) in cantos, "cantos encaixados na grade: %s" % [cantos])
	# parede no meio: clique, clique, Esc
	m.tecla(KEY_P)
	m.clicar(Vector3(5, 0, 0.05))
	m.clicar(Vector3(5.05, 0, 8))
	m.tecla(KEY_ESCAPE)
	igual(_comodos(ed), 2, "dois cômodos")
	# parede atravessando: termina num canto que já existe? não; termina na parede da direita
	m.clicar(Vector3(0, 0, 4))
	m.clicar(Vector3(10, 0, 4))
	m.tecla(KEY_ESCAPE)
	igual(_comodos(ed), 4, "quatro cômodos")
	# divide um quarto em dois
	m.clicar(Vector3(0, 0, 2))
	m.clicar(Vector3(5, 0, 2))
	igual(_comodos(ed), 5, "cinco cômodos")
	m.tecla(KEY_ESCAPE)
	# arrasta o canto de baixo à direita 2 m para a direita
	m.tecla(KEY_V)
	m.arrastar(Vector3(10, 0, 8), Vector3(12, 0, 8))
	A = Receita.resolver(ed.dados, ed.andar)
	var achou := false
	for n in A.nos:
		if Vector2(n.p[0], n.p[1]) == Vector2(12, 8):
			achou = true
	verdade(achou, "canto arrastado para (12, 8)")
	# apaga a parede que dividiu o quarto
	m.tecla(KEY_X)
	m.clicar(Vector3(2.5, 0, 2))
	igual(_comodos(ed), 4, "apagou a divisória")
	var texto_fim := Receita.para_texto(ed.dados)
	# grava (Ctrl+S) e reabre igual
	m.tecla(KEY_S, true)
	verdade(FileAccess.file_exists(ARQ), "gravou")
	verdade(not ed.sujo, "nada por gravar")
	ed.abrir()
	igual(Receita.para_texto(ed.dados), texto_fim, "reabriu igual")
	igual(_comodos(ed), 4)
	# desfazer: o histórico começa de novo ao reabrir, então refaz o caminho com outra cena
	cena.free()
	cena = _abrir_cena(false)
	ed = cena.get_node("Editor")
	fe = cena.get_node("Ferramenta")
	verdade(Receita.para_texto(ed.dados) == texto_fim, "a cena abre o que foi gravado")
	# desfazer tudo com Ctrl+Z numa cena desenhada agora
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ARQ))
	ed.abrir()
	igual(Receita.para_texto(ed.dados), texto0, "sem arquivo, cena nova")
	m.tecla(KEY_R)
	m.arrastar(Vector3(0, 0, 0), Vector3(6, 0, 4.5))
	m.tecla(KEY_P)
	m.clicar(Vector3(3, 0, 0))
	m.clicar(Vector3(3, 0, 4.5))
	igual(_comodos(ed), 2)
	m.tecla(KEY_Z, true)
	m.tecla(KEY_Z, true)
	igual(Receita.para_texto(ed.dados), texto0, "Ctrl+Z duas vezes volta à cena vazia, byte a byte")
	m.tecla(KEY_Z, true, true)
	m.tecla(KEY_Y, true)
	igual(_comodos(ed), 2, "Ctrl+Shift+Z e Ctrl+Y refazem")
	cena.free()


func teste_atalhos_com_campo_em_foco_e_espessura_depois() -> void:
	var cena := _abrir_cena()
	var ed: EditorCena = cena.get_node("Editor")
	var fe: FerramentaParedes = cena.get_node("Ferramenta")
	var m := MouseSimulado.new(arvore.root)
	m.tecla(KEY_R)
	m.arrastar(Vector3(0, 0, 0), Vector3(6, 0, 4.5))
	igual(_comodos(ed), 1)
	# um campo de número com o teclado (como depois de mexer na espessura)
	var campos := cena.get_node("PainelEditor").find_children("*", "SpinBox", true, false)
	verdade(campos.size() >= 1, "painel tem campos de número")
	var le: LineEdit = campos[0].get_line_edit()
	le.grab_focus()
	verdade(le.has_focus(), "campo com o teclado")
	m.tecla(KEY_Z, true)
	igual(_comodos(ed), 0, "Ctrl+Z desfaz mesmo com o campo em foco")
	m.tecla(KEY_Y, true)
	igual(_comodos(ed), 1, "Ctrl+Y refaz")
	# clicar no mapa devolve o teclado às ferramentas
	m.clicar(Vector3(3, 0, 2))
	verdade(not le.has_focus(), "clique no mapa tira o foco do campo")
	m.tecla(KEY_V)
	igual(fe.modo, "mover", "tecla V depois do clique")
	# escolhe a parede de baixo e muda a espessura dela
	m.clicar(Vector3(3, 0, 0))
	verdade(fe.selecionado != "", "parede escolhida")
	perto(fe.espessura_selecionada(), 0.2, 1e-6)
	fe.mudar_espessura(0.4)
	fe.mudar_espessura(0.45)
	perto(fe.espessura_selecionada(), 0.45, 1e-6, "espessura mudada depois de pôr a parede")
	m.tecla(KEY_Z, true)
	perto(fe.espessura_selecionada(), 0.2, 1e-6, "ajustes seguidos da espessura desfazem num passo só")
	cena.free()


func teste_salvar_como_e_abrir_outro_mapa() -> void:
	var cena := _abrir_cena()
	var ed: EditorCena = cena.get_node("Editor")
	var outro := "user://teste_salvar_como.json"
	if FileAccess.file_exists(outro):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(outro))
	ed.aplicar(EdicaoParedes.sala(ed.dados, ed.andar, Vector2(0, 0), Vector2(4, 3)))
	ed.gravar_como("user://teste_salvar_como")
	verdade(FileAccess.file_exists(outro), "salvar como grava no arquivo novo (.json no fim)")
	igual(ed.arquivo, outro, "o editor continua no arquivo novo")
	verdade(not ed.sujo, "gravado")
	ed.abrir_arquivo("res://mapas/casa_teste.json")
	igual(ed.arquivo, "res://mapas/casa_teste.json", "abrir troca o arquivo")
	verdade(ed.dados.get("construcoes", []).size() > 0, "casa de teste aberta")
	ed.abrir_arquivo(outro)
	igual(_comodos(ed), 1, "o mapa salvo volta com a sala")
	cena.queue_free()
