extends CanvasLayer
## Painel do modo de construção: ferramentas, grade, espessura, desfazer, gravar.
## Entrada: cliques nos botões. Saída: chama o EditorCena e a FerramentaParedes. Não tem regra.
## Os botões de modo vêm de EditorCena.MODOS (construir em cima; aberturas e jogo embaixo).

@export var editor: EditorCena
@export var ferramenta: FerramentaParedes
@export var aberturas: FerramentaAberturas
@export var ferr_andar: FerramentaAndar
@export var ferr_telhado: FerramentaTelhado

const GRADES := [["1 m", 1.0], ["1,5 m", 1.5], ["2 m", 2.0], ["Outra", 0.0]]
const SUBDIVS := [["casa inteira", 1], ["meia casa", 2], ["quarto de casa", 4]]
const PERFIS := [["Parede", "cheia"], ["Meia parede", "meia"], ["Guarda-corpo (baixa)", "guarda_corpo"],
	["Ameia (muralha)", "ameia"], ["Balaustrada", "balaustrada"]]
const ACABAMENTOS := [["Cornija", "cornija"], ["Embasamento", "embasamento"], ["Rodapé", "rodape"], ["Friso", "friso"]]
const FORMAS := [["Quadrado", "quadrado"], ["Redondo", "redondo"]]
const TIPOS_TELHADO := [["Quatro águas", "quatro"], ["Duas águas", "duas"], ["Meia-água", "meia"], ["Plano (laje)", "plano"],
	["Cone (torre)", "cone"], ["Cúpula", "cupula"], ["Mansarda", "mansarda"], ["Abóbada", "abobada"]]
const MATERIAIS_TELHADO := [["Telha", "telhado"], ["Vidro", "vidro"]]
const PERFIS_TELHADO := [["Reto", "reta"], ["Mansarda", "mansarda"], ["Arco", "arco"], ["Sino", "sino"]]
const ESCADAS := [["Em linha (reta, L, U)", "linha"], ["Caracol", "caracol"], ["De mão", "mao"]]

var _botoes_modo := {}
var _grade: OptionButton
var _grade_outra: SpinBox
var _espessura: SpinBox
var _curva: SpinBox
var _curva_botao: CheckBox
var _encaixe: CheckBox
var _subdiv: OptionButton
var _desfazer: Button
var _refazer: Button
var _gravar: Button
var _status: Label
var _linhas_parede: Array[Control] = []
var _linhas_abertura: Array[Control] = []
var _modelo: OptionButton
var _modelo_tipo := ""
var _largura: SpinBox
var _altura: SpinBox
var _peitoril: SpinBox
var _folhas: OptionButton
var _ip: LineEdit
var _rede: Label
var _mudando := false
var _andar_rotulo: Label
var _descer: Button
var _subir: Button
var _apagar_andar: Button
var _ver_tudo: CheckBox
var _pe: SpinBox
var _perfil: OptionButton
var _acabamentos := {}  ## tipo -> CheckBox
var _casas: OptionButton
var _casa_nome: LineEdit
var _nova_casa: CheckBox
var _travar: CheckBox
var _juntar_casa: OptionButton
var _chave_casas := "-"
var _separar: Button
var _base: SpinBox
var _giro: SpinBox
var _assentar: Button
var _aplanar: Button
var _linha_canto: Control  ## aparece com um canto escolhido no Mover
var _botoes_canto: Array[Control] = []  ## Arredondar, Chanfrar e o tamanho (só com um nó escolhido)
var _tirar_canto: Button  ## só com uma parede de canto escolhida
var _linha_juntar: Control  ## modo Sala: nova, somar ou tirar
var _juntar: OptionButton
var _redonda_canto: OptionButton
const OPERACOES_SALA := [["Nova", "nova"], ["Somar (+)", "somar"], ["Tirar (−)", "tirar"]]
var _linhas_pilar: Array[Control] = []
var _forma: OptionButton
var _tam: SpinBox
var _linhas_escada: Array[Control] = []
var _tipo_escada: OptionButton
var _larg_escada: SpinBox
var _contagem := ""
var _linhas_ala: Array[Control] = []
var _tipo_ala: OptionButton
var _perfil_ala: OptionButton
var _incl_ala: SpinBox
var _beiral_ala: SpinBox
var _base_ala: SpinBox
var _hmax_ala: SpinBox
var _mat_ala: OptionButton


