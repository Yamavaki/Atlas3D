extends CanvasLayer
## Painel do modo Terreno (F2), no canto de cima à direita: pincel, camadas de pintura (como as do
## Photoshop: ordem, visível, material, cor e segunda cor), água e gerador.
## Entrada: cliques. Saída: chama a FerramentaTerreno e o EditorCena (EdicaoTerreno faz as contas). Sem regra.

@export var editor: EditorCena
@export var ferramenta: FerramentaTerreno

const TIPOS_GERAR := [["Plano", "plano"], ["Acidentado", "acidentado"]]

var _caixa: PanelContainer
var _botoes := {}
var _raio: SpinBox
var _forca: SpinBox
var _lista: VBoxContainer
var _chave_lista := "-"
var _nova: Button
var _prof: SpinBox
var _larg: SpinBox
var _gerar_tipo: OptionButton
var _tam: SpinBox
var _amp: SpinBox
var _esc: SpinBox
var _semente: SpinBox
var _mudando := false


func _ready() -> void:
	_caixa = PanelContainer.new()
	_caixa.anchor_left = 1.0
	_caixa.anchor_right = 1.0
	_caixa.offset_right = -12
	_caixa.offset_top = 12
	_caixa.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var fundo := StyleBoxFlat.new()
	fundo.bg_color = Color(0.08, 0.08, 0.1, 0.82)
	fundo.set_corner_radius_all(6)
	fundo.set_content_margin_all(10)
	_caixa.add_theme_stylebox_override("panel", fundo)
	add_child(_caixa)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_caixa.add_child(v)
	var titulo := Label.new()
	titulo.text = "Terreno"
	titulo.add_theme_font_size_override("font_size", 18)
	v.add_child(titulo)

	# ferramentas
	var grupo := ButtonGroup.new()
	var grade := GridContainer.new()
	grade.columns = 3
	v.add_child(grade)
	for par in FerramentaTerreno.FERRAMENTAS:
		var b := Button.new()
		b.text = par[1]
		b.toggle_mode = true
		b.button_group = grupo
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func(): ferramenta.ferramenta = par[0]; ferramenta.cancelar(); editor.ferramenta_mudou.emit())
		grade.add_child(b)
		_botoes[par[0]] = b
	var lp := _linha(v, "Pincel")
	_raio = _numero(lp, 0.5, 40.0, 0.5, 4.0, " m")
	_raio.tooltip_text = "Tamanho do pincel (raio). [ e ] também mudam"
	_raio.value_changed.connect(func(x): if not _mudando: ferramenta.raio = x)
	_forca = _numero(lp, 5.0, 100.0, 5.0, 40.0, " %")
	_forca.tooltip_text = "Força de cada toque do pincel"
	_forca.value_changed.connect(func(x): if not _mudando: ferramenta.forca = x / 100.0)

	# camadas: a de cima primeiro (como no Photoshop); a última da lista é o fundo
	var tc := Label.new()
	tc.text = "Camadas (a de cima cobre as de baixo)"
	v.add_child(tc)
	_lista = VBoxContainer.new()
	_lista.add_theme_constant_override("separation", 3)
	v.add_child(_lista)
	var ln := _linha(v, "")
	_nova = _botao("+ Camada", ln)
	_nova.tooltip_text = "Camada nova em cima de todas (até %d)" % Terreno.MAX_CAMADAS
	_nova.pressed.connect(func(): editor.aplicar(EdicaoTerreno.nova_camada(editor.dados, "Camada", "terra")))

	# água
	var la := _linha(v, "Água")
	_prof = _numero(la, 0.3, 10.0, 0.1, 1.5, " m")
	_prof.tooltip_text = "Profundidade do lago novo"
	_prof.value_changed.connect(func(x): if not _mudando: ferramenta.profundidade_lago = x)
	_larg = _numero(la, 1.0, 40.0, 0.5, 4.0, " m")
	_larg.tooltip_text = "Largura do rio novo"
	_larg.value_changed.connect(func(x): if not _mudando: ferramenta.largura_rio = x)

	# gerador
	var lg := _linha(v, "Gerar")
	_gerar_tipo = OptionButton.new()
	_gerar_tipo.focus_mode = Control.FOCUS_NONE
	for par in TIPOS_GERAR:
		_gerar_tipo.add_item(par[0])
	_gerar_tipo.select(1)
	lg.add_child(_gerar_tipo)
	_tam = _numero(lg, 16.0, 1024.0, 16.0, 128.0, " m")
	_tam.tooltip_text = "Lado do mapa (quadrado a partir do 0, 0)"
	var lg2 := _linha(v, "")
	_amp = _numero(lg2, 0.5, 60.0, 0.5, 6.0, " m")
	_amp.tooltip_text = "Altura dos morros"
	_esc = _numero(lg2, 8.0, 400.0, 4.0, 45.0, " m")
	_esc.tooltip_text = "Largura dos morros"
	_semente = _numero(lg2, 0.0, 99999.0, 1.0, 1.0, "")
	_semente.tooltip_text = "Semente (outro número, outro relevo)"
	var gb := _botao("Gerar", lg2)
	gb.tooltip_text = "Troca o relevo da área (a pintura fica; Ctrl+Z desfaz)"
	gb.pressed.connect(_gerar)

	if editor:
		editor.ferramenta_mudou.connect(_atualizar)
		editor.mudou.connect(_atualizar)
		editor.modo_mudou.connect(func(_m): _atualizar())
	_atualizar()


func _gerar() -> void:
	var lado := _tam.value
	ferramenta.gerar(TIPOS_GERAR[_gerar_tipo.selected][1], Rect2(0, 0, lado, lado),
		{"semente": int(_semente.value), "amplitude_m": _amp.value, "escala_m": _esc.value})


