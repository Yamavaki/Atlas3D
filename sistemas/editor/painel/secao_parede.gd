class_name SecaoParede
extends SecaoPainel
## Paredes e salas (modos Parede, Sala, Mover, Apagar): espessura, sala nova/somar/tirar, curva, tipo
## (perfil), acabamentos, canto (arredondar, chanfrar, tirar) e encaixe na grade.

const SUBDIVS := [["casa inteira", 1], ["meia casa", 2], ["quarto de casa", 4]]
const PERFIS := [["Parede", "cheia"], ["Meia parede", "meia"], ["Guarda-corpo (baixa)", "guarda_corpo"],
	["Ameia (muralha)", "ameia"], ["Balaustrada", "balaustrada"]]
const ACABAMENTOS := [["Cornija", "cornija"], ["Embasamento", "embasamento"], ["Rodapé", "rodape"], ["Friso", "friso"]]
const OPERACOES_SALA := [["Nova", "nova"], ["Somar (+)", "somar"], ["Tirar (−)", "tirar"]]

var ferramenta: FerramentaParedes
var _linhas: Array[Control] = []  ## só nos modos da ferramenta de paredes
var _espessura: SpinBox
var _linha_juntar: Control  ## modo Sala: nova, somar ou tirar
var _juntar: OptionButton
var _redonda_canto: OptionButton
var _curva_botao: CheckBox
var _curva: SpinBox
var _perfil: OptionButton
var _acabamentos := {}  ## tipo -> CheckBox
var _linha_canto: Control  ## aparece com um canto escolhido no Mover
var _botoes_canto: Array[Control] = []  ## Arredondar, Chanfrar e o tamanho (só com um nó escolhido)
var _tirar_canto: Button  ## só com uma parede de canto escolhida
var _encaixe: CheckBox


func titulo() -> String:
	return "Parede"


func serve() -> bool:
	return editor.modo in ferramenta.modos()


