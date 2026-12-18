class_name SecaoCasa
extends SecaoPainel
## Casa ativa (escolher, nome, nova, travar, juntar, separar), lugar no terreno (base, giro, assentar,
## aplanar) e andares (trocar, novo, apagar, pé-direito).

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
var _andar_rotulo: Label
var _descer: Button
var _subir: Button
var _apagar_andar: Button
var _pe: SpinBox


func montar() -> void:
	# casa ativa (cada casa é uma construção: desenhar solto no chão começa outra; clicar numa casa escolhe)
	var lcasa := UI.linha(self, "Casa")
	_casas = UI.escolha(lcasa, [], "Casa que está sendo editada (contorno âmbar no mapa). Clicar numa casa fora de Parede e Sala também troca")
	_casas.item_selected.connect(func(i): if not mudando(): editor.ir_para_casa(String(_casas.get_item_metadata(i))))
	_casa_nome = LineEdit.new()
	_casa_nome.custom_minimum_size.x = 90
	_casa_nome.placeholder_text = "nome"
	_casa_nome.tooltip_text = "Nome da casa (Enter grava)"
	_casa_nome.text_submitted.connect(func(t): editor.renomear_casa(t); _casa_nome.release_focus())
	lcasa.add_child(_casa_nome)
	var lcasas := UI.linha(self, "")
	_nova_casa = UI.marca(lcasas, "Nova casa", "O próximo desenho começa uma casa nova, mesmo encostado em outra (casas geminadas)")
	_nova_casa.toggled.connect(func(x): if not mudando(): editor.nova_casa = x; if x: editor.travar_casa = false; painel.atualizar())
	_travar = UI.marca(lcasas, "Travar", "Tudo que desenhar vai para esta casa, sem adivinhar (muro, anexo, galpão colado)")
	_travar.toggled.connect(func(x): if not mudando(): editor.travar_casa = x; if x: editor.nova_casa = false; painel.atualizar())
	_juntar_casa = UI.escolha(lcasas, [], "Junta outra casa nesta (os andares na mesma altura viram um; Ctrl+Z desfaz)")
	_juntar_casa.item_selected.connect(func(i): if not mudando() and i > 0: editor.juntar_casa(String(_juntar_casa.get_item_metadata(i))); painel.atualizar())
	_separar = UI.botao("Separar", lcasas, "Mapa antigo com tudo junto: cada grupo de paredes ligadas vira uma casa própria (Ctrl+Z desfaz)")
	_separar.pressed.connect(func(): editor.separar_casas())

	# casa no terreno: altura da base, giro livre, assentar no chão, aplanar o chão embaixo
	var llugar := UI.linha(self, "Base")
	_base = UI.numero(llugar, -200.0, 500.0, 0.01, 0.0, " m")
	_base.tooltip_text = "Altura do chão da casa no mundo (onde o terreno desce, a fundação aparece sozinha)"
	_base.value_changed.connect(func(x): if not mudando(): editor.mudar_lugar_casa({"base_m": x}))
	_giro = UI.numero(llugar, -360.0, 360.0, 1.0, 0.0, "°")
	_giro.tooltip_text = "Giro da casa em volta do meio dela (casa torta fora da grade)"
	_giro.value_changed.connect(func(x): if not mudando(): editor.mudar_lugar_casa({"giro": x}))
	var lchao := UI.linha(self, "")
	_assentar = UI.botao("Assentar", lchao, "Põe o chão da casa no ponto mais alto do terreno embaixo dela")
	_assentar.pressed.connect(func(): editor.assentar_casa())
	_aplanar = UI.botao("Aplanar embaixo", lchao, "Deixa o terreno plano embaixo da casa, com rampa em volta (Ctrl+Z desfaz)")
	_aplanar.pressed.connect(func(): editor.aplanar_embaixo_da_casa())

	# andares: trocar (PageUp/PageDown), criar em cima (copia as paredes de fora), apagar, pé-direito
	var ln := UI.linha(self, "Andar")
	_andar_rotulo = Label.new()
	_andar_rotulo.custom_minimum_size.x = 58
	ln.add_child(_andar_rotulo)
	_descer = UI.botao("Descer", ln, "Andar de baixo (PageDown)")
	_descer.pressed.connect(func(): editor.trocar_andar(-1))
	_subir = UI.botao("Subir", ln, "Andar de cima (PageUp); do último, sobe para o telhado")
	_subir.pressed.connect(func(): editor.trocar_andar(1))
	_apagar_andar = UI.botao("Apagar", ln, "Apaga este andar (Ctrl+Z desfaz)")
	_apagar_andar.pressed.connect(func(): editor.apagar_andar())
	var lnovo := UI.linha(self, "Novo andar")
	UI.botao("+ Cópia", lnovo, "Andar novo em cima desta casa, com as paredes de fora do andar de baixo").pressed.connect(func(): editor.novo_andar(true))
	UI.botao("+ Vazio", lnovo, "Andar novo em cima desta casa, sem paredes (desenhe o que quiser)").pressed.connect(func(): editor.novo_andar(false))
	var lpe := UI.linha(self, "Pé-direito")
	_pe = UI.numero(lpe, 1.0, 12.0, 0.1, 3.0, " m")
	_pe.tooltip_text = "Altura do piso deste andar até o piso do de cima"
	_pe.value_changed.connect(func(x): if not mudando(): editor.mudar_pe_direito(x))


func atualizar() -> void:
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
			_base.set_value_no_signal(Construcoes.base(casa))
		if not _giro.get_line_edit().has_focus():
			_giro.set_value_no_signal(float(casa.get("giro", 0.0)))
	if editor.vendo_telhado:
		_andar_rotulo.text = "Telhado"
	_descer.disabled = n[0] <= 1 and not editor.vendo_telhado
	_subir.disabled = editor.vendo_telhado or n[1] == 0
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
