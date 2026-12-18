class_name BarraTopo
extends PanelContainer
## Barra de cima: menu Mapa (abrir, gravar, salvar como, reabrir, limpar), Desfazer/Refazer, Gravar, os
## espaços de trabalho (Construir, Terreno, Grupos, Jogar) e as janelinhas Vista (grade, recorte, ver tudo,
## escala), Rede e Ajuda, mais o botão do painel de desempenho.
## Entrada: cliques. Saída: chama o EditorCena e o PainelEditor. Sem regra.

const MAPA := [["Abrir...", "abrir", "Ctrl+O"], ["Gravar", "gravar", "Ctrl+S"], ["Salvar como...", "gravar_como", "Ctrl+Shift+S"],
	["Reabrir (sem o que não foi gravado)", "reabrir", ""], ["", "", ""], ["Limpar mapa", "limpar", ""]]
const GRADES := [["1 m", 1.0], ["1,5 m", 1.5], ["2 m", 2.0], ["Outra", 0.0]]
const JEITOS_GRADE := [["No chão", "chao"], ["Só perto do mouse", "local"], ["Plano no mouse", "mouse"], ["Fixa na altura", "fixa"]]
const ESCALAS := [["Automática", 0.0], ["90%", 0.9], ["100%", 1.0], ["125%", 1.25], ["150%", 1.5]]
const AJUDA := """Câmera: botão direito gira · meio do mouse ou WASD move · roda aproxima · Q/E giram
Construir: P parede · R sala · V mover · X apagar · O porta · J janela · B vão · I pilar · K sem piso · H escada · Y telhado
Shift 15° · Alt livre (sem grade) · PageUp/PageDown andar · U ver tudo · C recorte · G grade
Terreno (F2): [ e ] pincel · Grupos (F3): Ctrl+G agrupar · Ctrl+D duplicar · [ ] girar · Delete
Jogar (T): N token · L tocha · F a vista segue o token · Delete tira · Esc solta
Ctrl+Z desfaz · Ctrl+Y refaz · Ctrl+S grava · Ctrl+O abre · F12 desempenho · 1/2/3 nível gráfico"""

var painel: PainelEditor
var editor: EditorCena
var _mapa: MenuButton
var _desfazer: Button
var _refazer: Button
var _gravar: Button
var _espacos := {}
var _vista: PopupPanel
var _grade: OptionButton
var _grade_outra: SpinBox
var _jeito_grade: OptionButton
var _altura_grade: SpinBox
var _ver_tudo: CheckBox
var _recorte: CheckBox
var _escala: OptionButton
var _rede_botao: Button
var _rede: PopupPanel
var _ip: LineEdit
var _rede_estado: Label
var _desempenho: Button


func _init(p: PainelEditor) -> void:
	painel = p
	editor = p.editor
	name = "BarraTopo"
	UI.fundo_barra(self, 4)
	UI.faixa(self, "topo")


func montar() -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	add_child(h)
	_mapa = MenuButton.new()
	_mapa.text = "Mapa"
	_mapa.flat = false
	_mapa.tooltip_text = "Abrir, gravar e limpar o mapa"
	var menu := _mapa.get_popup()
	for i in MAPA.size():
		if MAPA[i][0] == "":
			menu.add_separator()
		else:
			menu.add_item("%s%s" % [MAPA[i][0], ("    " + MAPA[i][2]) if MAPA[i][2] != "" else ""], i)
	menu.id_pressed.connect(func(i): acao(String(MAPA[i][1])))
	h.add_child(_mapa)
	_desfazer = UI.botao("↶ Desfazer", h)
	_desfazer.pressed.connect(func(): editor.desfazer())
	_refazer = UI.botao("↷ Refazer", h)
	_refazer.pressed.connect(func(): editor.refazer())
	_gravar = UI.botao("Gravar", h)
	_gravar.pressed.connect(func(): editor.gravar())
	h.add_child(_espaco_vazio())

	# espaços de trabalho
	var grupo := ButtonGroup.new()
	for par in EditorCena.ESPACOS:
		var e: String = par[0]
		var b := UI.botao(String(par[1]), h, _dica_espaco(e))
		b.toggle_mode = true
		b.button_group = grupo
		b.custom_minimum_size.x = 96
		b.pressed.connect(func(): editor.trocar_espaco(e))
		_espacos[e] = b
	h.add_child(_espaco_vazio())

	_montar_vista(h)
	_montar_rede(h)
	var ajuda := PopupPanel.new()
	var texto := Label.new()
	texto.text = AJUDA
	texto.add_theme_font_size_override("font_size", UI.FONTE_PEQUENA + 1)
	ajuda.add_child(texto)
	add_child(ajuda)
	var b_ajuda := UI.botao("?", h, "Teclas e mouse")
	b_ajuda.pressed.connect(func(): _abrir(ajuda, b_ajuda))
	_desempenho = UI.botao("Desempenho", h, "Painel de desempenho: escondido, resumo, completo (F12)")
	_desempenho.pressed.connect(func(): painel.trocar_desempenho())


