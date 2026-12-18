class_name BarraStatus
extends PanelContainer
## Rodapé: o que a ferramenta pede agora (dica), a medida do que se desenha, a contagem do andar, o arquivo
## (com * se não gravado) e de quem é a vista. Só mostra; quem sabe é o editor e as ferramentas.

var painel: PainelEditor
var editor: EditorCena
var _dica: Label
var _medida: Label
var _info: Label


func _init(p: PainelEditor) -> void:
	painel = p
	editor = p.editor
	name = "BarraStatus"
	UI.fundo_barra(self, 3)
	UI.faixa(self, "status")


func montar() -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	add_child(h)
	_dica = _rotulo(h, Color(0.92, 0.92, 0.92))
	_dica.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dica.clip_text = true
	_medida = _rotulo(h, UI.TITULO)
	_info = _rotulo(h, UI.APAGADO)


static func _rotulo(pai: Node, cor: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", UI.FONTE_PEQUENA + 1)
	l.add_theme_color_override("font_color", cor)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pai.add_child(l)
	return l


func atualizar(contagem: String) -> void:
	_dica.text = editor.dica()
	_dica.tooltip_text = _dica.text
	_medida.text = editor.medida()
	var partes: Array = []
	if editor.modo == "jogar":
		var andar_visto := editor.andar_visto_texto()
		if andar_visto != "":
			partes.append(andar_visto + " (PgUp/PgDn)")
		partes.append("vista: " + ("mestre" if editor.ver_como == "" else "token"))
	elif contagem != "":
		partes.append(contagem)
	partes.append(editor.caminho_atual.get_file() + ("*" if editor.sujo else ""))
	_info.text = "   ·   ".join(partes)
