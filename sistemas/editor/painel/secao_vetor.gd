class_name SecaoVetor
extends SecaoPainel
## Modo Vetor (espaço Modelar): plano do desenho, operação da próxima curva, e o que fazer com o perfil
## (extrudar, tornear, varrer). Editando a curva de uma peça: só o nome dela e Sair.
## Sem regra: pede tudo à FerramentaVetor.

const PLANOS := [["Chão", "chao"], ["Parede (de frente)", "parede"]]
const OPS := [["Somar", "somar"], ["Subtrair", "subtrair"], ["Cruzar", "cruzar"]]

var _info: Label
var _novo: VBoxContainer
var _plano: OptionButton
var _op: OptionButton
var _prof: SpinBox
var _raio: SpinBox
var _editando: VBoxContainer
var _nome_alvo: Label


func titulo() -> String:
	return "Vetor"


func serve() -> bool:
	return editor.modo == "vetor" and _f() != null


func _f() -> FerramentaVetor:
	return painel.vetor


func montar() -> void:
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size.x = 200
	add_child(_info)
	_novo = VBoxContainer.new()
	add_child(_novo)
	var lp := UI.linha(_novo, "Plano")
	_plano = UI.escolha(lp, PLANOS, "Onde a curva é desenhada (o primeiro clique dá o lugar)")
	_plano.item_selected.connect(func(i): if _f() and not mudando(): _f().plano_tipo = PLANOS[i][1]; _f().limpar())
	var lo := UI.linha(_novo, "Próxima")
	_op = UI.escolha(lo, OPS, "Como a próxima curva entra no perfil")
	_op.item_selected.connect(func(i): if _f() and not mudando(): _f().op_curva = OPS[i][1])
	var le := UI.linha(_novo, "Espessura")
	_prof = UI.numero(le, 0.05, 50.0, 0.05, 0.3, " m")
	_prof.value_changed.connect(func(v): if _f() and not mudando(): _f().profundidade = v)
	var lr := UI.linha(_novo, "Raio (varrer)")
	_raio = UI.numero(lr, 0.02, 5.0, 0.01, 0.1, " m")
	_raio.value_changed.connect(func(v): if _f() and not mudando(): _f().raio_varredura = v)
	var fb := UI.fileira(_novo)
	UI.botao("Extrudar", fb, "O perfil fechado vira peça com espessura").pressed.connect(func(): if _f(): _f().extrudar())
	UI.botao("Tornear", fb, "O perfil (na parede) gira em volta da vertical do primeiro ponto").pressed.connect(func(): if _f(): _f().tornear())
	UI.botao("Varrer", fb, "Um tubo segue a primeira curva").pressed.connect(func(): if _f(): _f().varrer())
	UI.botao("Limpar", fb, "Apaga o desenho (Esc)").pressed.connect(func(): if _f(): _f().limpar())
	_editando = VBoxContainer.new()
	add_child(_editando)
	_nome_alvo = Label.new()
	_nome_alvo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_editando.add_child(_nome_alvo)
	var fe := UI.fileira(_editando)
	UI.botao("Sair", fe, "Volta às formas").pressed.connect(_sair)


func atualizar() -> void:
	var f := _f()
	if f == null or not serve():
		return
	var editando := not f.alvo.is_empty()
	_novo.visible = not editando
	_editando.visible = editando
	var n := f.curvas.size()
	_info.text = f.aviso if f.aviso != "" else ("%d curva(s) no perfil." % n if n > 0 else "Clique no mapa para começar.")
	UI.escolher(_plano, PLANOS, f.plano_tipo)
	UI.escolher(_op, OPS, f.op_curva)
	if not _prof.get_line_edit().has_focus():
		_prof.set_value_no_signal(f.profundidade)
	if not _raio.get_line_edit().has_focus():
		_raio.set_value_no_signal(f.raio_varredura)
	if editando:
		_nome_alvo.text = "Editando a curva (%s) da forma %s." % ["caminho" if f.alvo.campo == "caminho" else "perfil", f.alvo.forma]


func _sair() -> void:
	var f := _f()
	if f == null:
		return
	var fid := String(f.alvo.get("forma", ""))
	f.limpar()
	editor.trocar_modo("formas")
	if fid != "" and painel.formas:
		painel.formas.escolher_forma(fid)
