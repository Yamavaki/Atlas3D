class_name FerramentaAberturas
extends FerramentaBase
## Ferramenta de portas, janelas e vãos: põe, arrasta e apaga aberturas presas a uma parede.
## Entrada: mouse e teclas. Saída: lotes de EdicaoParedes (por_abertura, mover_abertura, apagar_abertura).
## Não decide se cabe: pergunta a EdicaoParedes.lugar_da_abertura e só mostra verde ou vermelho.
##
##   Porta (O), Janela (J), Vão (B): passe o mouse numa parede e clique. A abertura fica no meio da casa
##   da grade mais perto (Alt solta). Arraste uma abertura que já existe para outro lugar ou outra parede.
##   Clique (sem arrastar) numa abertura escolhe ela: o painel muda as medidas (porta dupla, janela alta...).
##   Delete apaga a abertura escolhida ou a que está debaixo do mouse.

var na_grade := true
var selecionada := ""  ## abertura escolhida (o painel muda as medidas dela)
## Medidas da próxima abertura de cada tipo (começam no 1º modelo de EdicaoParedes.MODELOS).
var proximas := {}

var _alvo := {}  ## onde a abertura nova (ou arrastada) iria: {trecho, d, ok}
var _sob := {}  ## abertura que já existe debaixo do mouse: {id, trecho, d, p}
var _arrasto := ""  ## id da abertura sendo arrastada
var _apertou_em := Vector2.ZERO


func _init() -> void:
	for tipo in EdicaoParedes.MODELOS:
		proximas[tipo] = EdicaoParedes.MODELOS[tipo][0][1].duplicate()


func modos() -> Array:
	return ["porta", "janela", "vao"]


func cancelar() -> void:
	_alvo = {}
	_sob = {}
	_arrasto = ""
	selecionada = ""


func dica() -> String:
	var nome: String = {"porta": "a porta", "janela": "a janela", "vao": "o vão"}.get(editor.modo, "")
	if _arrasto != "":
		return "Solte na parede para mudar a abertura de lugar (Esc desiste)"
	if not _sob.is_empty():
		return "Clique escolhe (o painel muda as medidas) · arraste para mover · Delete apaga"
	if selecionada != "":
		return "Abertura escolhida: mude as medidas no painel · Delete apaga · Esc solta"
	return "Clique numa parede para pôr %s (Alt solta da grade)" % nome


## Largura da abertura do modo atual (a arrastada mantém a sua).
func largura() -> float:
	if _arrasto != "":
		return _largura_da(_andar(), _arrasto)
	return float(proximas.get(editor.modo, {}).get("largura_m", 1.0))


## Medidas que o painel mostra: as da abertura escolhida ou as da próxima do modo atual.
func medidas() -> Dictionary:
	var ab := _abertura(selecionada)
	if not ab.is_empty():
		var saida := {}
		for k in EdicaoParedes.CAMPOS_ABERTURA:
			saida[k] = ab.get(k, EdicaoParedes.ABERTURAS.get(String(ab.tipo), {}).get(k, 1))
		saida["tipo"] = String(ab.tipo)
		return saida
	var p: Dictionary = proximas.get(editor.modo, {}).duplicate()
	p["tipo"] = editor.modo
	return p


## Muda as medidas: da abertura escolhida (um passo no histórico; ajustes seguidos viram um só) e das próximas.
func mudar_medidas(campos: Dictionary) -> bool:
	var tipo := String(medidas().get("tipo", editor.modo))
	if proximas.has(tipo):
		proximas[tipo].merge(campos, true)
	if selecionada == "":
		_refazer_previa()
		return true
	var r := EdicaoParedes.mudar_abertura(editor.dados, editor.andar, selecionada, campos)
	var chaves := campos.keys()
	chaves.sort()
	r["junta"] = "abertura:%s:%s" % [selecionada, ",".join(chaves)]  # ajustes seguidos do mesmo campo = um passo
	var ok := editor.aplicar(r)
	_refazer_previa()
	return ok


## Aplica um modelo pronto (EdicaoParedes.MODELOS[tipo][i]).
func escolher_modelo(i: int) -> bool:
	var tipo := String(medidas().get("tipo", editor.modo))
	var lista: Array = EdicaoParedes.MODELOS.get(tipo, [])
	if i < 0 or i >= lista.size():
		return false
	return mudar_medidas(lista[i][1].duplicate())


func _abertura(id: String) -> Dictionary:
	if id == "":
		return {}
	for ab in _andar().get("aberturas", []):
		if String(ab.get("id", "")) == id:
			return ab
	return {}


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
		var alvo := String(_sob.get("id", selecionada))
		if e.physical_keycode in [KEY_DELETE, KEY_BACKSPACE] and alvo != "":
			editor.aplicar(EdicaoParedes.apagar_abertura(editor.dados, editor.andar, alvo))
			_sob = {}
			if alvo == selecionada:
				selecionada = ""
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
	var f := 0.0
	for tt in A.get("trechos", []):
		if String(tt.id) == String(t.id):
			de = nos[String(tt.de)]
			para = nos[String(tt.para)]
			f = float(tt.get("curva_m", 0.0))
	var d := float(t.s)
	if absf(f) < Arco.RETA and na_grade and not Input.is_key_pressed(KEY_ALT):
		# largura de 1, 3, 5... casas: centra no meio da casa; de 2, 4... casas: centra na linha da grade
		# (parede curva não encaixa na grade: a abertura corre livre pelo arco)
		var g := _grade_local()
		var n := roundi(larg / g.lado_m)
		var q: Vector2 = t.p
		q = g.encaixar(q) if n >= 2 and n % 2 == 0 else g.encaixar_no_centro(q)
		d = (q - de).dot((para - de).normalized())
	var certo := EdicaoParedes.lugar_da_abertura(A, String(t.id), d, larg, ignorar)
	if certo < 0.0:
		return {"trecho": String(t.id), "d": clampf(d, 0.0, Arco.comprimento(de, para, f)), "ok": false}
	return {"trecho": String(t.id), "d": certo, "ok": true}


func _ao_apertar() -> void:
	_apertou_em = mouse_tela
	if not _sob.is_empty():
		_arrasto = String(_sob.id)
		_sob = {}
		_ao_mover()
		return
	selecionada = ""
	if not _alvo.is_empty() and _alvo.ok:
		var campos: Dictionary = proximas.get(editor.modo, {})
		editor.aplicar(EdicaoParedes.por_abertura(editor.dados, editor.andar, String(_alvo.trecho), float(_alvo.d), editor.modo, campos))
	_ao_mover()


func _ao_soltar() -> void:
	if _arrasto == "":
		return
	var id := _arrasto
	_arrasto = ""
	if mouse_tela.distance_to(_apertou_em) < 6.0:
		selecionada = id  # clique sem arrastar: escolhe
		_ao_mover()
		return
	if not _alvo.is_empty() and _alvo.ok:
		editor.aplicar(EdicaoParedes.mover_abertura(editor.dados, editor.andar, id, String(_alvo.trecho), float(_alvo.d)))
	_ao_mover()


# ------------------------------------------------------------------ prévia
func _refazer_previa() -> void:
	if not _comecar_previa():
		return
	var A := _andar()
	var sel := _abertura(selecionada)
	if not sel.is_empty():
		_marcar_abertura(A, String(sel.trecho), float(sel.d), float(sel.get("largura_m", 1.0)), CORES.angulo)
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
