class_name SecaoMateriais
extends SecaoPainel
## Modo Materiais: a biblioteca de materiais das estruturas e o editor do escolhido, como num editor de
## imagem: textura, tamanho, repetição, giro, deslocamento, tinta, 2ª cor, brilho, contraste, saturação,
## matiz, aspereza e relevo. Cada controle muda a receita na hora (arrastar = um passo do Desfazer).
## Sem regra: pede tudo ao EdicaoMateriais (núcleo) e à FerramentaMateriais.

const SEM_TEXTURA := "Sem textura (cor lisa)"

var _lista: ItemList
var _nome: LineEdit
var _apagar: Button
var _usos: Label
var _so_peca: Button
var _so_casa: Button
var _textura: OptionButton
var _texturas: Array = []  ## bases na ordem do _textura (índice 0 = sem textura)
var _num := {}  ## chave -> SpinBox
var _desl := {}  ## chave -> HSlider
var _tinta: ColorPickerButton
var _com_cor2: CheckBox
var _cor2: ColorPickerButton
var _ajustes: Control
var _nomes: Array = []
var _chave_lista := ""
var _versao := 0  ## sobe a cada mudança da receita: a lista e o "em uso" só se refazem com ela
var _visto := ""  ## versão:material da última vez que a lista e o "em uso" foram vistos


func titulo() -> String:
	return "Materiais"


func serve() -> bool:
	return editor.modo == "materiais" and _f() != null


func _f() -> FerramentaMateriais:
	return painel.materiais


func montar() -> void:
	editor.mudou.connect(func(): _versao += 1)
	_lista = ItemList.new()
	_lista.custom_minimum_size = Vector2(0, 150)
	_lista.fixed_icon_size = Vector2i(28, 28)
	_lista.focus_mode = Control.FOCUS_NONE
	_lista.tooltip_text = "Material do pincel (Alt+clique no mapa pega o de uma parede, piso ou telhado)"
	_lista.item_selected.connect(func(i): if not mudando() and _f(): _f().escolher_material(String(_nomes[i])))
	add_child(_lista)
	var acoes := UI.fileira(self)
	UI.botao("Novo", acoes, "Material novo (cor lisa)").pressed.connect(_novo.bind(false))
	UI.botao("Duplicar", acoes, "Cópia do escolhido, para variar só algumas paredes").pressed.connect(_novo.bind(true))
	_apagar = UI.botao("Apagar", acoes, "Só se nada usa o material")
	_apagar.pressed.connect(_apagar_escolhido)
	var ln := UI.linha(self, "Nome")
	_nome = LineEdit.new()
	_nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nome.tooltip_text = "Enter renomeia (quem usa acompanha)"
	_nome.text_submitted.connect(_renomear)
	ln.add_child(_nome)
	_usos = Label.new()
	_usos.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_usos.modulate.a = 0.75
	_usos.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_usos)
	_usos.tooltip_text = "Mudar o material muda todos os lugares que usam ele"
	var ls := UI.fileira(self)
	_so_peca = UI.botao("Só nesta peça", ls, "Cópia do material só para a última parede, piso ou telhado clicado (Alt+clique pega sem pintar)")
	_so_peca.pressed.connect(func(): _f().separar(false))
	_so_casa = UI.botao("Só nesta casa", ls, "Cópia do material para o que usa ele na casa da última peça clicada")
	_so_casa.pressed.connect(func(): _f().separar(true))

	UI.titulo(self, "Textura")
	var lt := UI.linha(self, "Imagem")
	_textura = OptionButton.new()
	_textura.focus_mode = Control.FOCUS_NONE
	_textura.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_textura.fit_to_longest_item = false
	_textura.item_selected.connect(func(i): _mudar({"textura": String(_texturas[i])}))
	lt.add_child(_textura)
	_numero("metros_por_repeticao", "Tamanho", 0.1, 20.0, 0.1, " m", "Metros que a imagem cobre")
	var lr := UI.linha(self, "Repetir")
	_numero("repeticao:0", "", 0.1, 20.0, 0.1, " ×", "Repetições na largura", lr)
	_numero("repeticao:1", "", 0.1, 20.0, 0.1, " ×", "Repetições na altura", lr)
	var lg := UI.linha(self, "Giro")
	_numero("giro", "", -180.0, 180.0, 1.0, "°", "Gira a imagem", lg)
	UI.botao("90°", lg, "Gira 90°").pressed.connect(func(): _mudar({"giro": wrapf(_valor("giro") + 90.0, -180.0, 180.0)}))
	var ld := UI.linha(self, "Deslocar")
	_numero("deslocamento:0", "", -1.0, 1.0, 0.05, "", "Empurra a imagem na largura (fração)", ld)
	_numero("deslocamento:1", "", -1.0, 1.0, 0.05, "", "Empurra a imagem na altura (fração)", ld)

	UI.titulo(self, "Cor")
	var lc := UI.linha(self, "Tinta")
	_tinta = _botao_cor(lc, "Multiplica a imagem (branco = como veio)")
	_tinta.color_changed.connect(func(c): _mudar({"tinta": "#" + c.to_html(false)}, "tinta"))
	var l2 := UI.linha(self, "2ª cor")
	_com_cor2 = UI.marca(l2, "", "Pinta as partes escuras com outra cor (pedra com rejunte, telha com musgo)")
	_com_cor2.toggled.connect(func(x): _mudar({"cor2": "#" + _cor2.color.to_html(false) if x else ""}))
	_cor2 = _botao_cor(l2, "Cor das partes escuras")
	_cor2.color_changed.connect(func(c): if _com_cor2.button_pressed: _mudar({"cor2": "#" + c.to_html(false)}, "cor2"))
	_ajustes = UI.coluna(self)
	_deslizante("brilho", "Brilho", -1.0, 1.0, 0.01)
	_deslizante("contraste", "Contraste", 0.0, 2.0, 0.01)
	_deslizante("saturacao", "Saturação", 0.0, 2.0, 0.01)
	_deslizante("matiz", "Matiz", -180.0, 180.0, 1.0)
	_deslizante("aspereza", "Aspereza", 0.0, 1.0, 0.01)
	_deslizante("relevo", "Relevo", 0.0, 2.0, 0.05)
	UI.botao("Restaurar ajustes", self, "Volta textura, giro e cores ao padrão (mantém a imagem)").pressed.connect(_restaurar)


