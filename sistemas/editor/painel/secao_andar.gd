class_name SecaoAndar
extends SecaoPainel
## Andares da casa ativa: trocar (PageUp/PageDown), novo em cima (cópia das paredes de fora ou vazio),
## apagar e pé-direito.

var _andar_rotulo: Label
var _descer: Button
var _subir: Button
var _apagar_andar: Button
var _pe: SpinBox


func titulo() -> String:
	return "Andar"


func serve() -> bool:
	return editor.espaco() == "construir"


func montar() -> void:
	var ln := UI.linha(self, "Andar")
	_andar_rotulo = Label.new()
	_andar_rotulo.custom_minimum_size.x = 58
	ln.add_child(_andar_rotulo)
	_descer = UI.botao("Descer", ln, "Andar de baixo (PageDown)")
	_descer.pressed.connect(func(): editor.trocar_andar(-1))
	_subir = UI.botao("Subir", ln, "Andar de cima (PageUp); do último, sobe para o telhado")
	_subir.pressed.connect(func(): editor.trocar_andar(1))
	var lnovo := UI.linha(self, "Novo")
	UI.botao("+ Cópia", lnovo, "Andar novo em cima desta casa, com as paredes de fora do andar de baixo").pressed.connect(func(): editor.novo_andar(true))
	UI.botao("+ Vazio", lnovo, "Andar novo em cima desta casa, sem paredes (desenhe o que quiser)").pressed.connect(func(): editor.novo_andar(false))
	_apagar_andar = UI.botao("Apagar", lnovo, "Apaga este andar (Ctrl+Z desfaz)")
	_apagar_andar.pressed.connect(func(): editor.apagar_andar())
	var lpe := UI.linha(self, "Pé-direito")
	_pe = UI.numero(lpe, 1.0, 12.0, 0.1, 3.0, " m")
	_pe.tooltip_text = "Altura do piso deste andar até o piso do de cima"
	_pe.value_changed.connect(func(x): if not mudando(): editor.mudar_pe_direito(x))


func atualizar() -> void:
	var n := EdicaoAndares.numero(editor.dados, editor.andar) if editor.andar.size() >= 4 else [0, 0]
	_andar_rotulo.text = "%d de %d" % n if n[1] > 0 else "—"
	if editor.vendo_telhado:
		_andar_rotulo.text = "Telhado"
	_descer.disabled = n[0] <= 1 and not editor.vendo_telhado
	_subir.disabled = editor.vendo_telhado or n[1] == 0
	_apagar_andar.disabled = n[1] < 2
	var a = Receita.resolver(editor.dados, editor.andar) if editor.andar.size() >= 4 else null
	_pe.editable = typeof(a) == TYPE_DICTIONARY
	if typeof(a) == TYPE_DICTIONARY:
		_pe.set_value_no_signal(float(a.get("pe_direito_m", EdicaoAndares.PE_DIREITO)))
