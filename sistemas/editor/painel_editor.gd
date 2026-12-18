class_name PainelEditor
extends CanvasLayer
## Painel do modo de construção, no canto de baixo à esquerda: modos, seções (casa, telhado, parede,
## peças, grupos), grade, desfazer/gravar, rede e a linha de ajuda.
## Entrada: cliques nos botões. Saída: chama o EditorCena e as ferramentas. Não tem regra.
## Cada seção (painel/secao_*.gd) monta e atualiza os próprios controles; aqui só se junta tudo.
## Os botões de modo vêm de EditorCena.MODOS.

@export var editor: EditorCena
@export var ferramenta: FerramentaParedes
@export var aberturas: FerramentaAberturas
@export var ferr_andar: FerramentaAndar
@export var ferr_telhado: FerramentaTelhado

const GRADES := [["1 m", 1.0], ["1,5 m", 1.5], ["2 m", 2.0], ["Outra", 0.0]]
const JEITOS_GRADE := [["No chão", "chao"], ["Só perto do mouse", "local"], ["Plano no mouse", "mouse"], ["Fixa na altura", "fixa"]]

## Os controles estão sendo preenchidos daqui: os sinais deles não agem.
var mudando := false
var casa: SecaoCasa
var telhado: SecaoTelhado
var parede: SecaoParede
var pecas: SecaoPecas
var grupos: SecaoGrupos
var _botoes_modo := {}
var _grade: OptionButton
var _grade_outra: SpinBox
var _jeito_grade: OptionButton
var _altura_grade: SpinBox
var _desfazer: Button
var _refazer: Button
var _gravar: Button
var _ip: LineEdit
var _rede: Label
var _status: Label
var _contagem := ""


func _ready() -> void:
	var v: VBoxContainer = UI.caixa(self, "Construção", "baixo_esquerda").coluna
	_botoes_de_modo(v)
	casa = SecaoCasa.new(self)
	_secao(v, casa)
	telhado = SecaoTelhado.new(self)
	_secao(v, telhado)
	var lg := UI.linha(v, "Grade")
	_grade = UI.escolha(lg, GRADES)
	_grade.item_selected.connect(_ao_escolher_grade)
	_grade_outra = UI.numero(lg, 0.25, 10.0, 0.05, 1.5, " m")
	_grade_outra.visible = false
	_grade_outra.value_changed.connect(func(x): if not mudando: editor.mudar_grade(x))
	var lgg := UI.linha(v, "")
	_jeito_grade = UI.escolha(lgg, JEITOS_GRADE, "No chão: a grade é desenhada no terreno, nos pisos, nos degraus e nos telhados. Segue o mouse: plano guia na altura do chão debaixo do mouse. Fixa: plano guia numa altura só do mundo. G mostra ou esconde")
	_jeito_grade.item_selected.connect(func(i): if not mudando: editor.grade_guia = JEITOS_GRADE[i][1]; atualizar())
	_altura_grade = UI.numero(lgg, -200.0, 500.0, 0.1, 0.0, " m")
	_altura_grade.tooltip_text = "Altura do plano guia no mundo (0 = altura zero do mapa)"
	_altura_grade.value_changed.connect(func(x): if not mudando: editor.grade_altura = x)
	parede = SecaoParede.new(self)
	_secao(v, parede)
	pecas = SecaoPecas.new(self)
	_secao(v, pecas)
	grupos = SecaoGrupos.new(self)
	_secao(v, grupos)
	_acoes(v)
	if editor.sala:
		_linha_rede(v)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 380
	_status.add_theme_font_size_override("font_size", 13)
	_status.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85))
	v.add_child(_status)

	get_viewport().gui_release_focus.call_deferred()  # nada da interface começa com o teclado
	editor.mudou.connect(_ao_mudar_receita)
	editor.ferramenta_mudou.connect(atualizar)
	editor.modo_mudou.connect(func(_m): atualizar())
	editor.visao_mudou.connect(atualizar)
	editor.andar_mudou.connect(_ao_mudar_receita)
	_ao_mudar_receita()


func _secao(v: VBoxContainer, s: SecaoPainel) -> void:
	v.add_child(s)
	s.montar()