func _botao_cor(pai: Node, dica: String) -> ColorPickerButton:
	var b := ColorPickerButton.new()
	b.custom_minimum_size = Vector2(72, 24)
	b.edit_alpha = false
	b.tooltip_text = dica
	pai.add_child(b)
	return b


## Campo de número para a chave (chave:i = item i de uma lista, como repeticao:0).
func _numero(chave: String, rotulo: String, mn: float, mx: float, passo: float, sufixo: String, dica: String, linha: Node = null) -> void:
	var l: Node = linha if linha else UI.linha(self, rotulo)
	var s := UI.numero(l, mn, mx, passo, mn, sufixo, 80 if linha else UI.NUMERO)
	s.tooltip_text = dica
	s.value_changed.connect(func(x): _mudar(_campo(chave, x), chave))
	_num[chave] = s


func _deslizante(chave: String, rotulo: String, mn: float, mx: float, passo: float) -> void:
	var l := UI.linha(_ajustes, rotulo)
	var h := HSlider.new()
	h.min_value = mn
	h.max_value = mx
	h.step = passo
	h.focus_mode = Control.FOCUS_NONE
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.value_changed.connect(func(x): _mudar({chave: x}, chave))
	l.add_child(h)
	var padrao := float(EdicaoMateriais.CAMPOS[chave])
	UI.botao("↺", l, "Padrão").pressed.connect(func(): _mudar({chave: padrao}))
	_desl[chave] = h


## {campo: valor} para a chave; "repeticao:1" mexe só no 2º número da lista.
func _campo(chave: String, x: float) -> Dictionary:
	if not ":" in chave:
		return {chave: x}
	var k := chave.get_slice(":", 0)
	var lista: Array = (_atual().get(k) as Array).duplicate()
	lista[int(chave.get_slice(":", 1))] = x
	return {k: lista}


func _valor(chave: String) -> float:
	return float(_atual().get(chave, 0.0))


func _atual() -> Dictionary:
	return EdicaoMateriais.com_padrao(EdicaoMateriais.de(editor.dados, _escolhido()))


func _escolhido() -> String:
	return _f().material_escolhido if _f() else ""


func _mudar(campos: Dictionary, junta := "") -> void:
	if mudando() or _f() == null:
		return
	var nome := _escolhido()
	editor.aplicar(EdicaoMateriais.mudar(editor.dados, nome, campos, "mat:%s:%s" % [nome, junta] if junta != "" else ""))


func _novo(copia: bool) -> void:
	var r := EdicaoMateriais.duplicar(editor.dados, _escolhido()) if copia else EdicaoMateriais.criar(editor.dados, "material")
	if editor.aplicar(r):
		_f().escolher_material(String(r.material))


