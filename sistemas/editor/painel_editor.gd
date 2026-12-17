extends CanvasLayer
## Painel do modo de construção: ferramentas, grade, espessura, desfazer, gravar.
## Entrada: cliques nos botões. Saída: chama o EditorCena e a FerramentaParedes. Não tem regra.
## Os botões de modo vêm de EditorCena.MODOS (construir em cima; aberturas e jogo embaixo).

@export var editor: EditorCena
@export var ferramenta: FerramentaParedes

const GRADES := [["1 m", 1.0], ["1,5 m", 1.5], ["2 m", 2.0], ["Outra", 0.0]]
const SUBDIVS := [["casa inteira", 1], ["meia casa", 2], ["quarto de casa", 4]]

var _botoes_modo := {}
var _grade: OptionButton
var _grade_outra: SpinBox
var _espessura: SpinBox
var _encaixe: CheckBox
var _subdiv: OptionButton
var _desfazer: Button
var _refazer: Button
var _gravar: Button
var _status: Label
var _mudando := false
var _contagem := ""


func _ready() -> void:
	var caixa := PanelContainer.new()
	caixa.anchor_top = 1.0
	caixa.anchor_bottom = 1.0
	caixa.offset_left = 12
	caixa.offset_bottom = -12
	caixa.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var fundo := StyleBoxFlat.new()
	fundo.bg_color = Color(0.08, 0.08, 0.1, 0.82)
	fundo.set_corner_radius_all(6)
	fundo.set_content_margin_all(10)
	caixa.add_theme_stylebox_override("panel", fundo)
	add_child(caixa)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	caixa.add_child(v)

	var titulo := Label.new()
	titulo.text = "Construção"
	titulo.add_theme_font_size_override("font_size", 18)
	v.add_child(titulo)

	var grupo := ButtonGroup.new()
	var fileira: HBoxContainer = null
	for i in EditorCena.MODOS.size():
		if i % 4 == 0:
			fileira = HBoxContainer.new()
			v.add_child(fileira)
		var par: Array = EditorCena.MODOS[i]
		var b := _botao(par[1], fileira)
		b.toggle_mode = true
		b.button_group = grupo
		b.custom_minimum_size.x = 92
		var m: String = par[0]
		b.pressed.connect(func(): editor.trocar_modo(m))
		_botoes_modo[m] = b

	var lg := _linha(v, "Grade")
	_grade = OptionButton.new()
	_grade.focus_mode = Control.FOCUS_NONE
	for g in GRADES:
		_grade.add_item(g[0])
	_grade.item_selected.connect(_ao_escolher_grade)
	lg.add_child(_grade)
	_grade_outra = _numero(lg, 0.25, 10.0, 0.05, 1.5, " m")
	_grade_outra.visible = false
	_grade_outra.value_changed.connect(func(x): if not _mudando: editor.mudar_grade(x))
	_grade_outra.get_line_edit().text_submitted.connect(func(_t): _grade_outra.get_line_edit().release_focus())

	var le := _linha(v, "Espessura")
	_espessura = _numero(le, 0.05, 1.5, 0.05, ferramenta.espessura_m, " m")
	_espessura.value_changed.connect(func(x): if not _mudando: ferramenta.mudar_espessura(x))
	_espessura.get_line_edit().text_submitted.connect(func(_t): _espessura.get_line_edit().release_focus())

	var lc := _linha(v, "Encaixe")
	_encaixe = CheckBox.new()
	_encaixe.text = "na grade (Alt solta)"
	_encaixe.button_pressed = ferramenta.na_grade
	_encaixe.focus_mode = Control.FOCUS_NONE
	_encaixe.toggled.connect(func(x): ferramenta.na_grade = x)
	lc.add_child(_encaixe)
	_subdiv = OptionButton.new()
	_subdiv.focus_mode = Control.FOCUS_NONE
	for s in SUBDIVS:
		_subdiv.add_item(s[0])
	_subdiv.item_selected.connect(func(i): ferramenta.subdiv = SUBDIVS[i][1])
	lc.add_child(_subdiv)

	var acoes := HBoxContainer.new()
	v.add_child(acoes)
	_desfazer = _botao("Desfazer", acoes)
	_desfazer.pressed.connect(func(): editor.desfazer())
	_refazer = _botao("Refazer", acoes)
	_refazer.pressed.connect(func(): editor.refazer())
	_gravar = _botao("Gravar", acoes)
	_gravar.pressed.connect(func(): editor.gravar())
	var reabrir := _botao("Reabrir", acoes)
	reabrir.tooltip_text = "Abre de novo o arquivo gravado (Ctrl+O)"
	reabrir.pressed.connect(func(): editor.abrir())

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 380
	_status.add_theme_font_size_override("font_size", 13)
	_status.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85))
	v.add_child(_status)

	get_viewport().gui_release_focus.call_deferred()  # nada da interface começa com o teclado
	editor.mudou.connect(_ao_mudar_receita)
	editor.ferramenta_mudou.connect(_atualizar)
	editor.modo_mudou.connect(func(_m): _atualizar())
	_ao_mudar_receita()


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
	_atualizar()


func _linha(pai: Control, rotulo: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	pai.add_child(h)
	var l := Label.new()
	l.text = rotulo
	l.custom_minimum_size.x = 78
	h.add_child(l)
	return h


func _botao(texto: String, pai: Control) -> Button:
	var b := Button.new()
	b.text = texto
	b.focus_mode = Control.FOCUS_NONE
	pai.add_child(b)
	return b


func _numero(pai: Control, mn: float, mx: float, passo: float, valor: float, sufixo: String) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = mn
	s.max_value = mx
	s.step = passo
	s.value = valor
	s.suffix = sufixo
	s.custom_minimum_size.x = 96
	s.get_line_edit().focus_mode = Control.FOCUS_CLICK
	pai.add_child(s)
	return s


func _ao_escolher_grade(i: int) -> void:
	if _mudando:
		return
	var lado: float = GRADES[i][1]
	_grade_outra.visible = lado <= 0.0
	if lado > 0.0:
		editor.mudar_grade(lado)
	else:
		editor.mudar_grade(_grade_outra.value)


func _atualizar() -> void:
	if editor == null or editor.historico == null or _status == null:
		return
	_mudando = true
	for m in _botoes_modo:
		_botoes_modo[m].set_pressed_no_signal(m == editor.modo)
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
	var esp_sel := ferramenta.espessura_selecionada()
	_espessura.set_value_no_signal(esp_sel if esp_sel >= 0.0 else ferramenta.espessura_m)
	_mudando = false
	var h := editor.historico
	_desfazer.disabled = not h.pode_desfazer()
	_refazer.disabled = not h.pode_refazer()
	_desfazer.tooltip_text = "Desfazer: %s (Ctrl+Z)" % h.nome_desfazer() if h.pode_desfazer() else "Nada a desfazer"
	_refazer.tooltip_text = "Refazer: %s (Ctrl+Y)" % h.nome_refazer() if h.pode_refazer() else "Nada a refazer"
	_gravar.text = "Gravar*" if editor.sujo else "Gravar"
	var linhas := [editor.dica()]
	if editor.medida() != "":
		linhas.append(editor.medida())
	linhas.append("%s · %s" % [_contagem, editor.caminho_atual.get_file() + (" (não gravado)" if editor.sujo else "")])
	if editor.modo == "jogar":
		linhas.append("Jogar: abrir porta e andar não entram no Desfazer nem no arquivo")
	else:
		linhas.append("Shift 15° · Alt livre · G grade · Ctrl+Z/Y · Ctrl+S")
	_status.text = "\n".join(linhas)