func _botoes_de_modo(v: VBoxContainer) -> void:
	var grupo := ButtonGroup.new()
	var fileira: HBoxContainer = null
	for i in EditorCena.MODOS.size():
		if i % 4 == 0:
			fileira = HBoxContainer.new()
			v.add_child(fileira)
		var par: Array = EditorCena.MODOS[i]
		var b := UI.botao(par[1], fileira)
		b.toggle_mode = true
		b.button_group = grupo
		b.custom_minimum_size.x = 92
		var m: String = par[0]
		b.pressed.connect(func(): editor.trocar_modo(m))
		_botoes_modo[m] = b


func _acoes(v: VBoxContainer) -> void:
	var acoes := HBoxContainer.new()
	v.add_child(acoes)
	_desfazer = UI.botao("Desfazer", acoes)
	_desfazer.pressed.connect(func(): editor.desfazer())
	_refazer = UI.botao("Refazer", acoes)
	_refazer.pressed.connect(func(): editor.refazer())
	_gravar = UI.botao("Gravar", acoes)
	_gravar.pressed.connect(func(): editor.gravar())
	UI.botao("Limpar", acoes, "Apaga paredes, tokens e luzes para começar do zero (Ctrl+Z desfaz; o arquivo só muda ao gravar)").pressed.connect(func(): editor.limpar())
	var arq := UI.linha(v, "Mapa")
	UI.botao("Abrir...", arq, "Abre outro mapa (.json) da pasta mapas (Ctrl+O)").pressed.connect(func(): _escolher_arquivo("abrir"))
	UI.botao("Salvar como...", arq, "Grava com outro nome e continua nele (Ctrl+Shift+S)").pressed.connect(func(): _escolher_arquivo("gravar_como"))
	UI.botao("Reabrir", arq, "Abre de novo o arquivo gravado, sem o que não foi gravado").pressed.connect(func(): editor.abrir())
	editor.pedir_arquivo.connect(_escolher_arquivo)


## Janela de escolher arquivo. Rodando pelo Godot mostra o projeto (res://mapas); no jogo exportado, user://.
func _escolher_arquivo(modo: String) -> void:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE if modo == "abrir" else FileDialog.FILE_MODE_SAVE_FILE
	fd.access = FileDialog.ACCESS_RESOURCES if OS.has_feature("editor") else FileDialog.ACCESS_USERDATA
	fd.filters = PackedStringArray(["*.json ; Mapas da Mesa 3D"])
	fd.title = "Abrir mapa" if modo == "abrir" else "Salvar mapa como"
	fd.current_dir = editor.arquivo.get_base_dir() if OS.has_feature("editor") else "user://mapas"
	fd.current_file = editor.arquivo.get_file() if modo != "abrir" else ""
	fd.size = Vector2i(760, 480)
	fd.file_selected.connect(func(c): _arquivo_escolhido(modo, c); fd.queue_free())
	fd.canceled.connect(fd.queue_free)
	add_child(fd)
	fd.popup_centered()


func _arquivo_escolhido(modo: String, caminho: String) -> void:
	if modo == "abrir":
		editor.abrir_arquivo(caminho)
	else:
		editor.gravar_como(caminho)


func _linha_rede(v: VBoxContainer) -> void:
	var lr := UI.linha(v, "Rede")
	_ip = LineEdit.new()
	_ip.text = "127.0.0.1"
	_ip.custom_minimum_size.x = 110
	_ip.text_submitted.connect(func(_t): _ip.release_focus())
	lr.add_child(_ip)
	UI.botao("Hospedar", lr, "Esta cópia vira o mestre (porta %d)" % Sala.PORTA).pressed.connect(func(): editor.sala.hospedar(); atualizar())
	UI.botao("Entrar", lr, "Entra na mesa do mestre neste endereço").pressed.connect(func(): editor.sala.entrar(_ip.text.strip_edges()); atualizar())
	_rede = Label.new()
	_rede.add_theme_font_size_override("font_size", 13)
	lr.add_child(_rede)
	for sinal in [editor.sala.conectou, editor.sala.caiu]:
		sinal.connect(atualizar)
	editor.sala.entrou.connect(func(_id): atualizar())
	editor.sala.saiu.connect(func(_id): atualizar())


