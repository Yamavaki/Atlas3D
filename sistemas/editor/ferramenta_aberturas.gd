class_name FerramentaAberturas
extends FerramentaBase
## Ferramenta de portas, janelas e vãos: põe, arrasta e apaga aberturas presas a uma parede.
## Entrada: mouse e teclas. Saída: lotes de EdicaoParedes (por_abertura, mover_abertura, apagar_abertura).
## Não decide se cabe: pergunta a EdicaoParedes.lugar_da_abertura e só mostra verde ou vermelho.
##
##   Porta (O), Janela (J), Vão (B): passe o mouse numa parede e clique. A abertura fica no meio da casa
##   da grade mais perto (Alt solta). Arraste uma abertura que já existe para outro lugar ou outra parede.
##   Delete apaga a abertura debaixo do mouse.

var na_grade := true

var _alvo := {}  ## onde a abertura nova (ou arrastada) iria: {trecho, d, ok}
var _sob := {}  ## abertura que já existe debaixo do mouse: {id, trecho, d, p}
var _arrasto := ""  ## id da abertura sendo arrastada


func modos() -> Array:
	return ["porta", "janela", "vao"]


func cancelar() -> void:
	_alvo = {}
	_sob = {}
	_arrasto = ""


func dica() -> String:
	var nome: String = {"porta": "a porta", "janela": "a janela", "vao": "o vão"}.get(editor.modo, "")
	if _arrasto != "":
		return "Solte na parede para mudar a abertura de lugar (Esc desiste)"
	if not _sob.is_empty():
		return "Arraste para mover · Delete apaga"
	return "Clique numa parede para pôr %s (Alt solta da grade)" % nome


## Largura da abertura do modo atual (a arrastada mantém a sua).
func largura() -> float:
	if _arrasto != "":
		return _largura_da(_andar(), _arrasto)
	return float(EdicaoParedes.ABERTURAS.get(editor.modo, {}).get("largura_m", 1.0))


# ------------------------------------------------------------------ entrada
func _unhandled_input(e: InputEvent) -> void:
	if not ativa() or editor.historico == null:
		return
	if e is InputEventMouseMotion:
		mouse_tela = e.position
		_ao_mover()
	elif e is InputEventMouseButton:
		mouse_tela = e.position
		if e.pressed:
			get_viewport().gui_release_focus()
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_ao_apertar()
			else:
				_ao_soltar()
			get_viewport().set_input_as_handled()
		else:
			_clique_direito(e)
	elif e is InputEventKey and e.pressed and not e.echo and not (e.ctrl_pressed or e.meta_pressed):
		if e.physical_keycode in [KEY_DELETE, KEY_BACKSPACE] and not _sob.is_empty():
			editor.aplicar(EdicaoParedes.apagar_abertura(editor.dados, editor.andar, String(_sob.id)))
			_sob = {}
			_ao_mover()
			get_viewport().set_input_as_handled()
		elif e.physical_keycode == KEY_ALT:
			_ao_mover()


func _ao_mover() -> void:
	var p = _ponto_local(mouse_tela)
	if p == null:
		return
	var A := _andar()
	_alvo = {}
	if _arrasto == "":
		_sob = EdicaoParedes.abertura_perto(A, p, _raio())
		if not _sob.is_empty():
			_refazer_previa()
			return
	_alvo = lugar(A, p, largura(), _arrasto)
	_refazer_previa()


## Onde uma abertura de largura "larg" ficaria com o mouse em p (espaço da construção):
## {trecho, d, ok} ou {} se não há parede perto. ok = false quando não cabe.
func lugar(A: Dictionary, p: Vector2, larg: float, ignorar := "") -> Dictionary:
	var t := EdicaoParedes.trecho_perto(A, p, maxf(_raio(), 0.4))
	if t.is_empty():
		return {}
	var nos := Planta.pontos(A)
	var de := Vector2.ZERO
	var para := Vector2.ZERO
	for tt in A.get("trechos", []):
		if String(tt.id) == String(t.id):
			de = nos[String(tt.de)]
			para = nos[String(tt.para)]
	var u := (para - de).normalized()
	var q: Vector2 = t.p
	if na_grade and not Input.is_key_pressed(KEY_ALT):
		q = _grade_local().encaixar_no_centro(q)  # meio da casa: a porta fica centrada na casa da grade
	var d := (q - de).dot(u)
	var certo := EdicaoParedes.lugar_da_abertura(A, String(t.id), d, larg, ignorar)
	if certo < 0.0:
		return {"trecho": String(t.id), "d": clampf(d, 0.0, de.distance_to(para)), "ok": false}
	return {"trecho": String(t.id), "d": certo, "ok": true}


func _ao_apertar() -> void:
	if not _sob.is_empty():
		_arrasto = String(_sob.id)
		_sob = {}
		_ao_mover()
		return
	if not _alvo.is_empty() and _alvo.ok:
		editor.aplicar(EdicaoParedes.por_abertura(editor.dados, editor.andar, String(_alvo.trecho), float(_alvo.d), editor.modo))
	_ao_mover()


func _ao_soltar() -> void:
	if _arrasto == "":
		return
	var id := _arrasto
	_arrasto = ""
	if not _alvo.is_empty() and _alvo.ok:
		editor.aplicar(EdicaoParedes.mover_abertura(editor.dados, editor.andar, id, String(_alvo.trecho), float(_alvo.d)))
	_ao_mover()


# ------------------------------------------------------------------ prévia
func _refazer_previa() -> void:
	if not _comecar_previa():
		return
	var A := _andar()
	if not _sob.is_empty():
		_marcar_abertura(A, String(_sob.trecho), float(_sob.d), _largura_da(A, String(_sob.id)), CORES.trecho)
	if not _alvo.is_empty():
		var cor: Color = CORES.ok if _alvo.ok else CORES.nao
		var larg := largura()
		_marcar_abertura(A, String(_alvo.trecho), float(_alvo.d), larg, cor)
		medida = "%s m de largura · %s casa" % [_num(larg), _num(larg / editor.grade.lado_m)]
		if not _alvo.ok:
			medida = "Não cabe aqui (parede curta ou outra abertura)"
	_fechar_previa()
