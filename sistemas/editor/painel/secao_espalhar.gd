class_name SecaoEspalhar
extends SecaoPainel
## Modo Espalhar: os assets do pincel (escolhidos no navegador de baixo) com peso, e o jeito do pincel:
## tamanho, densidade, distância entre itens, escala, giro, onde não pôr e a borracha.
## Sem regra: só muda os campos da FerramentaEspalhar (as contas são do Espalhar, no núcleo).

var _assets: VBoxContainer
var _vazio: Label
var _num := {}  ## campo da ferramenta -> SpinBox
var _marcas := {}  ## campo da ferramenta -> CheckBox
var _total: Label
var _chave_assets := ""
var _pesos := {}  ## id -> SpinBox


func titulo() -> String:
	return "Espalhar"


func serve() -> bool:
	return editor.modo == "espalhar" and _f() != null


func _f() -> FerramentaEspalhar:
	return painel.espalhar


func montar() -> void:
	UI.titulo(self, "Assets do pincel")
	_vazio = Label.new()
	_vazio.text = "Clique nos assets do navegador de baixo"
	_vazio.add_theme_font_size_override("font_size", UI.FONTE_PEQUENA)
	add_child(_vazio)
	_assets = VBoxContainer.new()
	add_child(_assets)
	UI.titulo(self, "Pincel")
	_campo("raio", "Tamanho", 0.5, 30.0, 0.5, " m", "Raio do pincel ([ e ] no mapa)")
	_campo("densidade", "Densidade", 0.05, 20.0, 0.05, " /m²", "Quantos itens por metro quadrado (passar de novo não amontoa)")
	_campo("distancia", "Distância", 0.05, 5.0, 0.05, " m", "Distância mínima entre dois itens")
	_campo("escala_min", "Escala mín.", 0.25, 2.8, 0.05, "×", "Menor tamanho sorteado")
	_campo("escala_max", "Escala máx.", 0.25, 2.8, 0.05, "×", "Maior tamanho sorteado")
	_marca("giro", "Giro aleatório", "Cada item virado para um lado")
	_marca("fora_de_casa", "Não pôr dentro de casa", "Pula a pegada das construções")
	_marca("fora_da_agua", "Não pôr na água", "Pula lagos e rios")
	UI.titulo(self, "Borracha")
	_marca("borracha", "Apagar (sem Ctrl)", "O pincel tira em vez de pôr (Ctrl+arrastar também tira)")
	_marca("so_escolhidos", "Só os assets do pincel", "A borracha não mexe nos outros")
	_total = Label.new()
	_total.add_theme_font_size_override("font_size", UI.FONTE_PEQUENA)
	add_child(_total)


func _campo(campo: String, rotulo: String, mn: float, mx: float, passo: float, sufixo: String, dica: String) -> void:
	var l := UI.linha(self, rotulo)
	var s := UI.numero(l, mn, mx, passo, 1.0, sufixo)
	s.tooltip_text = dica
	s.value_changed.connect(func(v): if not mudando() and _f(): _f().set(campo, v); _f()._refazer_previa())
	_num[campo] = s


func _marca(campo: String, texto: String, dica: String) -> void:
	var c := UI.marca(self, texto, dica)
	c.toggled.connect(func(x): if not mudando() and _f(): _f().set(campo, x); _f()._refazer_previa())
	_marcas[campo] = c


func atualizar() -> void:
	var f := _f()
	if f == null or not serve():
		return
	for campo in _num:
		var s: SpinBox = _num[campo]
		if not s.get_line_edit().has_focus():
			s.set_value_no_signal(float(f.get(campo)))
	for campo in _marcas:
		(_marcas[campo] as CheckBox).set_pressed_no_signal(bool(f.get(campo)))
	_vazio.visible = f.assets.is_empty()
	var chave := ",".join(f.assets.map(func(a): return String(a.id)))
	if chave != _chave_assets:
		_chave_assets = chave
		_refazer_assets(f)
	for a in f.assets:
		var sp: SpinBox = _pesos.get(String(a.id))
		if sp and not sp.get_line_edit().has_focus():
			sp.set_value_no_signal(float(a.peso))
	_total.text = "%d itens espalhados no mapa" % Espalhar.contar(editor.dados)


func _refazer_assets(f: FerramentaEspalhar) -> void:
	for c in _assets.get_children():
		c.queue_free()
	_pesos.clear()
	for a in f.assets:
		var id := String(a.id)
		var l := UI.linha(_assets, String(Catalogo.padrao().de(id).nome))
		var s := UI.numero(l, 0.0, 100.0, 0.5, float(a.peso), "")
		s.tooltip_text = "Peso: quanto deste asset sai no sorteio perto dos outros"
		_pesos[id] = s
		s.value_changed.connect(func(v): if not mudando() and _f(): _f().mudar_peso(id, v))
		UI.botao("✕", l, "Tira do pincel").pressed.connect(func(): if _f(): _f().alternar_asset(id); painel.atualizar())