func montar() -> void:
	ferramenta = painel.ferramenta
	var le := UI.linha(self, "Espessura")
	_espessura = UI.numero(le, 0.05, 1.5, 0.05, ferramenta.espessura_m, " m")
	_espessura.value_changed.connect(func(x): if not mudando(): ferramenta.mudar_espessura(x))

	_linha_juntar = UI.linha(self, "Sala")
	_juntar = UI.escolha(_linha_juntar, OPERACOES_SALA, "Somar: a sala nova vira um cômodo só com o que ela tocar (sem parede no meio). Tirar: corta a forma dos cômodos que ela tocar. Teclas + e −.")
	_juntar.item_selected.connect(func(i): if not mudando(): ferramenta.operacao_sala = OPERACOES_SALA[i][1])
	_redonda_canto = UI.escolha(_linha_juntar, [["Redonda: centro", false], ["Redonda: canto a canto", true]],
		"Sala redonda (M): aperta no centro e solta no raio, ou aperta num canto e solta no oposto (o círculo cabe no quadrado)")
	_redonda_canto.item_selected.connect(func(i): if not mudando(): ferramenta.redonda_pelo_canto = i == 1)

	var lcv := UI.linha(self, "Curva")
	_curva_botao = UI.marca(lcv, "curva (M)", "Parede: desenha parede curva. Sala: sala redonda. Mover: a alça do meio curva a parede escolhida.")
	_curva_botao.toggled.connect(func(x): if not mudando() and x != ferramenta.curva: ferramenta.alternar_curva())
	_curva = UI.numero(lcv, -50.0, 50.0, 0.05, 0.0, " m")
	_curva.tooltip_text = "Flecha da parede escolhida: do meio da corda até o meio da parede (0 = reta; o sinal troca o lado)"
	_curva.value_changed.connect(func(x): if not mudando(): ferramenta.mudar_curva(x))

	var lt := UI.linha(self, "Tipo")
	_perfil = UI.escolha(lt, PERFIS, "Meia parede, guarda-corpo e balaustrada barram o movimento, não a visão. Ameia: muralha com dentes em cima.")
	_perfil.item_selected.connect(func(i): if not mudando(): ferramenta.mudar_perfil(PERFIS[i][1]))

	var lac := UI.linha(self, "Acabam.")
	var grade_ac := GridContainer.new()
	grade_ac.columns = 2
	lac.add_child(grade_ac)
	for par in ACABAMENTOS:
		var tipo: String = par[1]
		var cb := UI.marca(grade_ac, par[0], "Cornija e embasamento: lado de fora. Rodapé: lado de dentro. Friso: faixa no meio.")
		cb.toggled.connect(func(x): if not mudando(): ferramenta.alternar_acabamento(tipo, x))
		_acabamentos[tipo] = cb

	_linha_canto = UI.linha(self, "Canto")
	var arred := UI.botao("Arredondar", _linha_canto, "Troca o canto escolhido por uma curva que encosta nas duas paredes (\"Tirar canto\" desfaz depois: clique na parede do canto)")
	arred.pressed.connect(func(): ferramenta.fazer_canto("arco"))
	var chanf := UI.botao("Chanfrar", _linha_canto, "Troca o canto escolhido por uma parede reta na diagonal (\"Tirar canto\" desfaz depois: clique na parede do canto)")
	chanf.pressed.connect(func(): ferramenta.fazer_canto("chanfro"))
	var tam_canto := UI.numero(_linha_canto, 0.2, 20.0, 0.1, ferramenta.canto_m, " m")
	tam_canto.tooltip_text = "Quanto cortar de cada parede a partir do canto"
	tam_canto.value_changed.connect(func(x): ferramenta.canto_m = x)
	_botoes_canto.assign([arred, chanf, tam_canto])
	_tirar_canto = UI.botao("Tirar canto", _linha_canto, "Apaga a parede do arredondado ou chanfro e estica as vizinhas até o canto de novo")
	_tirar_canto.pressed.connect(func(): ferramenta.tirar_canto())

	var lc := UI.fileira(self)
	_encaixe = UI.marca(lc, "Encaixar na grade", "Pontas e cantos caem na grade (Alt solta enquanto segura)")
	_encaixe.button_pressed = ferramenta.na_grade
	_encaixe.toggled.connect(func(x): ferramenta.na_grade = x)
	var subdiv := UI.escolha(lc, SUBDIVS)
	subdiv.item_selected.connect(func(i): ferramenta.subdiv = SUBDIVS[i][1])
	_linhas.assign([le, lcv, lt, lac, lc])


func atualizar() -> void:
	var de_parede: bool = editor.modo in ferramenta.modos()
	for c in _linhas:
		c.visible = de_parede
	var tem_no: bool = ferramenta.canto_escolhido != ""
	var tem_canto: bool = de_parede and not tem_no and ferramenta.pode_tirar_canto()
	_linha_canto.visible = de_parede and (tem_no or tem_canto)
	for c in _botoes_canto:
		c.visible = tem_no
	_tirar_canto.visible = tem_canto
	_linha_juntar.visible = editor.modo == "sala"
	UI.escolher(_juntar, OPERACOES_SALA, ferramenta.operacao_sala)
	_redonda_canto.select(1 if ferramenta.redonda_pelo_canto else 0)
	_curva_botao.set_pressed_no_signal(ferramenta.curva)
	var cv_sel := ferramenta.curva_selecionada()
	_curva.visible = not is_nan(cv_sel)
	if not is_nan(cv_sel):
		_curva.set_value_no_signal(cv_sel)
	var esp_sel := ferramenta.espessura_selecionada()
	_espessura.set_value_no_signal(esp_sel if esp_sel >= 0.0 else ferramenta.espessura_m)
	var perf := ferramenta.perfil_selecionado()
	UI.escolher(_perfil, PERFIS, perf if perf != "" else ferramenta.perfil)
	var ac_sel: Variant = ferramenta.acabamentos_selecionados()
	var ac_lista: Array = ferramenta.acabamentos if ac_sel == null else ac_sel
	for tipo in _acabamentos:
		(_acabamentos[tipo] as CheckBox).set_pressed_no_signal(ac_lista.has(tipo))