## Contar paredes e cômodos custa: só quando a receita muda, não a cada movimento do mouse.
func _ao_mudar_receita() -> void:
	if editor == null or editor.historico == null:
		return
	var n_paredes := 0
	var n_comodos := 0
	var n_aberturas := 0
	if not editor.andar.is_empty():
		var a = Receita.resolver(editor.dados, editor.andar)
		if typeof(a) == TYPE_DICTIONARY:
			n_paredes = a.get("trechos", []).size()
			n_comodos = Planta.faces_do_andar(a).size()
			n_aberturas = a.get("aberturas", []).size()
	_contagem = "%d paredes · %d cômodos · %d aberturas" % [n_paredes, n_comodos, n_aberturas]
	atualizar()


func _ao_escolher_grade(i: int) -> void:
	if mudando:
		return
	var lado: float = GRADES[i][1]
	_grade_outra.visible = lado <= 0.0
	editor.mudar_grade(lado if lado > 0.0 else _grade_outra.value)


## Mostra o estado do editor em todos os controles.
func atualizar() -> void:
	if editor == null or editor.historico == null or _status == null:
		return
	mudando = true
	for m in _botoes_modo:
		_botoes_modo[m].set_pressed_no_signal(m == editor.modo)
	_atualizar_grade()
	for s: SecaoPainel in [casa, telhado, parede, pecas, grupos]:
		s.atualizar()
	mudando = false
	if _rede:
		var sa := editor.sala
		if sa.papel == "mestre":
			_rede.text = "mestre · %d jogador(es)" % sa.pares().size()
		elif sa.papel == "jogador":
			_rede.text = "conectado" if sa.conectado() else "entrando..."
		else:
			_rede.text = "sozinho"
	var h := editor.historico
	_desfazer.disabled = not h.pode_desfazer()
	_refazer.disabled = not h.pode_refazer()
	_desfazer.tooltip_text = "Desfazer: %s (Ctrl+Z)" % h.nome_desfazer() if h.pode_desfazer() else "Nada a desfazer"
	_refazer.tooltip_text = "Refazer: %s (Ctrl+Y)" % h.nome_refazer() if h.pode_refazer() else "Nada a refazer"
	_gravar.text = "Gravar*" if editor.sujo else "Gravar"
	_status.text = "\n".join(_linhas_de_ajuda())


func _atualizar_grade() -> void:
	var lado := editor.grade.lado_m
	var achou := -1
	for i in GRADES.size():
		if GRADES[i][1] > 0.0 and is_equal_approx(GRADES[i][1], lado):
			achou = i
	if achou < 0 and not _grade_outra.visible:
		achou = GRADES.size() - 1
	if achou >= 0:
		_grade.select(achou)
	_grade_outra.visible = _grade.selected == GRADES.size() - 1
	_grade_outra.set_value_no_signal(lado)
	UI.escolher(_jeito_grade, JEITOS_GRADE, editor.grade_guia)
	_altura_grade.visible = editor.grade_guia == "fixa"
	_altura_grade.set_value_no_signal(editor.grade_altura)


func _linhas_de_ajuda() -> Array:
	var linhas := [editor.dica()]
	if editor.medida() != "":
		linhas.append(editor.medida())
	linhas.append("%s · %s" % [_contagem, editor.caminho_atual.get_file() + (" (não gravado)" if editor.sujo else "")])
	var recorte := "ligado" if editor.recorte else "desligado"
	if editor.modo == "jogar":
		var quem := "mestre (tudo)"
		if editor.ver_como != "":
			quem = "como " + _nome_token(editor.ver_como)
		var segue := "segue o token escolhido" if editor.ferramenta_ativa() is FerramentaJogo and editor.ferramenta_ativa().seguir_visao else "fixa no mestre"
		linhas.append("Visão: %s (%s · F troca)" % [quem, segue])
		linhas.append("Jogar: abrir porta e andar não entram no Desfazer nem no arquivo · C recorte %s" % recorte)
	else:
		linhas.append("Shift 15° · Alt livre · G grade · PageUp/PageDown andar · C recorte %s · Ctrl+Z/Y · Ctrl+S" % recorte)
	return linhas


func _nome_token(id: String) -> String:
	for t in editor.dados.get("tokens_iniciais", []):
		if String(t.get("id", "")) == id:
			return String(t.get("nome", id))
	return id
