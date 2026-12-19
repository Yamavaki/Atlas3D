class_name SecaoObjeto
extends SecaoPainel
## Modo Objetos: o objeto escolhido (ou o que vai ser colocado): giro, tamanho, a cor de cada parte, como
## barra o token, duplicar e apagar. Com vários escolhidos mexe em todos (cores só se o asset é o mesmo).
## Sem regra: pede tudo à FerramentaObjetos, que pede ao EdicaoObjetos (núcleo).

const HITBOX := [["auto", "Automático"], ["barra", "Barra (não passa)"], ["sobe", "Sobe (vira chão)"], ["passa", "Passa por cima"]]

var _nome: Label
var _giro: SpinBox
var _escala: SpinBox
var _cores: VBoxContainer
var _linhas_cor: Array = []  ## [{linha, rotulo, botao}]
var _hitbox: OptionButton
var _tapa: CheckBox
var _curvo: CheckBox
var _topo: SpinBox
var _linha_topo: Control
var _linha_hitbox: Control
var _acoes: Control


func titulo() -> String:
	return "Objeto"


func serve() -> bool:
	var f := _f()
	return editor.modo == "objetos" and f != null and (f.asset_escolhido != "" or not f.objetos_escolhidos().is_empty())


func _f() -> FerramentaObjetos:
	return painel.objetos


func montar() -> void:
	_nome = Label.new()
	_nome.add_theme_color_override("font_color", UI.TITULO)
	_nome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_nome)
	var lg := UI.linha(self, "Giro")
	_giro = UI.numero(lg, 0, 359, 1, 0, "°")
	_giro.value_changed.connect(func(x): if not mudando() and _f(): _f().por_giro(x))
	UI.botao("⟲", lg, "Gira 15° ([; Shift = 90°)").pressed.connect(func(): if _f(): _f().girar(-FerramentaObjetos.GIRO))
	UI.botao("⟳", lg, "Gira 15° (]; Shift = 90°)").pressed.connect(func(): if _f(): _f().girar(FerramentaObjetos.GIRO))
	var le := UI.linha(self, "Tamanho")
	_escala = UI.numero(le, EdicaoObjetos.ESCALA_MIN, EdicaoObjetos.ESCALA_MAX, 0.05, 1, "×")
	_escala.value_changed.connect(func(x): if not mudando() and _f(): _f().por_escala(x))
	UI.botao("1×", le, "Tamanho original").pressed.connect(func(): if _f(): _f().por_escala(1.0))
	UI.titulo(self, "Cores")
	_cores = VBoxContainer.new()
	add_child(_cores)
	for p in Catalogo.MAX_PARTES:
		var l := UI.linha(_cores, "Parte")
		var bt := ColorPickerButton.new()
		bt.custom_minimum_size = Vector2(96, 24)
		bt.edit_alpha = false
		bt.tooltip_text = "Cor desta parte (a textura continua: muda só a cor)"
		var parte := p
		bt.color_changed.connect(func(c): if not mudando() and _f(): _f().colorir(parte, "#" + c.to_html(false)))
		l.add_child(bt)
		UI.botao("↺", l, "Volta à cor original do modelo").pressed.connect(func(): if _f(): _f().colorir(parte, ""))
		_linhas_cor.append({"linha": l, "rotulo": l.get_child(0), "botao": bt})
	_curvo = UI.marca(self, "Cantos curvos", "Balcão e cerca: o canto vira curva")
	_curvo.toggled.connect(func(x): if not mudando() and _f(): _f().curvar(x))
	_linha_hitbox = VBoxContainer.new()
	add_child(_linha_hitbox)
	var lh := UI.linha(_linha_hitbox, "No jogo")
	_hitbox = UI.escolha(lh, HITBOX, "Como o objeto age com o token (Automático decide pelo tamanho)")
	_hitbox.item_selected.connect(func(i): if not mudando() and _f(): _f().mudar_hitbox({"tipo": HITBOX[i][0]}))
	_tapa = UI.marca(_linha_hitbox, "Tapa a visão", "Estante, pilha de caixas: o token não vê através")
	_tapa.toggled.connect(func(x): if not mudando() and _f(): _f().mudar_hitbox({"tapa_visao": x}))
	_linha_topo = UI.linha(_linha_hitbox, "Pisa a")
	_topo = UI.numero(_linha_topo, 0.0, 5.0, 0.01, 0.5, " m")
	_topo.tooltip_text = "Altura onde o token fica em cima (cadeira: o assento)"
	_topo.value_changed.connect(func(v): if not mudando() and _f(): _f().mudar_hitbox({"topo": v / _escala_y()}))
	UI.botao("↺", _linha_topo, "Volta à altura do catálogo").pressed.connect(func(): if _f(): _f().mudar_hitbox({"topo": -1.0}))
	_acoes = UI.fileira(self)
	UI.botao("Duplicar", _acoes, "Cópia ao lado (Ctrl+D)").pressed.connect(func(): if _f(): _f().duplicar())
	UI.botao("Apagar", _acoes, "Apaga (Delete; Ctrl+Z desfaz)").pressed.connect(func(): if _f(): _f().apagar())


