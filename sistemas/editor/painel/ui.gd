class_name UI
extends RefCounted
## Peças de interface do editor: tema, faixas da tela, seção dobrável, linha com rótulo, botão, número,
## escolha, marca e a escala da interface.
## Um lugar só para o jeito dos painéis: mudar aqui muda todos.

const FUNDO_BARRA := Color(0.07, 0.07, 0.09, 0.94)  ## barras fixas (cima, ferramentas, propriedades, status)
const TITULO := Color(0.95, 0.82, 0.55)  ## títulos de grupo e de seção
const APAGADO := Color(0.7, 0.7, 0.72)
const ROTULO := 78  ## largura do rótulo da linha
const NUMERO := 96  ## largura do campo de número
const FONTE := 14  ## tamanho da letra da interface
const FONTE_PEQUENA := 12
## Faixas fixas da tela (em pixels da tela de 1920 × 1080; a escala da interface multiplica)
const ALTURA_TOPO := 38
const ALTURA_STATUS := 26
const LARGURA_FERRAMENTAS := 150
const LARGURA_PROPRIEDADES := 340
const ALTURA_NAVEGADOR := 150  ## navegador de assets (Decorar), em cima do rodapé
const ESCALA_MINIMA_AUTO := 0.9  ## notebook de 768 px: a letra não fica menor que isto
const ARQUIVO_CONFIG := "user://interface.cfg"

static var _tema: Theme


## Tema único da interface (letra, margens). A Etapa 12 (visual Art Déco) troca só isto.
static func tema() -> Theme:
	if _tema:
		return _tema
	_tema = Theme.new()
	_tema.default_font_size = FONTE
	for tipo in ["Button", "OptionButton", "MenuButton", "CheckBox", "CheckButton"]:
		for estado in ["normal", "hover", "pressed", "disabled", "focus"]:
			var base := ThemeDB.get_default_theme().get_stylebox(estado, tipo)
			if base == null:
				continue
			var sb := base.duplicate() as StyleBox
			sb.content_margin_top = 3
			sb.content_margin_bottom = 3
			sb.content_margin_left = maxf(5, sb.content_margin_left * 0.6)
			sb.content_margin_right = maxf(5, sb.content_margin_right * 0.6)
			_tema.set_stylebox(estado, tipo, sb)
	_tema.set_constant("separation", "HBoxContainer", 4)
	_tema.set_constant("separation", "VBoxContainer", 4)
	return _tema


## Fundo de barra fixa (sem cantos redondos, encostada na borda da tela).
static func fundo_barra(c: Control, margem := 6) -> void:
	var fundo := StyleBoxFlat.new()
	fundo.bg_color = FUNDO_BARRA
	fundo.set_content_margin_all(margem)
	c.add_theme_stylebox_override("panel", fundo)


## Título pequeno de grupo (barra de ferramentas, seções).
static func titulo(pai: Node, texto: String) -> Label:
	var l := Label.new()
	l.text = texto
	l.add_theme_font_size_override("font_size", FONTE_PEQUENA)
	l.add_theme_color_override("font_color", TITULO)
	pai.add_child(l)
	return l


## Seção que abre e fecha clicando no título. Devolve {cabeca: Button, corpo: VBoxContainer, caixa}.
## O corpo fechado não é desenhado (some da árvore de desenho).
static func dobravel(pai: Node, texto: String, aberta := true) -> Dictionary:
	var bloco := VBoxContainer.new()
	bloco.add_theme_constant_override("separation", 4)
	pai.add_child(bloco)
	var cab := Button.new()
	cab.toggle_mode = true
	cab.button_pressed = aberta
	cab.flat = true
	cab.focus_mode = Control.FOCUS_NONE
	cab.alignment = HORIZONTAL_ALIGNMENT_LEFT
	cab.add_theme_color_override("font_color", TITULO)
	cab.add_theme_color_override("font_pressed_color", TITULO)
	cab.add_theme_color_override("font_hover_pressed_color", TITULO)
	bloco.add_child(cab)
	var corpo := VBoxContainer.new()
	corpo.add_theme_constant_override("separation", 4)
	bloco.add_child(corpo)
	var escrever := func(aberto: bool) -> void:
		cab.text = ("▾  " if aberto else "▸  ") + texto
		corpo.visible = aberto
	escrever.call(aberta)
	cab.toggled.connect(escrever)
	return {"cabeca": cab, "corpo": corpo, "caixa": bloco}


## Linha que quebra sozinha quando não cabe (botões de uma seção estreita).
static func fileira(pai: Node) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 4)
	f.add_theme_constant_override("v_separation", 4)
	pai.add_child(f)
	return f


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


## Prende o controle numa faixa da tela: "topo", "status", "esquerda" (ferramentas), "direita" (propriedades),
## "navegador" (assets, entre as duas colunas, em cima do rodapé).
static func faixa(c: Control, lado: String) -> void:
	match lado:
		"topo":
			c.set_anchors_preset(Control.PRESET_TOP_WIDE)
			c.offset_bottom = ALTURA_TOPO
		"status":
			c.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
			c.offset_top = -ALTURA_STATUS
		"esquerda":
			c.set_anchors_preset(Control.PRESET_LEFT_WIDE)
			c.offset_top = ALTURA_TOPO
			c.offset_bottom = -ALTURA_STATUS
			c.offset_right = LARGURA_FERRAMENTAS
		"navegador":
			c.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
			c.offset_left = LARGURA_FERRAMENTAS
			c.offset_right = -LARGURA_PROPRIEDADES
			c.offset_bottom = -ALTURA_STATUS
			c.offset_top = -ALTURA_STATUS - ALTURA_NAVEGADOR
		"direita":
			c.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
			c.offset_top = ALTURA_TOPO
			c.offset_bottom = -ALTURA_STATUS
			c.offset_left = -LARGURA_PROPRIEDADES


# ------------------------------------------------------------------ escala da interface
## Escala escolhida (0 = automática) gravada neste computador (não no mapa).
static func escala_gravada() -> float:
	var cfg := ConfigFile.new()
	if cfg.load(ARQUIVO_CONFIG) != OK:
		return 0.0
	return float(cfg.get_value("interface", "escala", 0.0))


static func gravar_escala(escala: float) -> void:
	var cfg := ConfigFile.new()
	cfg.load(ARQUIVO_CONFIG)
	cfg.set_value("interface", "escala", escala)
	cfg.save(ARQUIVO_CONFIG)


## Aplica a escala na janela (modo de esticar "canvas_items": a interface já encolhe com a janela; aqui se
## corrige para a letra ficar no tamanho escolhido). escala = quantas vezes o tamanho de 1920 × 1080 (1 = letra
## de 14 px na tela); 0 = automática: acompanha a janela, mas nunca menor que ESCALA_MINIMA_AUTO (notebook de
## 768 px). Sem tela (testes), não faz nada.
static func aplicar_escala(janela: Window, escala: float) -> void:
	if DisplayServer.get_name() == "headless" or janela.content_scale_mode != Window.CONTENT_SCALE_MODE_CANVAS_ITEMS:
		return
	var base_tam := Vector2(janela.content_scale_size)
	if base_tam.x <= 0.0 or base_tam.y <= 0.0:
		return
	var t := Vector2(janela.size)
	var natural := minf(t.x / base_tam.x, t.y / base_tam.y)  # o que o Godot já faz sozinho
	var quer := maxf(natural, ESCALA_MINIMA_AUTO) if escala <= 0.0 else escala
	janela.content_scale_factor = quer / maxf(natural, 0.01)