func _ready() -> void:
	var caixa := PanelContainer.new()
	caixa.anchor_top = 1.0
	caixa.anchor_bottom = 1.0
	caixa.offset_left = 12
	caixa.offset_bottom = -12
	caixa.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var fundo := StyleBoxFlat.new()
	fundo.bg_color = Color(0.08, 0.08, 0.1, 0.82)
	fundo.set_corner_radius_all(6)
	fundo.set_content_margin_all(10)
	caixa.add_theme_stylebox_override("panel", fundo)
	add_child(caixa)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	caixa.add_child(v)

	var titulo := Label.new()
	titulo.text = "Construção"
	titulo.add_theme_font_size_override("font_size", 18)
	v.add_child(titulo)

	var grupo := ButtonGroup.new()
	var fileira: HBoxContainer = null
	for i in EditorCena.MODOS.size():
		if i % 4 == 0:
			fileira = HBoxContainer.new()
			v.add_child(fileira)
		var par: Array = EditorCena.MODOS[i]
		var b := _botao(par[1], fileira)
		b.toggle_mode = true
		b.button_group = grupo
		b.custom_minimum_size.x = 92
		var m: String = par[0]
		b.pressed.connect(func(): editor.trocar_modo(m))
		_botoes_modo[m] = b

	# andares: trocar (PageUp/PageDown), criar em cima (copia as paredes de fora), apagar, pé-direito
	# casa ativa (cada casa é uma construção: desenhar solto no chão começa outra; clicar numa casa escolhe)
	var lcasa := _linha(v, "Casa")
	_casas = OptionButton.new()
	_casas.focus_mode = Control.FOCUS_NONE
	_casas.tooltip_text = "Casa que está sendo editada (contorno âmbar no mapa). Clicar numa casa fora de Parede e Sala também troca"
	_casas.item_selected.connect(func(i): if not _mudando: editor.ir_para_casa(String(_casas.get_item_metadata(i))))
	lcasa.add_child(_casas)
	_casa_nome = LineEdit.new()
	_casa_nome.custom_minimum_size.x = 90
	_casa_nome.placeholder_text = "nome"
	_casa_nome.tooltip_text = "Nome da casa (Enter grava)"
	_casa_nome.text_submitted.connect(func(t): editor.renomear_casa(t); _casa_nome.release_focus())
	lcasa.add_child(_casa_nome)
	var lcasas := _linha(v, "")
	_nova_casa = CheckBox.new()
	_nova_casa.text = "Nova casa"
	_nova_casa.focus_mode = Control.FOCUS_NONE
	_nova_casa.tooltip_text = "O próximo desenho começa uma casa nova, mesmo encostado em outra (casas geminadas)"
	_nova_casa.toggled.connect(func(x): if not _mudando: editor.nova_casa = x; if x: editor.travar_casa = false; _atualizar())
	lcasas.add_child(_nova_casa)
	_travar = CheckBox.new()
	_travar.text = "Travar"
	_travar.focus_mode = Control.FOCUS_NONE
	_travar.tooltip_text = "Tudo que desenhar vai para esta casa, sem adivinhar (muro, anexo, galpão colado)"
	_travar.toggled.connect(func(x): if not _mudando: editor.travar_casa = x; if x: editor.nova_casa = false; _atualizar())
	lcasas.add_child(_travar)
	_juntar_casa = OptionButton.new()
	_juntar_casa.focus_mode = Control.FOCUS_NONE
	_juntar_casa.tooltip_text = "Junta outra casa nesta (os andares na mesma altura viram um; Ctrl+Z desfaz)"
	_juntar_casa.item_selected.connect(func(i): if not _mudando and i > 0: editor.juntar_casa(String(_juntar_casa.get_item_metadata(i))); _atualizar())
	lcasas.add_child(_juntar_casa)
	_separar = _botao("Separar", lcasas)
	_separar.tooltip_text = "Mapa antigo com tudo junto: cada grupo de paredes ligadas vira uma casa própria (Ctrl+Z desfaz)"
	_separar.pressed.connect(func(): editor.separar_casas())
	# casa no terreno: altura da base, giro livre, assentar no chão, aplanar o chão embaixo
	var llugar := _linha(v, "Base")
	_base = _numero(llugar, -200.0, 500.0, 0.01, 0.0, " m")
	_base.tooltip_text = "Altura do chão da casa no mundo (onde o terreno desce, a fundação aparece sozinha)"
	_base.value_changed.connect(func(x): if not _mudando: editor.mudar_lugar_casa({"base_m": x}))
	_giro = _numero(llugar, -360.0, 360.0, 1.0, 0.0, "°")
	_giro.tooltip_text = "Giro da casa em volta do meio dela (casa torta fora da grade)"
	_giro.value_changed.connect(func(x): if not _mudando: editor.mudar_lugar_casa({"giro": x}))
	var lchao := _linha(v, "")
	_assentar = _botao("Assentar", lchao)
	_assentar.tooltip_text = "Põe o chão da casa no ponto mais alto do terreno embaixo dela"
	_assentar.pressed.connect(func(): editor.assentar_casa())
	_aplanar = _botao("Aplanar embaixo", lchao)
	_aplanar.tooltip_text = "Deixa o terreno plano embaixo da casa, com rampa em volta (Ctrl+Z desfaz)"
	_aplanar.pressed.connect(func(): editor.aplanar_embaixo_da_casa())
	var ln := _linha(v, "Andar")
	_andar_rotulo = Label.new()
	_andar_rotulo.custom_minimum_size.x = 58
	ln.add_child(_andar_rotulo)
	_descer = _botao("Descer", ln)
	_descer.tooltip_text = "Andar de baixo (PageDown)"
	_descer.pressed.connect(func(): editor.trocar_andar(-1))
	_subir = _botao("Subir", ln)
	_subir.tooltip_text = "Andar de cima (PageUp)"
	_subir.pressed.connect(func(): editor.trocar_andar(1))
	_apagar_andar = _botao("Apagar", ln)
	_apagar_andar.tooltip_text = "Apaga este andar (Ctrl+Z desfaz)"
	_apagar_andar.pressed.connect(func(): editor.apagar_andar())
	var lnovo := _linha(v, "Novo andar")
	var novo := _botao("+ Cópia", lnovo)
	novo.tooltip_text = "Andar novo em cima desta casa, com as paredes de fora do andar de baixo"
	novo.pressed.connect(func(): editor.novo_andar(true))
	var novo_vazio := _botao("+ Vazio", lnovo)
	novo_vazio.tooltip_text = "Andar novo em cima desta casa, sem paredes (desenhe o que quiser)"
	novo_vazio.pressed.connect(func(): editor.novo_andar(false))
	var lpe := _linha(v, "Pé-direito")
	_pe = _numero(lpe, 1.0, 12.0, 0.1, 3.0, " m")
	_pe.tooltip_text = "Altura do piso deste andar até o piso do de cima"
	_pe.value_changed.connect(func(x): if not _mudando: editor.mudar_pe_direito(x))
	_pe.get_line_edit().text_submitted.connect(func(_t): _pe.get_line_edit().release_focus())

	# telhado: automático pela planta, tirar, e ver a casa inteira (U)
	var ltel := _linha(v, "Telhado")
	var auto := _botao("Automático", ltel)
	auto.tooltip_text = "Telhado pela planta da casa ativa (L, T, U, pátio, torre redonda; troca o dela; Ctrl+Z desfaz)"
	auto.pressed.connect(func(): editor.telhado_automatico())
	var todas := _botao("Todas", ltel)
	todas.tooltip_text = "Telhado automático em todas as casas de uma vez (troca o que houver)"
	todas.pressed.connect(func(): editor.telhado_em_todas())
	var tirar := _botao("Tirar", ltel)
	tirar.tooltip_text = "Tira o telhado desta casa (Ctrl+Z desfaz)"
	tirar.pressed.connect(func(): editor.tirar_telhado())
	_ver_tudo = CheckBox.new()
	_ver_tudo.text = "Ver tudo (U)"
	_ver_tudo.focus_mode = Control.FOCUS_NONE
	_ver_tudo.tooltip_text = "Mostra as casas inteiras, com todos os andares e o telhado"
	_ver_tudo.toggled.connect(func(x): if not _mudando: editor.ver_tudo = x)
	ltel.add_child(_ver_tudo)

	# ala escolhida no modo Telhado (Y): tipo, perfil, inclinação, beiral, base e altura máxima
	var la1 := _linha(v, "Ala")
	_linhas_ala.append(la1)
	_tipo_ala = OptionButton.new()
	_tipo_ala.focus_mode = Control.FOCUS_NONE
	for par in TIPOS_TELHADO:
		_tipo_ala.add_item(par[0])
	_tipo_ala.item_selected.connect(func(i): if not _mudando and ferr_telhado: ferr_telhado.mudar({"tipo": TIPOS_TELHADO[i][1], "oitoes": null}))
	la1.add_child(_tipo_ala)
	_perfil_ala = OptionButton.new()
	_perfil_ala.focus_mode = Control.FOCUS_NONE
	_perfil_ala.tooltip_text = "Perfil da água: reto, quebrado (mansarda), arco ou sino (torre)"
	for par in PERFIS_TELHADO:
		_perfil_ala.add_item(par[0])
	_perfil_ala.item_selected.connect(func(i): if not _mudando and ferr_telhado: ferr_telhado.mudar({"perfil": PERFIS_TELHADO[i][1]}))
	la1.add_child(_perfil_ala)
	var la2 := _linha(v, "Inclinação")
	_linhas_ala.append(la2)
	_incl_ala = _numero(la2, 5.0, 85.0, 1.0, 35.0, "°")
	_incl_ala.value_changed.connect(func(x): if not _mudando and ferr_telhado: ferr_telhado.mudar({"inclinacao_graus": x}))
	_beiral_ala = _numero(la2, 0.0, 2.0, 0.05, 0.4, " m")
	_beiral_ala.tooltip_text = "Beiral: quanto o telhado passa da parede"
	_beiral_ala.value_changed.connect(func(x): if not _mudando and ferr_telhado: ferr_telhado.mudar({"beiral_m": snappedf(x, 0.001)}))
	var la3 := _linha(v, "Base")
	_linhas_ala.append(la3)
	_base_ala = _numero(la3, -5.0, 60.0, 0.1, 3.0, " m")
	_base_ala.tooltip_text = "Altura onde a ala se apoia (topo das paredes), a partir do chão da casa"
	_base_ala.value_changed.connect(func(x): if not _mudando and ferr_telhado: ferr_telhado.mudar({"base_m": snappedf(x, 0.001)}))
	_hmax_ala = _numero(la3, 0.0, 30.0, 0.1, 0.0, " m")
	_hmax_ala.tooltip_text = "Altura máxima acima da base (0 = sem limite; corta a ponta: telhado de topo reto)"
	_hmax_ala.value_changed.connect(_mudar_hmax)
	var la4 := _linha(v, "Detalhes")
	_linhas_ala.append(la4)
	var af := _botao("+ Água-furtada", la4)
	af.tooltip_text = "Depois clique num lado (água) desta ala"
	af.pressed.connect(func(): if ferr_telhado: ferr_telhado.armado = "agua_furtada"; editor.ferramenta_mudou.emit())
	var lnt := _botao("+ Lanternim", la4)
	lnt.tooltip_text = "Telhadinho mais alto ao longo da cumeeira, com faixa de vidro embaixo"
	lnt.pressed.connect(func(): if ferr_telhado: ferr_telhado.lanternim())
	var chb := _botao("+ Chaminé", la4)
	chb.tooltip_text = "Depois clique no telhado onde ela vai (Delete com o mouse em cima tira)"
	chb.pressed.connect(func(): if ferr_telhado: ferr_telhado.armado = "chamine"; editor.ferramenta_mudou.emit())
	var fub := _botao("+ Furo", la4)
	fub.tooltip_text = "Abertura de 1 m no telhado (claraboia, telhado quebrado); depois clique onde vai (Delete com o mouse em cima tira)"
	fub.pressed.connect(func(): if ferr_telhado: ferr_telhado.armado = "furo"; editor.ferramenta_mudou.emit())
	_mat_ala = OptionButton.new()
	_mat_ala.focus_mode = Control.FOCUS_NONE
	for par in MATERIAIS_TELHADO:
		_mat_ala.add_item(par[0])
	_mat_ala.item_selected.connect(func(i): if not _mudando and ferr_telhado: ferr_telhado.mudar({"material": MATERIAIS_TELHADO[i][1]}))
	la4.add_child(_mat_ala)
	for sb: SpinBox in [_incl_ala, _beiral_ala, _base_ala, _hmax_ala]:
		var campo := sb.get_line_edit()
		campo.text_submitted.connect(func(_t): campo.release_focus())

	var lg := _linha(v, "Grade")
	_grade = OptionButton.new()
	_grade.focus_mode = Control.FOCUS_NONE
	for g in GRADES:
		_grade.add_item(g[0])
	_grade.item_selected.connect(_ao_escolher_grade)
	lg.add_child(_grade)
	_grade_outra = _numero(lg, 0.25, 10.0, 0.05, 1.5, " m")
	_grade_outra.visible = false
	_grade_outra.value_changed.connect(func(x): if not _mudando: editor.mudar_grade(x))
	_grade_outra.get_line_edit().text_submitted.connect(func(_t): _grade_outra.get_line_edit().release_focus())

	var le := _linha(v, "Espessura")
	_linhas_parede.append(le)
	_espessura = _numero(le, 0.05, 1.5, 0.05, ferramenta.espessura_m, " m")
	_espessura.value_changed.connect(func(x): if not _mudando: ferramenta.mudar_espessura(x))
	_espessura.get_line_edit().text_submitted.connect(func(_t): _espessura.get_line_edit().release_focus())

	_linha_juntar = _linha(v, "Sala")
	_juntar = OptionButton.new()
	_juntar.focus_mode = Control.FOCUS_NONE
	for par in OPERACOES_SALA:
		_juntar.add_item(par[0])
	_juntar.tooltip_text = "Somar: a sala nova vira um cômodo só com o que ela tocar (sem parede no meio). Tirar: corta a forma dos cômodos que ela tocar. Teclas + e −."
	_juntar.item_selected.connect(func(i): if not _mudando: ferramenta.operacao_sala = OPERACOES_SALA[i][1])
	_linha_juntar.add_child(_juntar)
	_redonda_canto = OptionButton.new()
	_redonda_canto.focus_mode = Control.FOCUS_NONE
	_redonda_canto.add_item("Redonda: centro")
	_redonda_canto.add_item("Redonda: canto a canto")
	_redonda_canto.tooltip_text = "Sala redonda (M): aperta no centro e solta no raio, ou aperta num canto e solta no oposto (o círculo cabe no quadrado)"
	_redonda_canto.item_selected.connect(func(i): if not _mudando: ferramenta.redonda_pelo_canto = i == 1)
	_linha_juntar.add_child(_redonda_canto)

	var lcv := _linha(v, "Curva")
	_linhas_parede.append(lcv)
	_curva_botao = CheckBox.new()
	_curva_botao.text = "curva (M)"
	_curva_botao.focus_mode = Control.FOCUS_NONE
	_curva_botao.tooltip_text = "Parede: desenha parede curva. Sala: sala redonda. Mover: a alça do meio curva a parede escolhida."
	_curva_botao.toggled.connect(func(x): if not _mudando and x != ferramenta.curva: ferramenta.alternar_curva())
	lcv.add_child(_curva_botao)
	_curva = _numero(lcv, -50.0, 50.0, 0.05, 0.0, " m")
	_curva.tooltip_text = "Flecha da parede escolhida: do meio da corda até o meio da parede (0 = reta; o sinal troca o lado)"
	_curva.value_changed.connect(func(x): if not _mudando: ferramenta.mudar_curva(x))
	_curva.get_line_edit().text_submitted.connect(func(_t): _curva.get_line_edit().release_focus())

	var lt := _linha(v, "Tipo")
	_linhas_parede.append(lt)
	_perfil = OptionButton.new()
	_perfil.focus_mode = Control.FOCUS_NONE
	for par in PERFIS:
		_perfil.add_item(par[0])
	_perfil.tooltip_text = "Meia parede, guarda-corpo e balaustrada barram o movimento, não a visão. Ameia: muralha com dentes em cima."
	_perfil.item_selected.connect(func(i): if not _mudando: ferramenta.mudar_perfil(PERFIS[i][1]))
	lt.add_child(_perfil)

	var lac := _linha(v, "Acabam.")
	_linhas_parede.append(lac)
	var grade_ac := GridContainer.new()
	grade_ac.columns = 2
	lac.add_child(grade_ac)
	for par in ACABAMENTOS:
		var cb := CheckBox.new()
		cb.text = par[0]
		cb.focus_mode = Control.FOCUS_NONE
		var tipo: String = par[1]
		cb.tooltip_text = "Cornija e embasamento: lado de fora. Rodapé: lado de dentro. Friso: faixa no meio."
		cb.toggled.connect(func(x): if not _mudando: ferramenta.alternar_acabamento(tipo, x))
		grade_ac.add_child(cb)
		_acabamentos[tipo] = cb

	_linha_canto = _linha(v, "Canto")
	var arred := _botao("Arredondar", _linha_canto)
	arred.tooltip_text = "Troca o canto escolhido por uma curva que encosta nas duas paredes (\"Tirar canto\" desfaz depois: clique na parede do canto)"
	arred.pressed.connect(func(): ferramenta.fazer_canto("arco"))
	var chanf := _botao("Chanfrar", _linha_canto)
	chanf.tooltip_text = "Troca o canto escolhido por uma parede reta na diagonal (\"Tirar canto\" desfaz depois: clique na parede do canto)"
	chanf.pressed.connect(func(): ferramenta.fazer_canto("chanfro"))
	var tam_canto := _numero(_linha_canto, 0.2, 20.0, 0.1, ferramenta.canto_m, " m")
	tam_canto.tooltip_text = "Quanto cortar de cada parede a partir do canto"
	tam_canto.value_changed.connect(func(x): ferramenta.canto_m = x)
	tam_canto.get_line_edit().text_submitted.connect(func(_t): tam_canto.get_line_edit().release_focus())
	_botoes_canto.assign([arred, chanf, tam_canto])
	_tirar_canto = _botao("Tirar canto", _linha_canto)
	_tirar_canto.tooltip_text = "Apaga a parede do arredondado ou chanfro e estica as vizinhas até o canto de novo"
	_tirar_canto.pressed.connect(func(): ferramenta.tirar_canto())

	var lc := _linha(v, "Encaixe")
	_linhas_parede.append(lc)
	_encaixe = CheckBox.new()
	_encaixe.text = "na grade (Alt solta)"
	_encaixe.button_pressed = ferramenta.na_grade
	_encaixe.focus_mode = Control.FOCUS_NONE
	_encaixe.toggled.connect(func(x): ferramenta.na_grade = x)
	lc.add_child(_encaixe)
	_subdiv = OptionButton.new()
	_subdiv.focus_mode = Control.FOCUS_NONE
	for s in SUBDIVS:
		_subdiv.add_item(s[0])
	_subdiv.item_selected.connect(func(i): ferramenta.subdiv = SUBDIVS[i][1])
	lc.add_child(_subdiv)

	# pilar: forma e tamanho (do escolhido ou do próximo)
	var lpi := _linha(v, "Pilar")
	_linhas_pilar.append(lpi)
	_forma = OptionButton.new()
	_forma.focus_mode = Control.FOCUS_NONE
	for par in FORMAS:
		_forma.add_item(par[0])
	_forma.item_selected.connect(func(i): if not _mudando and ferr_andar: ferr_andar.mudar_pilar({"forma": FORMAS[i][1]}))
	lpi.add_child(_forma)
	_tam = _numero(lpi, 0.1, 3.0, 0.05, 0.4, " m")
	_tam.value_changed.connect(func(x): if not _mudando and ferr_andar: ferr_andar.mudar_pilar({"tam_m": snappedf(x, 0.001)}))
	_tam.get_line_edit().text_submitted.connect(func(_t): _tam.get_line_edit().release_focus())

	# escada: tipo e largura (da próxima)
	var les := _linha(v, "Escada")
	_linhas_escada.append(les)
	_tipo_escada = OptionButton.new()
	_tipo_escada.focus_mode = Control.FOCUS_NONE
	for par in ESCADAS:
		_tipo_escada.add_item(par[0])
	_tipo_escada.item_selected.connect(func(i): if ferr_andar: ferr_andar.tipo_escada = ESCADAS[i][1]; ferr_andar.cancelar(); _atualizar())
	les.add_child(_tipo_escada)
	_larg_escada = _numero(les, 0.4, 4.0, 0.05, 1.0, " m")
	_larg_escada.tooltip_text = "Largura (caracol: raio quando só se clica no centro)"
	_larg_escada.value_changed.connect(func(x): if ferr_andar: ferr_andar.largura_escada = x)
	_larg_escada.get_line_edit().text_submitted.connect(func(_t): _larg_escada.get_line_edit().release_focus())

	# medidas da porta / janela / vão (a escolhida ou a próxima)
	var lm := _linha(v, "Modelo")
	_modelo = OptionButton.new()
	_modelo.focus_mode = Control.FOCUS_NONE
	_modelo.custom_minimum_size.x = 170
	_modelo.item_selected.connect(func(i): if not _mudando: aberturas.escolher_modelo(i); _atualizar())
	lm.add_child(_modelo)
	_folhas = OptionButton.new()
	_folhas.focus_mode = Control.FOCUS_NONE
	_folhas.add_item("1 folha")
	_folhas.add_item("2 folhas")
	_folhas.item_selected.connect(func(i): if not _mudando: aberturas.mudar_medidas({"folhas": i + 1}); _atualizar())
	lm.add_child(_folhas)
	var la := _linha(v, "Largura")
	_largura = _numero(la, 0.4, 8.0, 0.05, 1.0, " m")
	_largura.value_changed.connect(func(x): if not _mudando: aberturas.mudar_medidas({"largura_m": x}); _atualizar())
	var l_alt := Label.new()
	l_alt.text = "Altura"
	la.add_child(l_alt)
	_altura = _numero(la, 0.3, 6.0, 0.05, 2.1, " m")
	_altura.value_changed.connect(func(x): if not _mudando: aberturas.mudar_medidas({"altura_m": x}); _atualizar())
	var lp := _linha(v, "Peitoril")
	_peitoril = _numero(lp, 0.0, 5.0, 0.05, 0.0, " m")
	_peitoril.value_changed.connect(func(x): if not _mudando: aberturas.mudar_medidas({"peitoril_m": x}); _atualizar())
	for c in [lm, la, lp]:
		_linhas_abertura.append(c)
	for sp in [_largura, _altura, _peitoril]:
		var campo: LineEdit = sp.get_line_edit()
		campo.text_submitted.connect(func(_t): campo.release_focus())

	var acoes := HBoxContainer.new()
	v.add_child(acoes)
	_desfazer = _botao("Desfazer", acoes)
	_desfazer.pressed.connect(func(): editor.desfazer())
	_refazer = _botao("Refazer", acoes)
	_refazer.pressed.connect(func(): editor.refazer())
	_gravar = _botao("Gravar", acoes)
	_gravar.pressed.connect(func(): editor.gravar())
	var limpar := _botao("Limpar", acoes)
	limpar.tooltip_text = "Apaga paredes, tokens e luzes para começar do zero (Ctrl+Z desfaz; o arquivo só muda ao gravar)"
	limpar.pressed.connect(func(): editor.limpar())
	var reabrir := _botao("Reabrir", acoes)
	reabrir.tooltip_text = "Abre de novo o arquivo gravado (Ctrl+O)"
	reabrir.pressed.connect(func(): editor.abrir())

	if editor.sala:
		var lr := _linha(v, "Rede")
		_ip = LineEdit.new()
		_ip.text = "127.0.0.1"
		_ip.custom_minimum_size.x = 110
		_ip.text_submitted.connect(func(_t): _ip.release_focus())
		lr.add_child(_ip)
		var hosp := _botao("Hospedar", lr)
		hosp.tooltip_text = "Esta cópia vira o mestre (porta %d)" % Sala.PORTA
		hosp.pressed.connect(func(): editor.sala.hospedar(); _atualizar())
		var ent := _botao("Entrar", lr)
		ent.tooltip_text = "Entra na mesa do mestre neste endereço"
		ent.pressed.connect(func(): editor.sala.entrar(_ip.text.strip_edges()); _atualizar())
		_rede = Label.new()
		_rede.add_theme_font_size_override("font_size", 13)
		lr.add_child(_rede)
		for sinal in [editor.sala.conectou, editor.sala.caiu]:
			sinal.connect(_atualizar)
		editor.sala.entrou.connect(func(_id): _atualizar())
		editor.sala.saiu.connect(func(_id): _atualizar())

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 380
	_status.add_theme_font_size_override("font_size", 13)
	_status.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85))
	v.add_child(_status)

	get_viewport().gui_release_focus.call_deferred()  # nada da interface começa com o teclado
	editor.mudou.connect(_ao_mudar_receita)
	editor.ferramenta_mudou.connect(_atualizar)
	editor.modo_mudou.connect(func(_m): _atualizar())
	editor.visao_mudou.connect(_atualizar)
	editor.andar_mudou.connect(_ao_mudar_receita)
	_ao_mudar_receita()