func atualizar() -> void:
	var f := _f()
	if f == null or not serve():
		return
	var colocando := f.asset_escolhido != ""
	var objs := f.objetos_escolhidos()
	var asset := f.asset_escolhido if colocando else Catalogo.asset_de(objs[0])
	var mesmo := colocando or objs.all(func(o): return Catalogo.asset_de(o) == asset)
	var e := Catalogo.padrao().de(asset)
	if colocando:
		_nome.text = "Colocando: %s" % e.nome
	elif objs.size() == 1:
		_nome.text = String(e.nome)
	else:
		_nome.text = "%d objetos" % objs.size()
	var giro := float(f.novo.giro) if colocando else float(objs[0].get("giro", 0.0))
	var esc := float(f.novo.escala) if colocando else Catalogo.escala_de(objs[0]).x
	if not _giro.get_line_edit().has_focus():
		_giro.set_value_no_signal(giro)
	if not _escala.get_line_edit().has_focus():
		_escala.set_value_no_signal(esc)
	var cores: Dictionary = f.novo.cores if colocando else objs[0].get("cores", {})
	var partes: Array = e.partes
	var mod := BibliotecaAssets.modelo(asset, false)
	for p in Catalogo.MAX_PARTES:
		var lc: Dictionary = _linhas_cor[p]
		var tem := mesmo and p < partes.size()
		(lc.linha as Control).visible = tem
		if tem:
			(lc.rotulo as Label).text = String(partes[p])
			var hex = cores.get(str(p))
			(lc.botao as ColorPickerButton).color = Color.from_string(String(hex), _cor_original(mod, p)) if hex != null else _cor_original(mod, p)
	_curvo.visible = not Modulares.de(e).is_empty()
	_curvo.set_pressed_no_signal(f.cantos_curvos if colocando else bool(objs[0].get("curvo", false)))
	_linha_hitbox.visible = not colocando
	_acoes.visible = not colocando
	if not colocando:
		var h: Dictionary = objs[0].get("hitbox", {}) if typeof(objs[0].get("hitbox")) == TYPE_DICTIONARY else {}
		var tipo := String(h.get("tipo", "auto"))
		for i in HITBOX.size():
			if HITBOX[i][0] == tipo:
				_hitbox.select(i)
		_hitbox.set_item_text(0, "Automático (%s)" % Catalogo.hitbox_tipo(e, objs[0]))
		_tapa.set_pressed_no_signal(bool(h.get("tapa_visao", e.hitbox.get("tapa_visao", false))))
		_linha_topo.visible = Catalogo.hitbox_tipo(e, objs[0]) == "sobe"
		if _linha_topo.visible and not _topo.get_line_edit().has_focus():
			_topo.set_value_no_signal(Catalogo.altura_topo(e, objs[0]))


## Escala de altura do objeto escolhido (o topo fica na receita na escala do catálogo).
func _escala_y() -> float:
	var objs := _f().objetos_escolhidos()
	if objs.is_empty():
		return 1.0
	var e := Catalogo.padrao().de(Catalogo.asset_de(objs[0]))
	return maxf(float(e.escala) * Catalogo.escala_de(objs[0]).y, 0.01)


## A cor da parte como veio no modelo (para o botão de cor começar nela).
static func _cor_original(mod: Dictionary, parte: int) -> Color:
	if mod.is_empty():
		return Color.WHITE
	for p in mod.pecas:
		var m: Mesh = p.malha
		if parte < m.get_surface_count():
			var mat := m.surface_get_material(parte) as ShaderMaterial
			if mat:
				var c: Color = mat.get_shader_parameter("cor_base")
				return c
	return Color.WHITE
