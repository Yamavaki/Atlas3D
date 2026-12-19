class_name SecaoDetalhes
extends SecaoPainel
## Modo Detalhes (espaço Modelar): a imagem do decal (miniaturas do atlas), tamanho, giro e cor.
## Sem regra: pede tudo à FerramentaDetalhes.

var _info: Label
var _botoes := {}  ## id da imagem -> Button
var _tam: SpinBox
var _giro: SpinBox
var _aleatorio: CheckBox
var _cor: ColorPickerButton


func titulo() -> String:
	return "Detalhes"


func serve() -> bool:
	return editor.modo == "detalhes" and _f() != null


func _f() -> FerramentaDetalhes:
	return painel.detalhes


func montar() -> void:
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size.x = 200
	add_child(_info)
	var grade := GridContainer.new()
	grade.columns = 4
	add_child(grade)
	var atlas: Texture2D = load(Decals.ATLAS) if ResourceLoader.exists(Decals.ATLAS) else null
	for i in Decals.IMAGENS.size():
		var id: String = Decals.IMAGENS[i][0]
		var b := Button.new()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = String(Decals.IMAGENS[i][1])
		b.custom_minimum_size = Vector2(44, 44)
		b.expand_icon = true
		# fundo claro: rachadura e fuligem são escuras e sumiriam no painel
		for estado in ["normal", "hover", "pressed", "hover_pressed"]:
			var st := StyleBoxFlat.new()
			st.bg_color = Color(0.62, 0.58, 0.52) if not "pressed" in estado else Color(0.8, 0.74, 0.6)
			st.set_border_width_all(2 if "pressed" in estado else 0)
			st.border_color = Color(1.0, 0.85, 0.4)
			st.set_corner_radius_all(3)
			b.add_theme_stylebox_override(estado, st)
		if atlas:
			var at := AtlasTexture.new()
			at.atlas = atlas
			var q := atlas.get_width() / float(Decals.LADO_ATLAS)
			at.region = Rect2((i % Decals.LADO_ATLAS) * q, floorf(i / float(Decals.LADO_ATLAS)) * q, q, q)
			b.icon = at
		else:
			b.text = id.left(3)
		b.pressed.connect(func(): if _f(): _f().escolher_imagem(id))
		grade.add_child(b)
		_botoes[id] = b
	var lt := UI.linha(self, "Tamanho")
	_tam = UI.numero(lt, 0.1, 10.0, 0.05, 1.0, " m")
	_tam.tooltip_text = "[ e ] mudam"
	_tam.value_changed.connect(func(v): if _f() and not mudando(): _f().tamanho = v)
	var lg := UI.linha(self, "Giro")
	_giro = UI.numero(lg, -180.0, 180.0, 15.0, 0.0, "°")
	_giro.value_changed.connect(func(v): if _f() and not mudando(): _f().giro = v)
	_aleatorio = UI.marca(self, "Giro aleatório", "Cada decal sai girado de um jeito")
	_aleatorio.toggled.connect(func(x): if _f(): _f().giro_aleatorio = x; atualizar())
	var lc := UI.linha(self, "Cor")
	_cor = ColorPickerButton.new()
	_cor.custom_minimum_size = Vector2(40, 22)
	_cor.edit_alpha = false
	_cor.tooltip_text = "Tinge a imagem (branco = como está)"
	_cor.popup_closed.connect(func(): if _f(): _f().cor = "" if _cor.color.is_equal_approx(Color.WHITE) else "#" + _cor.color.to_html(false))
	lc.add_child(_cor)
	UI.botao("↺", lc, "Sem tinta").pressed.connect(func(): if _f(): _f().cor = ""; atualizar())


func atualizar() -> void:
	var f := _f()
	if f == null or not serve():
		return
	_info.text = "%d decals no mapa." % editor.dados.get("decals", []).size()
	for id in _botoes:
		(_botoes[id] as Button).set_pressed_no_signal(f.imagem == id)
	if not _tam.get_line_edit().has_focus():
		_tam.set_value_no_signal(f.tamanho)
	if not _giro.get_line_edit().has_focus():
		_giro.set_value_no_signal(f.giro)
	_giro.editable = not f.giro_aleatorio
	_aleatorio.set_pressed_no_signal(f.giro_aleatorio)
	_cor.color = Color.html(f.cor) if f.cor != "" and Color.html_is_valid(f.cor) else Color.WHITE