## Uma ação do menu Mapa ("abrir", "gravar", "gravar_como", "reabrir", "limpar").
func acao(qual: String) -> void:
	match qual:
		"abrir", "gravar_como":
			painel.escolher_arquivo(qual)
		"gravar":
			editor.gravar()
		"reabrir":
			editor.abrir()
		"limpar":
			editor.limpar()


func _dica_espaco(e: String) -> String:
	var teclas: Array = []
	for m in EditorCena.MODOS:
		if m[3] == e:
			teclas.append(OS.get_keycode_string(m[2]))
	return "Teclas: " + " ".join(teclas)


static func _espaco_vazio() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


func _abrir(p: PopupPanel, perto: Control) -> void:
	var r := perto.get_global_rect()
	var tela := get_viewport_rect().size
	p.reset_size()
	var pos := Vector2(minf(r.position.x, tela.x - p.size.x - 8), r.end.y + 4)
	p.popup(Rect2i(Vector2i(pos), p.size))


# ------------------------------------------------------------------ vista
func _montar_vista(h: HBoxContainer) -> void:
	_vista = PopupPanel.new()
	add_child(_vista)
	var v := UI.coluna(_vista)
	UI.titulo(v, "Grade")
	var lg := UI.linha(v, "Casa")
	_grade = UI.escolha(lg, GRADES, "Tamanho da casa da grade (D&D 1,5 m, Nauren 1 m)")
	_grade.item_selected.connect(_ao_escolher_grade)
	_grade_outra = UI.numero(lg, 0.25, 10.0, 0.05, 1.5, " m")
	_grade_outra.visible = false
	_grade_outra.value_changed.connect(func(x): if not painel.mudando: editor.mudar_grade(x))
	var lgg := UI.linha(v, "Mostrar")
	_jeito_grade = UI.escolha(lgg, JEITOS_GRADE, "No chão: desenhada no terreno, nos pisos, nos degraus e nos telhados. Só perto do mouse: em volta dele. Plano no mouse: plano guia na altura do chão debaixo do mouse. Fixa: plano guia numa altura só. G mostra ou esconde")
	_jeito_grade.item_selected.connect(func(i): if not painel.mudando: editor.grade_guia = JEITOS_GRADE[i][1]; painel.atualizar())
	_altura_grade = UI.numero(lgg, -200.0, 500.0, 0.1, 0.0, " m")
	_altura_grade.tooltip_text = "Altura do plano guia no mundo (0 = altura zero do mapa)"
	_altura_grade.value_changed.connect(func(x): if not painel.mudando: editor.grade_altura = x)
	UI.titulo(v, "Casas")
	var lc := UI.fileira(v)
	_ver_tudo = UI.marca(lc, "Ver tudo (U)", "Mostra as casas inteiras, com todos os andares e o telhado")
	_ver_tudo.toggled.connect(func(x): if not painel.mudando: editor.ver_tudo = x; editor.ferramenta_mudou.emit())
	_recorte = UI.marca(lc, "Recorte (C)", "Abaixa as paredes da frente do cômodo do mouse ou do token")
	_recorte.toggled.connect(func(x): if not painel.mudando: editor.recorte = x; editor.ferramenta_mudou.emit())
	UI.titulo(v, "Interface")
	var le := UI.linha(v, "Escala")
	_escala = UI.escolha(le, ESCALAS, "Tamanho da letra e dos painéis (grava neste computador)")
	_escala.item_selected.connect(func(i): painel.mudar_escala(float(ESCALAS[i][1])))
	var b := UI.botao("Vista", h, "Grade, recorte, ver tudo e escala da interface")
	b.pressed.connect(func(): _abrir(_vista, b))


