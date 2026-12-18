class_name SecaoTelhado
extends SecaoPainel
## Telhado da casa (automático, todas, tirar, ver tudo) e a ala escolhida no modo Telhado (Y): tipo,
## perfil, inclinação, beiral, base, altura máxima, detalhes e material.

const TIPOS := [["Quatro águas", "quatro"], ["Duas águas", "duas"], ["Meia-água", "meia"], ["Plano (laje)", "plano"],
	["Cone (torre)", "cone"], ["Cúpula", "cupula"], ["Mansarda", "mansarda"], ["Abóbada", "abobada"]]
const MATERIAIS := [["Telha", "telhado"], ["Vidro", "vidro"]]
const PERFIS := [["Reto", "reta"], ["Mansarda", "mansarda"], ["Arco", "arco"], ["Sino", "sino"]]

var ferr_telhado: FerramentaTelhado
var _ver_tudo: CheckBox
var _linhas_ala: Array[Control] = []
var _tipo_ala: OptionButton
var _perfil_ala: OptionButton
var _incl_ala: SpinBox
var _beiral_ala: SpinBox
var _base_ala: SpinBox
var _hmax_ala: SpinBox
var _mat_ala: OptionButton


func titulo() -> String:
	return "Telhado"


func serve() -> bool:
	return editor.espaco() == "construir"


func montar() -> void:
	ferr_telhado = painel.ferr_telhado
	var ltel := UI.fileira(self)
	UI.botao("Automático", ltel, "Telhado pela planta da casa ativa (L, T, U, pátio, torre redonda; troca o dela; Ctrl+Z desfaz)").pressed.connect(func(): editor.telhado_automatico())
	UI.botao("Todas", ltel, "Telhado automático em todas as casas de uma vez (troca o que houver)").pressed.connect(func(): editor.telhado_em_todas())
	UI.botao("Tirar", ltel, "Tira o telhado desta casa (Ctrl+Z desfaz)").pressed.connect(func(): editor.tirar_telhado())
	_ver_tudo = UI.marca(ltel, "Ver tudo (U)", "Mostra as casas inteiras, com todos os andares e o telhado")
	_ver_tudo.toggled.connect(func(x): if not mudando(): editor.ver_tudo = x)

	var la1 := UI.linha(self, "Ala")
	_tipo_ala = UI.escolha(la1, TIPOS)
	_tipo_ala.item_selected.connect(func(i): _mudar({"tipo": TIPOS[i][1], "oitoes": null}))
	_perfil_ala = UI.escolha(la1, PERFIS, "Perfil da água: reto, quebrado (mansarda), arco ou sino (torre)")
	_perfil_ala.item_selected.connect(func(i): _mudar({"perfil": PERFIS[i][1]}))
	var la2 := UI.linha(self, "Inclinação")
	_incl_ala = UI.numero(la2, 5.0, 85.0, 1.0, 35.0, "°")
	_incl_ala.value_changed.connect(func(x): _mudar({"inclinacao_graus": x}))
	_beiral_ala = UI.numero(la2, 0.0, 2.0, 0.05, 0.4, " m")
	_beiral_ala.tooltip_text = "Beiral: quanto o telhado passa da parede"
	_beiral_ala.value_changed.connect(func(x): _mudar({"beiral_m": snappedf(x, 0.001)}))
	var la3 := UI.linha(self, "Base")
	_base_ala = UI.numero(la3, -5.0, 60.0, 0.1, 3.0, " m")
	_base_ala.tooltip_text = "Altura onde a ala se apoia (topo das paredes), a partir do chão da casa"
	_base_ala.value_changed.connect(func(x): _mudar({"base_m": snappedf(x, 0.001)}))
	_hmax_ala = UI.numero(la3, 0.0, 30.0, 0.1, 0.0, " m")
	_hmax_ala.tooltip_text = "Altura máxima acima da base (0 = sem limite; corta a ponta: telhado de topo reto)"
	_hmax_ala.value_changed.connect(func(x): _mudar({"altura_max_m": _limite(x)}))
	var la4 := UI.fileira(self)
	UI.botao("+ Água-furtada", la4, "Depois clique num lado (água) desta ala").pressed.connect(func(): _armar("agua_furtada"))
	UI.botao("+ Lanternim", la4, "Telhadinho mais alto ao longo da cumeeira, com faixa de vidro embaixo").pressed.connect(func(): if ferr_telhado: ferr_telhado.lanternim())
	UI.botao("+ Chaminé", la4, "Depois clique no telhado onde ela vai (Delete com o mouse em cima tira)").pressed.connect(func(): _armar("chamine"))
	UI.botao("+ Furo", la4, "Abertura de 1 m no telhado (claraboia, telhado quebrado); depois clique onde vai (Delete com o mouse em cima tira)").pressed.connect(func(): _armar("furo"))
	_mat_ala = UI.escolha(la4, MATERIAIS)
	_mat_ala.item_selected.connect(func(i): _mudar({"material": MATERIAIS[i][1]}))
	_linhas_ala.assign([la1, la2, la3, la4])


func atualizar() -> void:
	_ver_tudo.set_pressed_no_signal(editor.ver_tudo)
	var ala: Dictionary = ferr_telhado.ala_selecionada() if ferr_telhado and editor.modo == "telhado" else {}
	for c in _linhas_ala:
		c.visible = not ala.is_empty()
	if ala.is_empty():
		return
	var tipo := String(ala.get("tipo", "quatro"))
	UI.escolher(_tipo_ala, TIPOS, tipo)
	UI.escolher(_perfil_ala, PERFIS, String(ala.get("perfil", "reta")))
	_incl_ala.set_value_no_signal(float(ala.get("inclinacao_graus", Telhado.INCLINACAO)))
	_beiral_ala.set_value_no_signal(float(ala.get("beiral_m", 0.0 if tipo in ["cupula", "plano"] else Telhado.BEIRAL)))
	_base_ala.set_value_no_signal(float(ala.get("base_m", 0.0)))
	_hmax_ala.set_value_no_signal(float(ala.get("altura_max_m", 0.0)))
	UI.escolher(_mat_ala, MATERIAIS, String(ala.get("material", "telhado")))


## Muda a ala escolhida (campo null = tira o campo).
func _mudar(campos: Dictionary) -> void:
	if not mudando() and ferr_telhado:
		ferr_telhado.mudar(campos)


## O próximo clique no telhado põe o detalhe.
func _armar(o_que: String) -> void:
	if ferr_telhado:
		ferr_telhado.armado = o_que
		editor.ferramenta_mudou.emit()


## 0 = sem limite (tira o campo).
static func _limite(x: float) -> Variant:
	if x > 0.0:
		return snappedf(x, 0.001)
	return null
