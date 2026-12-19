class_name SecaoPintar
extends SecaoPainel
## Modo Pintar (espaço Modelar): as 4 camadas da pintura (cor, textura, tamanho), a camada do pincel,
## tamanho e força do pincel, borracha e tirar a pintura. Sem regra: pede tudo à FerramentaPintar.

var _info: Label
var _camadas: Array = []  ## [{usar: Button, cor: ColorPickerButton, tex: OptionButton, tam: SpinBox}]
var _bases: Array = []  ## bases de textura na ordem das listas ("" = sem)
var _raio: SpinBox
var _forca: SpinBox
var _borracha: CheckBox
var _tirar: Button


func titulo() -> String:
	return "Pintar"


func serve() -> bool:
	return editor.modo == "pintar" and _f() != null


func _f() -> FerramentaPintar:
	return painel.pintar


func montar() -> void:
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size.x = 200
	add_child(_info)
	_bases = [""]
	for t in BibliotecaTexturas.lista():
		_bases.append(t.base)
	var grupo := ButtonGroup.new()
	for k in PinturaFormas.MAX_CAMADAS:
		var h := HBoxContainer.new()
		add_child(h)
		var usar := Button.new()
		usar.text = str(k + 1)
		usar.toggle_mode = true
		usar.button_group = grupo
		usar.focus_mode = Control.FOCUS_NONE
		usar.tooltip_text = "Pintar com esta camada (tecla %d)" % (k + 1)
		usar.pressed.connect(func(): if _f(): _f().camada = k; atualizar())
		h.add_child(usar)
		var cor := ColorPickerButton.new()
		cor.custom_minimum_size = Vector2(28, 22)
		cor.edit_alpha = false
		cor.tooltip_text = "Cor da camada (tinge a textura)"
		cor.popup_closed.connect(func(): if _f(): _f().mudar_camada(k, {"cor": "#" + cor.color.to_html(false)}))
		h.add_child(cor)
		var tex := OptionButton.new()
		tex.focus_mode = Control.FOCUS_NONE
		tex.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tex.fit_to_longest_item = false
		tex.add_item("Só cor")
		for t in BibliotecaTexturas.lista():
			tex.add_icon_item(BibliotecaTexturas.miniatura(t.base), String(t.nome))
		tex.item_selected.connect(func(i): if _f() and not mudando(): _f().mudar_camada(k, {"textura": _bases[i] if i < _bases.size() else ""}))
		h.add_child(tex)
		var tam := UI.numero(h, 0.25, 16.0, 0.25, TexturasTerreno.METROS_PADRAO, " m", 58)
		tam.tooltip_text = "Tamanho da textura (metros por repetição)"
		tam.value_changed.connect(func(v): if _f() and not mudando(): _f().mudar_camada(k, {"metros": v}))
		_camadas.append({"usar": usar, "cor": cor, "tex": tex, "tam": tam})
	var lr := UI.linha(self, "Pincel")
	_raio = UI.numero(lr, 0.05, 5.0, 0.05, 0.3, " m")
	_raio.tooltip_text = "Raio do pincel ([ e ])"
	_raio.value_changed.connect(func(v): if _f() and not mudando(): _f().raio = v)
	var lf := UI.linha(self, "Força")
	_forca = UI.numero(lf, 0.05, 1.0, 0.05, 0.35, "")
	_forca.value_changed.connect(func(v): if _f() and not mudando(): _f().forca = v)
	_borracha = UI.marca(self, "Borracha", "Apaga sem segurar Ctrl")
	_borracha.toggled.connect(func(x): if _f(): _f().borracha = x)
	var fb := UI.fileira(self)
	_tirar = UI.botao("Tirar pintura", fb, "Tira a pintura da forma (Ctrl+Z desfaz)")
	_tirar.pressed.connect(func(): if _f(): _f().tirar_pintura())


func atualizar() -> void:
	var f := _f()
	if f == null or not serve():
		return
	var pintada := PinturaFormas.tem(f.forma())
	_info.text = ("Forma %s pintada." % f.forma_id) if pintada else "Arraste numa forma para pintar."
	var cms := f.camadas_atuais()
	for k in _camadas.size():
		var c: Dictionary = _camadas[k]
		var cm: Dictionary = cms[k]
		(c.usar as Button).set_pressed_no_signal(f.camada == k)
		var cor := String(cm.get("cor", "#ffffff"))
		(c.cor as ColorPickerButton).color = Color.html(cor) if Color.html_is_valid(cor) else Color.WHITE
		var base := TexturasTerreno.base_da_camada(cm) if cm.has("textura") else ""
		var i := _bases.find(base)
		if i < 0:
			i = 0
		(c.tex as OptionButton).select(i)
		if not (c.tam as SpinBox).get_line_edit().has_focus():
			(c.tam as SpinBox).set_value_no_signal(TexturasTerreno.metros(cm))
	if not _raio.get_line_edit().has_focus():
		_raio.set_value_no_signal(f.raio)
	if not _forca.get_line_edit().has_focus():
		_forca.set_value_no_signal(f.forca)
	_borracha.set_pressed_no_signal(f.borracha)
	_tirar.disabled = not pintada
