class_name SecaoToken
extends SecaoPainel
## Jogar: o token escolhido (nome, até onde enxerga) e de quem é a vista (mestre ou o token, seguir).

var _nome: Label
var _linha_visao: Control
var _visao: SpinBox
var _vista: Label
var _mestre: Button


func titulo() -> String:
	return "Token"


func serve() -> bool:
	return editor.modo == "jogar"


func montar() -> void:
	var ln := UI.linha(self, "Escolhido")
	_nome = Label.new()
	_nome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_nome.custom_minimum_size.x = 150
	_nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ln.add_child(_nome)
	_linha_visao = UI.linha(self, "Visão")
	_visao = UI.numero(_linha_visao, 1.0, 500.0, 1.0, CamadaVisao.VISAO_PADRAO_M, " m")
	_visao.tooltip_text = "Até onde o token escolhido enxerga (metros; entra no Desfazer e no arquivo)"
	_visao.value_changed.connect(func(x): if not mudando() and _jogo(): _jogo().mudar_visao(x))
	var lv := UI.linha(self, "Vista")
	_vista = Label.new()
	_vista.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vista.custom_minimum_size.x = 150
	_vista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.add_child(_vista)
	var lb := UI.fileira(self)
	_mestre = UI.botao("Vista do mestre", lb, "Volta a ver o mapa inteiro, sem névoa (Esc)")
	_mestre.pressed.connect(func(): editor.ver_como_token(""))


func atualizar() -> void:
	var j := _jogo()
	var v := j.visao_do_escolhido() if j else NAN
	_nome.text = _nome_token(j.escolhido) if j and j.escolhido != "" else "nenhum"
	_linha_visao.visible = not is_nan(v)
	if not is_nan(v):
		_visao.set_value_no_signal(v)
	if editor.ver_como == "":
		_vista.text = "mestre (tudo)"
	else:
		var segue := j != null and j.seguir_visao
		_vista.text = "como %s%s · F troca" % [_nome_token(editor.ver_como), " (segue)" if segue else ""]
	_mestre.disabled = editor.ver_como == ""


func _jogo() -> FerramentaJogo:
	return editor.ferramenta_ativa() as FerramentaJogo if editor.modo == "jogar" else null


func _nome_token(id: String) -> String:
	for t in editor.dados.get("tokens_iniciais", []):
		if String(t.get("id", "")) == id:
			return String(t.get("nome", id))
	return id