func _atualizar() -> void:
	if editor == null or ferramenta == null:
		return
	_caixa.visible = editor.modo == "terreno"
	if not _caixa.visible:
		return
	_mudando = true
	if _botoes.has(ferramenta.ferramenta):
		(_botoes[ferramenta.ferramenta] as Button).set_pressed(true)  # o grupo solta os outros
	_raio.set_value_no_signal(ferramenta.raio)
	_forca.set_value_no_signal(ferramenta.forca * 100.0)
	var t := ferramenta.terreno()
	var chave := str([t.camadas, ferramenta.camada])
	if chave != _chave_lista:
		_chave_lista = chave
		_encher_camadas(t)
	_nova.disabled = t.camadas.size() >= Terreno.MAX_CAMADAS
	_mudando = false


## Uma linha por camada, a de cima primeiro: pintar com ela, visível, nome, material, cor, cor 2, ordem, apagar.
func _encher_camadas(t: Terreno) -> void:
	for f in _lista.get_children():
		_lista.remove_child(f)
		f.queue_free()
	var pincel := ferramenta._camada_do_pincel()
	var grupo := ButtonGroup.new()
	for k in range(t.camadas.size() - 1, -1, -1):
		var cm: Dictionary = t.camadas[k]
		var id := String(cm.get("id", ""))
		var fundo := k == 0
		var h := HBoxContainer.new()
		_lista.add_child(h)
		var usar := CheckBox.new()
		usar.button_group = grupo
		usar.focus_mode = Control.FOCUS_NONE
		usar.disabled = fundo
		usar.tooltip_text = "O fundo cobre tudo embaixo (não se pinta)" if fundo else "Pintar com esta camada"
		usar.set_pressed_no_signal(id == pincel)
		usar.pressed.connect(_usar_camada.bind(id))
		h.add_child(usar)
		var ver := CheckBox.new()
		ver.focus_mode = Control.FOCUS_NONE
		ver.tooltip_text = "Visível (desmarcada: a camada some, a pintura fica guardada)"
		ver.set_pressed_no_signal(bool(cm.get("visivel", true)))
		ver.toggled.connect(_ver_camada.bind(id))
		h.add_child(ver)
		var nome := LineEdit.new()
		nome.text = String(cm.get("nome", id))
		nome.custom_minimum_size.x = 80
		nome.text_submitted.connect(func(x): _mudar(id, {"nome": x}); nome.release_focus())
		h.add_child(nome)
		var mat := OptionButton.new()
		mat.focus_mode = Control.FOCUS_NONE
		for par in FerramentaTerreno.MATERIAIS:
			mat.add_item(par[0])
		mat.select(maxi(0, FerramentaTerreno.MATERIAIS.map(func(x): return x[1]).find(String(cm.get("material", "grama")))))
		mat.item_selected.connect(func(i): _mudar(id, {"material": FerramentaTerreno.MATERIAIS[i][1]}))
		h.add_child(mat)
		var cores := MalhaTerreno.cores_da_camada(cm)
		var c1 := ColorPickerButton.new()
		c1.custom_minimum_size = Vector2(26, 22)
		c1.color = cores[0]
		c1.edit_alpha = false
		c1.tooltip_text = "Cor da camada"
		c1.popup_closed.connect(func(): _mudar(id, {"cor": "#" + c1.color.to_html(false)}))
		h.add_child(c1)
		var c2 := ColorPickerButton.new()
		c2.custom_minimum_size = Vector2(26, 22)
		c2.color = cores[1]
		c2.edit_alpha = false
		c2.tooltip_text = "Segunda cor (manchas da textura)"
		c2.popup_closed.connect(func(): _mudar(id, {"cor2": "#" + c2.color.to_html(false)}))
		h.add_child(c2)
		var volta := _botao("↺", h)
		volta.tooltip_text = "Volta às cores do material"
		volta.pressed.connect(func(): _mudar(id, {"cor": null, "cor2": null}))
		var sobe := _botao("▲", h)
		sobe.disabled = fundo or k == t.camadas.size() - 1
		sobe.pressed.connect(func(): editor.aplicar(EdicaoTerreno.mover_camada(editor.dados, id, 1)))
		var desce := _botao("▼", h)
		desce.disabled = fundo or k == 1
		desce.pressed.connect(func(): editor.aplicar(EdicaoTerreno.mover_camada(editor.dados, id, -1)))
		var apaga := _botao("✕", h)
		apaga.disabled = fundo
		apaga.tooltip_text = "Apaga a camada e a pintura dela (Ctrl+Z desfaz)"
		apaga.pressed.connect(func(): editor.aplicar(EdicaoTerreno.apagar_camada(editor.dados, id)))


## Mostra ou esconde a camada (visível = tira o campo; escondida = visivel false).
func _ver_camada(x: bool, id: String) -> void:
	var campos := {"visivel": false}
	if x:
		campos.visivel = null
	_mudar(id, campos)


## Pintar com a camada id (troca para o pincel de pintar, se estava em outro).
func _usar_camada(id: String) -> void:
	ferramenta.camada = id
	if ferramenta.ferramenta not in ["pintar", "apagar"]:
		ferramenta.ferramenta = "pintar"
	editor.ferramenta_mudou.emit()


func _mudar(id: String, campos: Dictionary) -> void:
	if _mudando:
		return
	editor.aplicar(EdicaoTerreno.mudar_camada(editor.dados, id, campos))


func _linha(pai: Control, rotulo: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	pai.add_child(h)
	if rotulo != "":
		var l := Label.new()
		l.text = rotulo
		l.custom_minimum_size.x = 52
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
	s.custom_minimum_size.x = 84
	s.get_line_edit().focus_mode = Control.FOCUS_CLICK
	pai.add_child(s)
	return s
