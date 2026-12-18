class_name UI
extends RefCounted
## Peças de interface dos painéis do editor: caixa, linha com rótulo, botão, número, escolha, marca.
## Um lugar só para o jeito dos painéis: mudar aqui muda todos.

const FUNDO := Color(0.08, 0.08, 0.1, 0.82)
const ROTULO := 78  ## largura do rótulo da linha
const NUMERO := 96  ## largura do campo de número


## Caixa escura com uma coluna dentro, presa num canto da tela. canto: "baixo_esquerda" ou "cima_direita".
## Devolve {caixa: PanelContainer, coluna: VBoxContainer}.
static func caixa(pai: Node, titulo: String, canto: String) -> Dictionary:
	var c := PanelContainer.new()
	if canto == "cima_direita":
		c.anchor_left = 1.0
		c.anchor_right = 1.0
		c.offset_right = -12
		c.offset_top = 12
		c.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	else:
		c.anchor_top = 1.0
		c.anchor_bottom = 1.0
		c.offset_left = 12
		c.offset_bottom = -12
		c.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var fundo := StyleBoxFlat.new()
	fundo.bg_color = FUNDO
	fundo.set_corner_radius_all(6)
	fundo.set_content_margin_all(10)
	c.add_theme_stylebox_override("panel", fundo)
	pai.add_child(c)
	var v := coluna(c)
	var t := Label.new()
	t.text = titulo
	t.add_theme_font_size_override("font_size", 18)
	v.add_child(t)
	return {"caixa": c, "coluna": v}


static func coluna(pai: Node) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	pai.add_child(v)
	return v


## Linha com rótulo à esquerda (rótulo "" = sem rótulo).
static func linha(pai: Node, rotulo: String, largura := ROTULO) -> HBoxContainer:
	var h := HBoxContainer.new()
	pai.add_child(h)
	if rotulo != "" or largura == ROTULO:
		var l := Label.new()
		l.text = rotulo
		l.custom_minimum_size.x = largura
		h.add_child(l)
	return h


static func botao(texto: String, pai: Node, dica := "") -> Button:
	var b := Button.new()
	b.text = texto
	b.tooltip_text = dica
	b.focus_mode = Control.FOCUS_NONE
	pai.add_child(b)
	return b


## Campo de número. Enter solta o teclado (os atalhos voltam a valer).
static func numero(pai: Node, mn: float, mx: float, passo: float, valor: float, sufixo: String, largura := NUMERO) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = mn
	s.max_value = mx
	s.step = passo
	s.value = valor
	s.suffix = sufixo
	s.custom_minimum_size.x = largura
	var campo := s.get_line_edit()
	campo.focus_mode = Control.FOCUS_CLICK
	campo.text_submitted.connect(func(_t): campo.release_focus())
	pai.add_child(s)
	return s


## Lista de escolha com os nomes de pares [nome, valor].
static func escolha(pai: Node, pares: Array, dica := "") -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.tooltip_text = dica
	for par in pares:
		o.add_item(String(par[0]))
	pai.add_child(o)
	return o


## Escolhe na lista o item de valor "valor" (pares [nome, valor]); sem ele, o primeiro.
static func escolher(o: OptionButton, pares: Array, valor: Variant) -> void:
	o.select(maxi(0, pares.map(func(x): return x[1]).find(valor)))


static func marca(pai: Node, texto: String, dica := "") -> CheckBox:
	var c := CheckBox.new()
	c.text = texto
	c.tooltip_text = dica
	c.focus_mode = Control.FOCUS_NONE
	pai.add_child(c)
	return c