func _ao_escolher_grade(i: int) -> void:
	if painel.mudando:
		return
	var lado: float = GRADES[i][1]
	_grade_outra.visible = lado <= 0.0
	editor.mudar_grade(lado if lado > 0.0 else _grade_outra.value)


# ------------------------------------------------------------------ rede
func _montar_rede(h: HBoxContainer) -> void:
	_rede_botao = UI.botao("Rede", h, "Jogar em rede: hospedar (mestre) ou entrar")
	if editor.sala == null:
		_rede_botao.disabled = true
		return
	_rede = PopupPanel.new()
	add_child(_rede)
	var v := UI.coluna(_rede)
	var lr := UI.linha(v, "Endereço")
	_ip = LineEdit.new()
	_ip.text = "127.0.0.1"
	_ip.custom_minimum_size.x = 140
	_ip.text_submitted.connect(func(_t): _ip.release_focus())
	lr.add_child(_ip)
	var lb := UI.fileira(v)
	UI.botao("Hospedar", lb, "Esta cópia vira o mestre (porta %d)" % Sala.PORTA).pressed.connect(func(): editor.sala.hospedar(); painel.atualizar())
	UI.botao("Entrar", lb, "Entra na mesa do mestre neste endereço").pressed.connect(func(): editor.sala.entrar(_ip.text.strip_edges()); painel.atualizar())
	_rede_estado = Label.new()
	v.add_child(_rede_estado)
	_rede_botao.pressed.connect(func(): _abrir(_rede, _rede_botao))
	for sinal in [editor.sala.conectou, editor.sala.caiu]:
		sinal.connect(painel.atualizar)
	editor.sala.entrou.connect(func(_id): painel.atualizar())
	editor.sala.saiu.connect(func(_id): painel.atualizar())


func _texto_rede() -> String:
	var sa := editor.sala
	if sa.papel == "mestre":
		return "mestre · %d jogador(es)" % sa.pares().size()
	if sa.papel == "jogador":
		return "conectado" if sa.conectado() else "entrando..."
	return "sozinho"


# ------------------------------------------------------------------ atualizar
## Mostra o estado do editor (chamado com painel.mudando = true).
func atualizar() -> void:
	var e := editor.espaco()
	for k in _espacos:
		(_espacos[k] as Button).set_pressed_no_signal(k == e)
	var hist := editor.historico
	_desfazer.disabled = not hist.pode_desfazer()
	_refazer.disabled = not hist.pode_refazer()
	_desfazer.tooltip_text = "Desfazer: %s (Ctrl+Z)" % hist.nome_desfazer() if hist.pode_desfazer() else "Nada a desfazer"
	_refazer.tooltip_text = "Refazer: %s (Ctrl+Y)" % hist.nome_refazer() if hist.pode_refazer() else "Nada a refazer"
	_gravar.text = "Gravar*" if editor.sujo else "Gravar"
	_gravar.tooltip_text = "Grava %s (Ctrl+S)%s" % [editor.caminho_atual.get_file(), " · há mudanças não gravadas" if editor.sujo else ""]
	_atualizar_vista()
	if editor.sala:
		var t := _texto_rede()
		_rede_estado.text = t
		_rede_botao.text = "Rede" if t == "sozinho" else "Rede: " + t
	_desempenho.text = ["Desempenho", "Desempenho ·", "Desempenho ··"][painel.jeito_desempenho()]


func _atualizar_vista() -> void:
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
	_ver_tudo.set_pressed_no_signal(editor.ver_tudo)
	_recorte.set_pressed_no_signal(editor.recorte)
	UI.escolher(_escala, ESCALAS, painel.escala)
