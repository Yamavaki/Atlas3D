class_name SecaoCaverna
extends SecaoPainel
## Modo Caverna: a ação (salão, túnel, chão, teto, boca) e as medidas de cada uma.
## Sem regra: só muda os campos da FerramentaCaverna (as contas são do EdicaoCavernas, no núcleo).

const ACOES := [["Salão", "salao"], ["Túnel", "tunel"], ["Chão", "chao"], ["Teto", "teto"], ["Boca", "boca"]]

var _botoes := {}  ## ação -> Button
var _num := {}  ## campo da ferramenta -> SpinBox
var _linhas := {}  ## campo -> a linha (aparece só nas ações que usam)
var _resumo: Label

const USO := {"raio": ["salao", "chao"], "irregular": ["salao", "tunel"], "largura": ["tunel"], "forca": ["chao"], "teto_m": ["teto"], "boca_m": ["boca"]}


func titulo() -> String:
	return "Caverna"


func serve() -> bool:
	return editor.modo == "caverna" and _f() != null


func _f() -> FerramentaCaverna:
	return painel.caverna


func montar() -> void:
	var fila := UI.fileira(self)
	for par in ACOES:
		var b := UI.botao(String(par[0]), fila, "")
		b.toggle_mode = true
		b.pressed.connect(func(): if _f(): _f().escolher(String(par[1])); painel.atualizar())
		_botoes[String(par[1])] = b
	_campo("raio", "Tamanho", 0.5, 30.0, 0.5, " m", "Raio do pincel ([ e ] no mapa)")
	_campo("irregular", "Irregular", 0.0, 1.0, 0.05, "", "0 = liso, 1 = bem torto")
	_campo("largura", "Largura", 1.0, 12.0, 0.1, " m", "Largura do túnel")
	_campo("forca", "Força", 0.05, 2.0, 0.05, " m", "Quanto o chão sobe ou desce por toque")
	_campo("teto_m", "Teto", 1.5, 30.0, 0.1, " m", "Altura do teto acima do chão (clique no salão)")
	_campo("boca_m", "Boca", 1.0, 6.0, 0.1, " m", "Largura da entrada")
	_resumo = Label.new()
	_resumo.add_theme_font_size_override("font_size", UI.FONTE_PEQUENA)
	_resumo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_resumo)


func _campo(campo: String, rotulo: String, mn: float, mx: float, passo: float, sufixo: String, dica: String) -> void:
	var l := UI.linha(self, rotulo)
	var s := UI.numero(l, mn, mx, passo, 1.0, sufixo)
	s.tooltip_text = dica
	s.value_changed.connect(func(v): if not mudando() and _f(): _f().set(campo, v); _f()._refazer_previa())
	_num[campo] = s
	_linhas[campo] = l


func atualizar() -> void:
	var f := _f()
	if f == null or not serve():
		return
	for a in _botoes:
		(_botoes[a] as Button).set_pressed_no_signal(a == f.acao)
	for campo in _num:
		(_linhas[campo] as Control).visible = f.acao in USO[campo]
		var s: SpinBox = _num[campo]
		if not s.get_line_edit().has_focus():
			s.set_value_no_signal(float(f.get(campo)))
	var n := 0
	for c in editor.dados.get("construcoes", []):
		if EdicaoCavernas.e_caverna(c):
			n += 1
	_resumo.text = "%d caverna(s) no mapa · %s" % [n, f.dica()]