## Contar paredes e cômodos custa: só quando a receita muda, não a cada movimento do mouse.
func _ao_mudar_receita() -> void:
	if editor == null or editor.historico == null:
		return
	var n_paredes := 0
	var n_comodos := 0
	var n_aberturas := 0
	if not editor.andar.is_empty():
		var a = Receita.resolver(editor.dados, editor.andar)
		if typeof(a) == TYPE_DICTIONARY:
			n_paredes = a.get("trechos", []).size()
			n_comodos = Planta.faces_do_andar(a).size()
			n_aberturas = a.get("aberturas", []).size()
	_contagem = "%d paredes · %d cômodos · %d aberturas" % [n_paredes, n_comodos, n_aberturas]
	_atualizar()


func _linha(pai: Control, rotulo: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	pai.add_child(h)
	var l := Label.new()
	l.text = rotulo
	l.custom_minimum_size.x = 78
	h.add_child(l)
	return h


func _botao(texto: String, pai: Control) -> Button:
	var b := Button.new()
	b.text = texto
	b.focus_mode = Control.FOCUS_NONE
	pai.add_child(b)
	return b


func _numero(pai: Control, mn: float, mx: float, passo: float, valor: float, sufixo: String) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = mn
	s.max_value = mx
	s.step = passo
	s.value = valor
	s.suffix = sufixo
	s.custom_minimum_size.x = 96
	s.get_line_edit().focus_mode = Control.FOCUS_CLICK
	pai.add_child(s)
	return s


func _ao_escolher_grade(i: int) -> void:
	if _mudando:
		return
	var lado: float = GRADES[i][1]
	_grade_outra.visible = lado <= 0.0
	if lado > 0.0:
		editor.mudar_grade(lado)
	else:
		editor.mudar_grade(_grade_outra.value)


func _atualizar() -> void:
	if editor == null or editor.historico == null or _status == null:
		return
	_mudando = true
	for m in _botoes_modo:
		_botoes_modo[m].set_pressed_no_signal(m == editor.modo)
	var lado := editor.grade.lado_m
	var achou := -1
	for i in GRADES.size():
		if GRADES[i][1] > 0.0 and is_equal_approx(GRADES[i][1], lado):
			achou = i
	if achou < 0 and not _grade_outra.visible:
		achou = GRADES.size() - 1
	if achou >= 0:
		_grade.select(achou)
	_grade_outra.visible = _grade.selected == GRADES.size() - 1
	_grade_outra.set_value_no_signal(lado)
	var de_parede: bool = editor.modo in ferramenta.modos()
	var de_abertura: bool = aberturas != null and editor.modo in aberturas.modos()
	for c in _linhas_parede:
		c.visible = de_parede
	var tem_no: bool = ferramenta.canto_escolhido != ""
	var tem_canto: bool = de_parede and not tem_no and ferramenta.pode_tirar_canto()
	_linha_canto.visible = de_parede and (tem_no or tem_canto)
	for c in _botoes_canto:
		c.visible = tem_no
	_tirar_canto.visible = tem_canto
	_linha_juntar.visible = editor.modo == "sala"
	_juntar.select(maxi(0, OPERACOES_SALA.map(func(x): return x[1]).find(ferramenta.operacao_sala)))
	_redonda_canto.select(1 if ferramenta.redonda_pelo_canto else 0)
	for c in _linhas_abertura:
		c.visible = de_abertura
	if de_abertura:
		_mostrar_medidas()
	_curva_botao.set_pressed_no_signal(ferramenta.curva)
	var cv_sel := ferramenta.curva_selecionada()
	_curva.visible = not is_nan(cv_sel)
	if not is_nan(cv_sel):
		_curva.set_value_no_signal(cv_sel)
	var esp_sel := ferramenta.espessura_selecionada()
	_espessura.set_value_no_signal(esp_sel if esp_sel >= 0.0 else ferramenta.espessura_m)
	var perf := ferramenta.perfil_selecionado()
	if perf == "":
		perf = ferramenta.perfil
	for i in PERFIS.size():
		if PERFIS[i][1] == perf:
			_perfil.select(i)
	var ac_sel: Variant = ferramenta.acabamentos_selecionados()
	var ac_lista: Array = ferramenta.acabamentos if ac_sel == null else ac_sel
	for tipo in _acabamentos:
		(_acabamentos[tipo] as CheckBox).set_pressed_no_signal(ac_lista.has(tipo))
	var de_pilar := ferr_andar != null and editor.modo == "pilar"
	for c in _linhas_pilar:
		c.visible = de_pilar
	if de_pilar:
		var pil := ferr_andar.pilar_selecionado()
		var forma := String(pil.get("forma", ferr_andar.forma))
		_forma.select(maxi(0, FORMAS.map(func(x): return x[1]).find(forma)))
		_tam.set_value_no_signal(float(pil.get("tam_m", ferr_andar.tam_m)))
	var de_escada := ferr_andar != null and editor.modo == "escada"
	for c in _linhas_escada:
		c.visible = de_escada
	var ala: Dictionary = ferr_telhado.ala_selecionada() if ferr_telhado and editor.modo == "telhado" else {}
	for c in _linhas_ala:
		c.visible = not ala.is_empty()
	if not ala.is_empty():
		var tipo := String(ala.get("tipo", "quatro"))
		_tipo_ala.select(maxi(0, TIPOS_TELHADO.map(func(x): return x[1]).find(tipo)))
		_perfil_ala.select(maxi(0, PERFIS_TELHADO.map(func(x): return x[1]).find(String(ala.get("perfil", "reta")))))
		_incl_ala.set_value_no_signal(float(ala.get("inclinacao_graus", Telhado.INCLINACAO)))
		_beiral_ala.set_value_no_signal(float(ala.get("beiral_m", 0.0 if tipo in ["cupula", "plano"] else Telhado.BEIRAL)))
		_base_ala.set_value_no_signal(float(ala.get("base_m", 0.0)))
		_hmax_ala.set_value_no_signal(float(ala.get("altura_max_m", 0.0)))
		_mat_ala.select(maxi(0, MATERIAIS_TELHADO.map(func(x): return x[1]).find(String(ala.get("material", "telhado")))))
	_atualizar_andar()
	_mudando = false
	if _rede:
		var sa := editor.sala
		if sa.papel == "mestre":
			_rede.text = "mestre · %d jogador(es)" % sa.pares().size()
		elif sa.papel == "jogador":
			_rede.text = "conectado" if sa.conectado() else "entrando..."
		else:
			_rede.text = "sozinho"
	var h := editor.historico
	_desfazer.disabled = not h.pode_desfazer()
	_refazer.disabled = not h.pode_refazer()
	_desfazer.tooltip_text = "Desfazer: %s (Ctrl+Z)" % h.nome_desfazer() if h.pode_desfazer() else "Nada a desfazer"
	_refazer.tooltip_text = "Refazer: %s (Ctrl+Y)" % h.nome_refazer() if h.pode_refazer() else "Nada a refazer"
	_gravar.text = "Gravar*" if editor.sujo else "Gravar"
	var linhas := [editor.dica()]
	if editor.medida() != "":
		linhas.append(editor.medida())
	linhas.append("%s · %s" % [_contagem, editor.caminho_atual.get_file() + (" (não gravado)" if editor.sujo else "")])
	if editor.modo == "jogar":
		var quem := "mestre (tudo)"
		if editor.ver_como != "":
			quem = "como " + _nome_token(editor.ver_como)
		var segue := "segue o token escolhido" if editor.ferramenta_ativa() is FerramentaJogo and editor.ferramenta_ativa().seguir_visao else "fixa no mestre"
		linhas.append("Visão: %s (%s · F troca)" % [quem, segue])
		linhas.append("Jogar: abrir porta e andar não entram no Desfazer nem no arquivo · C recorte %s" % ("ligado" if editor.recorte else "desligado"))
	else:
		linhas.append("Shift 15° · Alt livre · G grade · PageUp/PageDown andar · C recorte %s · Ctrl+Z/Y · Ctrl+S" % ("ligado" if editor.recorte else "desligado"))
	_status.text = "\n".join(linhas)
	_ver_tudo.set_pressed_no_signal(editor.ver_tudo)


func _mudar_hmax(x: float) -> void:
	if _mudando or ferr_telhado == null:
		return
	var campos := {"altura_max_m": null}  # 0 = sem limite (tira o campo)
	if x > 0.0:
		campos.altura_max_m = snappedf(x, 0.001)
	ferr_telhado.mudar(campos)


func _atualizar_andar() -> void:
	var n := EdicaoAndares.numero(editor.dados, editor.andar) if editor.andar.size() >= 4 else [0, 0]
	_andar_rotulo.text = "%d de %d" % n if n[1] > 0 else "—"
	var ativa := String(editor.andar[1]) if editor.andar.size() >= 2 else ""
	var chave := str([ativa, editor.lista_de_casas()])
	if chave != _chave_casas:
		_chave_casas = chave
		_encher_casas(ativa)
	if not _casa_nome.has_focus():
		_casa_nome.text = editor.nome_da_casa()
	_casa_nome.editable = ativa != ""
	_nova_casa.set_pressed_no_signal(editor.nova_casa)
	_travar.set_pressed_no_signal(editor.travar_casa)
	_separar.disabled = editor.andar.size() < 4
	var casa = Receita.resolver(editor.dados, editor.andar.slice(0, 2)) if editor.andar.size() >= 2 else null
	var tem_casa := typeof(casa) == TYPE_DICTIONARY
	_base.editable = tem_casa
	_giro.editable = tem_casa
	_assentar.disabled = not tem_casa or typeof(editor.dados.get("terreno")) != TYPE_DICTIONARY
	_aplanar.disabled = _assentar.disabled
	if tem_casa:
		if not _base.get_line_edit().has_focus():
			_base.set_value_no_signal(float(casa.get("pos", [0, 0, 0])[1]))
		if not _giro.get_line_edit().has_focus():
			_giro.set_value_no_signal(float(casa.get("giro", 0.0)))
	if editor.vendo_telhado:
		_andar_rotulo.text = "Telhado"
	_descer.disabled = n[0] <= 1 and not editor.vendo_telhado
	_subir.disabled = editor.vendo_telhado or n[1] == 0
	_subir.tooltip_text = "Andar de cima (PageUp); do último, sobe para o telhado"
	_apagar_andar.disabled = n[1] < 2
	var a = Receita.resolver(editor.dados, editor.andar) if editor.andar.size() >= 4 else null
	_pe.editable = typeof(a) == TYPE_DICTIONARY
	if typeof(a) == TYPE_DICTIONARY:
		_pe.set_value_no_signal(float(a.get("pe_direito_m", EdicaoAndares.PE_DIREITO)))


## Lista de casas (escolher) e "Juntar com..." (as outras). Só refeita quando a lista ou a ativa mudam.
func _encher_casas(ativa: String) -> void:
	_casas.clear()
	_juntar_casa.clear()
	_juntar_casa.add_item("Juntar com...")
	_juntar_casa.set_item_metadata(0, "")
	if ativa == "":
		_casas.add_item("nova (desenhe)")
		_casas.set_item_metadata(0, "")
	for par in editor.lista_de_casas():
		_casas.add_item(String(par[1]))
		_casas.set_item_metadata(_casas.item_count - 1, String(par[0]))
		if String(par[0]) == ativa:
			_casas.select(_casas.item_count - 1)
		elif ativa != "":
			_juntar_casa.add_item(String(par[1]))
			_juntar_casa.set_item_metadata(_juntar_casa.item_count - 1, String(par[0]))
	_juntar_casa.select(0)
	_juntar_casa.disabled = _juntar_casa.item_count < 2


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


func _nome_token(id: String) -> String:
	for t in editor.dados.get("tokens_iniciais", []):
		if String(t.get("id", "")) == id:
			return String(t.get("nome", id))
	return id
