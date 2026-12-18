class_name SecaoPecas
extends SecaoPainel
## Peças do andar: pilar (forma, tamanho), escada (tipo, largura) e porta/janela/vão (modelo, folhas,
## largura, altura, peitoril). Cada linha aparece só no modo dela; vale para a escolhida ou para a próxima.

const FORMAS := [["Quadrado", "quadrado"], ["Redondo", "redondo"]]
const ESCADAS := [["Em linha (reta, L, U)", "linha"], ["Caracol", "caracol"], ["De mão", "mao"]]

var aberturas: FerramentaAberturas
var ferr_andar: FerramentaAndar
var _linha_pilar: Control
var _forma: OptionButton
var _tam: SpinBox
var _linha_escada: Control
var _linhas_abertura: Array[Control] = []
var _modelo: OptionButton
var _modelo_tipo := ""
var _folhas: OptionButton
var _largura: SpinBox
var _altura: SpinBox
var _peitoril: SpinBox
var _linha_token: Control
var _visao: SpinBox


func montar() -> void:
	aberturas = painel.aberturas
	ferr_andar = painel.ferr_andar
	_linha_pilar = UI.linha(self, "Pilar")
	_forma = UI.escolha(_linha_pilar, FORMAS)
	_forma.item_selected.connect(func(i): _mudar_pilar({"forma": FORMAS[i][1]}))
	_tam = UI.numero(_linha_pilar, 0.1, 3.0, 0.05, 0.4, " m")
	_tam.value_changed.connect(func(x): _mudar_pilar({"tam_m": snappedf(x, 0.001)}))

	_linha_escada = UI.linha(self, "Escada")
	var tipo_escada := UI.escolha(_linha_escada, ESCADAS)
	tipo_escada.item_selected.connect(func(i): if ferr_andar: ferr_andar.tipo_escada = ESCADAS[i][1]; ferr_andar.cancelar(); painel.atualizar())
	var larg_escada := UI.numero(_linha_escada, 0.4, 4.0, 0.05, 1.0, " m")
	larg_escada.tooltip_text = "Largura (caracol: raio quando só se clica no centro)"
	larg_escada.value_changed.connect(func(x): if ferr_andar: ferr_andar.largura_escada = x)

	var lm := UI.linha(self, "Modelo")
	_modelo = UI.escolha(lm, [])
	_modelo.custom_minimum_size.x = 170
	_modelo.item_selected.connect(func(i): if not mudando(): aberturas.escolher_modelo(i); painel.atualizar())
	_folhas = UI.escolha(lm, [["1 folha", 1], ["2 folhas", 2]])
	_folhas.item_selected.connect(func(i): _medidas({"folhas": i + 1}))
	var la := UI.linha(self, "Largura")
	_largura = UI.numero(la, 0.4, 8.0, 0.05, 1.0, " m")
	_largura.value_changed.connect(func(x): _medidas({"largura_m": x}))
	var l_alt := Label.new()
	l_alt.text = "Altura"
	la.add_child(l_alt)
	_altura = UI.numero(la, 0.3, 6.0, 0.05, 2.1, " m")
	_altura.value_changed.connect(func(x): _medidas({"altura_m": x}))
	var lp := UI.linha(self, "Peitoril")
	_peitoril = UI.numero(lp, 0.0, 5.0, 0.05, 0.0, " m")
	_peitoril.value_changed.connect(func(x): _medidas({"peitoril_m": x}))
	_linhas_abertura.assign([lm, la, lp])

	# Jogar com um token escolhido: até onde ele enxerga
	_linha_token = UI.linha(self, "Visão")
	_visao = UI.numero(_linha_token, 1.0, 500.0, 1.0, CamadaVisao.VISAO_PADRAO_M, " m")
	_visao.tooltip_text = "Até onde o token escolhido enxerga (metros)"
	_visao.value_changed.connect(func(x): if not mudando() and _jogo(): _jogo().mudar_visao(x))


func atualizar() -> void:
	var de_pilar := ferr_andar != null and editor.modo == "pilar"
	_linha_pilar.visible = de_pilar
	if de_pilar:
		var pil := ferr_andar.pilar_selecionado()
		UI.escolher(_forma, FORMAS, String(pil.get("forma", ferr_andar.forma)))
		_tam.set_value_no_signal(float(pil.get("tam_m", ferr_andar.tam_m)))
	_linha_escada.visible = ferr_andar != null and editor.modo == "escada"
	var de_abertura: bool = aberturas != null and editor.modo in aberturas.modos()
	for c in _linhas_abertura:
		c.visible = de_abertura
	if de_abertura:
		_mostrar_medidas()
	var v := _jogo().visao_do_escolhido() if _jogo() else NAN
	_linha_token.visible = not is_nan(v)
	if not is_nan(v):
		_visao.set_value_no_signal(v)


func _jogo() -> FerramentaJogo:
	return editor.ferramenta_ativa() as FerramentaJogo if editor.modo == "jogar" else null


func _mudar_pilar(campos: Dictionary) -> void:
	if not mudando() and ferr_andar:
		ferr_andar.mudar_pilar(campos)


func _medidas(campos: Dictionary) -> void:
	if not mudando():
		aberturas.mudar_medidas(campos)
		painel.atualizar()


func _mostrar_medidas() -> void:
	var m := aberturas.medidas()
	var tipo := String(m.get("tipo", ""))
	var lista: Array = EdicaoParedes.MODELOS.get(tipo, [])
	if tipo != _modelo_tipo:
		_modelo.clear()
		for par in lista:
			_modelo.add_item(par[0])
		_modelo.add_item("Personalizada")
		_modelo_tipo = tipo
	var achou := lista.size()  # "Personalizada"
	for i in lista.size():
		var igual := true
		for k in lista[i][1]:
			if not is_equal_approx(float(lista[i][1][k]), float(m.get(k, -1))):
				igual = false
		if igual:
			achou = i
			break
	_modelo.select(achou)
	_largura.set_value_no_signal(float(m.get("largura_m", 1.0)))
	_altura.set_value_no_signal(float(m.get("altura_m", 2.1)))
	_peitoril.set_value_no_signal(float(m.get("peitoril_m", 0.0)))
	_folhas.select(clampi(int(m.get("folhas", 1)), 1, 2) - 1)
	_folhas.visible = tipo != "vao"