func _apagar_escolhido() -> void:
	var nome := _escolhido()
	if editor.aplicar(EdicaoMateriais.apagar(editor.dados, nome)):
		var resto := EdicaoMateriais.lista(editor.dados)
		_f().escolher_material(String(resto[0]) if not resto.is_empty() else "")


func _renomear(novo: String) -> void:
	_nome.release_focus()
	var r := EdicaoMateriais.renomear(editor.dados, _escolhido(), novo)
	if editor.aplicar(r):
		_f().escolher_material(novo.strip_edges())


func _restaurar() -> void:
	var campos := {}
	for k in EdicaoMateriais.CAMPOS:
		if not k in ["textura", "metros_por_repeticao", "tinta"]:
			campos[k] = EdicaoMateriais.CAMPOS[k]
	_mudar(campos)


func atualizar() -> void:
	if not serve():
		return
	var dados := editor.dados
	var nomes := EdicaoMateriais.lista(dados)
	var esc := _escolhido()
	if not esc in nomes and not nomes.is_empty():
		_f().material_escolhido = String(nomes[0])
		esc = _f().material_escolhido
	var m := EdicaoMateriais.com_padrao(EdicaoMateriais.de(dados, esc))
	var visto := "%d:%s" % [_versao, esc]
	if visto != _visto:  # o painel se atualiza a cada passo do mouse: o resto só quando a receita muda
		_visto = visto
		_atualizar_lista(dados, nomes, esc)
	_atualizar_campos(m)
	var alvo: Dictionary = _f().alvo_escolhido
	var pode := not alvo.is_empty() and String(alvo.get("material", "")) == esc
	_so_peca.disabled = not pode
	_so_casa.disabled = not pode


func _atualizar_lista(dados: Dictionary, nomes: Array, esc: String) -> void:
	var chave := JSON.stringify([nomes, nomes.map(func(n): var d := EdicaoMateriais.de(dados, n); return [d.get("textura", ""), d.get("tinta", "")])])
	if chave != _chave_lista:
		_chave_lista = chave
		_lista.clear()
		_nomes = nomes
		for n in nomes:
			var d := EdicaoMateriais.de(dados, n)
			_lista.add_item(String(n), BibliotecaTexturas.miniatura(String(d.get("textura", "")), Color.from_string(String(d.get("tinta", "#ffffff")), Color.WHITE)))
	var i := _nomes.find(esc)
	if i >= 0:
		_lista.select(i)
	if not _nome.has_focus():
		_nome.text = esc
	var n_usos := EdicaoMateriais.usos(dados, esc).size()
	_apagar.disabled = n_usos > 0 or EdicaoMateriais.em_uso(dados, esc)
	if not _apagar.disabled:
		_usos.text = "Sem uso"
	elif n_usos > 1:
		_usos.text = "Usado em %d lugares: mudar aqui muda todos" % n_usos
	else:
		_usos.text = "Usado em 1 lugar"


func _atualizar_campos(m: Dictionary) -> void:
	# textura
	if _texturas.is_empty() or _textura.item_count != _texturas.size():
		_textura.clear()
		_texturas = [""]
		_textura.add_item(SEM_TEXTURA)
		for t in BibliotecaTexturas.lista():
			_texturas.append(t.base)
			_textura.add_icon_item(BibliotecaTexturas.miniatura(t.base), "%s · %s" % [t.nome, t.pasta])
	var base := String(m.textura)
	if not base in _texturas:  # textura de fora da biblioteca (caminho antigo): entra na lista
		_texturas.append(base)
		_textura.add_item(base.get_file())
	_textura.select(_texturas.find(base))
	for k in _num:
		var s: SpinBox = _num[k]
		if s.get_line_edit().has_focus():
			continue
		var v = m.get(k.get_slice(":", 0)) if ":" in k else m.get(k)
		s.set_value_no_signal(float(v[int(k.get_slice(":", 1))]) if typeof(v) == TYPE_ARRAY else float(v))
	for k in _desl:
		(_desl[k] as HSlider).set_value_no_signal(float(m[k]))
	_tinta.color = Color.from_string(String(m.tinta), Color.WHITE)
	var c2 := String(m.cor2)
	_com_cor2.set_pressed_no_signal(c2 != "")
	_cor2.disabled = c2 == ""
	if c2 != "":
		_cor2.color = Color.from_string(c2, Color.GRAY)
	var vidro := bool(m.get("vidro", false))
	for c: Control in [_textura, _ajustes, _cor2, _com_cor2]:
		c.modulate.a = 0.4 if vidro else 1.0
