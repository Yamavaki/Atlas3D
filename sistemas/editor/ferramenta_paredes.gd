class_name FerramentaParedes
extends FerramentaBase
## Ferramenta de paredes: transforma mouse e teclado em pedidos para EdicaoParedes.
## Entrada: cliques e teclas. Saída: lotes aplicados pelo EditorCena + prévia na tela.
## Não tem regra de parede: só escolhe o ponto (Encaixe), pede a edição e desenha a prévia.
##
##   Parede (P): clique, clique, clique... cada clique fecha uma parede. Clicar num canto que já existe
##               termina a linha. Esc ou clique direito (sem arrastar) também.
##   Sala (R):   aperte num canto e solte no canto oposto.
##   Mover (V):  arraste um canto; clique numa parede para escolhê-la (o painel muda a espessura).
##               Delete apaga a parede escolhida ou a que está debaixo do mouse.
##   Apagar (X): clique na parede (porta, janela ou vão debaixo do mouse saem primeiro).
##   Shift: ângulo de 15 em 15°.   Alt: sem encaixe.
## As letras dos modos ficam no EditorCena (valem para todas as ferramentas).

var espessura_m := 0.2
var na_grade := true
var subdiv := 1  ## 1 = casa inteira, 2 = meia casa, 4 = quarto de casa
var material_a := "parede"
var material_b := "parede"
var perfil := "cheia"  ## "cheia" (parede do pé-direito) ou "guarda_corpo" (parede baixa: só barra o movimento)
var selecionado := ""  ## parede escolhida no modo Mover (o painel muda a espessura dela)

## O modo é do editor; fica aqui também para quem lê a ferramenta (painel, testes).
var modo: String:
	get:
		return editor.modo if editor else ""

var _inicio: Variant = null  ## onde a parede (ou a sala) começou
var _cursor := {}  ## resultado do Encaixe no mouse
var _sob := {}  ## nó, parede ou abertura debaixo do mouse (mover / apagar)
var _arrasto := ""  ## id do nó sendo arrastado
var _arrasto_de := Vector2.ZERO
var _arrasto_vivo := Vector2.ZERO


func modos() -> Array:
	return ["parede", "sala", "mover", "apagar"]


## Mantido para o painel e os testes: o mesmo que pedir ao editor.
func trocar_modo(novo: String) -> void:
	editor.trocar_modo(novo)


func cancelar() -> void:
	_inicio = null
	selecionado = ""
	_cursor = {}
	_sob = {}
	_soltar_arrasto(false)


func dica() -> String:
	match modo:
		"parede":
			return "Clique para começar a parede" if _inicio == null else "Clique no fim da parede (Esc termina)"
		"sala":
			return "Aperte num canto e solte no canto oposto"
		"mover":
			if selecionado != "":
				return "Parede escolhida: mude espessura e tipo no painel, Delete apaga, Esc solta"
			return "Arraste um canto ou clique numa parede para escolher"
		"apagar":
			return "Clique na parede, porta, janela, pilar ou escada para apagar"
	return ""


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
			get_viewport().gui_release_focus()  # clicou no mapa: o teclado volta para as ferramentas
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_ao_apertar()
			else:
				_ao_soltar()
			get_viewport().set_input_as_handled()
		else:
			_clique_direito(e)
	elif e is InputEventKey and e.pressed and not e.echo and not (e.ctrl_pressed or e.meta_pressed):
		if e.physical_keycode in [KEY_DELETE, KEY_BACKSPACE]:
			_apagar_sob_mouse()
			_refazer_previa()
			get_viewport().set_input_as_handled()
		elif e.physical_keycode in [KEY_SHIFT, KEY_ALT]:
			_ao_mover()


func _ao_mover() -> void:
	var p = _ponto_local(mouse_tela)
	if p == null:
		return
	var A := _andar()
	var raio := _raio()
	_sob = {}
	match modo:
		"parede":
			_cursor = _encaixar(p, _inicio)
		"sala":
			_cursor = _encaixar(p, null)
		"mover":
			if _arrasto != "":
				_cursor = _encaixar(p, null, _arrasto)
				_mover_ao_vivo(_cursor.p)
			else:
				_cursor = {}
				_sob = EdicaoParedes.no_perto(A, p, raio)
				if _sob.is_empty():
					var t := EdicaoParedes.trecho_perto(A, p, raio)
					if not t.is_empty():
						_sob = {"trecho": t.id}
		"apagar":
			_cursor = {}
			var ab := EdicaoParedes.abertura_perto(A, p, raio)
			var pil := EdicaoAndares.pilar_perto(A, p, raio * 0.5)
			var esc := EdicaoEscadas.escada_em(A, p)
			if not pil.is_empty():
				_sob = {"pilar": pil.id}
			elif ab.is_empty() and not esc.is_empty() and EdicaoParedes.trecho_perto(A, p, raio).is_empty():
				_sob = {"escada": esc.id}
			elif not ab.is_empty():
				_sob = {"abertura": ab.id, "trecho": ab.trecho, "d": ab.d}
			else:
				var t := EdicaoParedes.trecho_perto(A, p, raio)
				if not t.is_empty():
					_sob = {"trecho": t.id}
	_refazer_previa()


func _ao_apertar() -> void:
	match modo:
		"parede":
			if _cursor.is_empty():
				return
			var p: Vector2 = _cursor.p
			if _inicio == null:
				_inicio = p
			else:
				var fecha: bool = _cursor.tipo == "no"
				var r := EdicaoParedes.desenhar(editor.dados, editor.andar, _inicio, p, _opcoes())
				editor.aplicar(r)
				if fecha:
					_inicio = null
				else:
					_inicio = p
		"sala":
			if not _cursor.is_empty():
				_inicio = _cursor.p
		"mover":
			if _sob.has("p") and _sob.has("id"):
				_arrasto = _sob.id
				_arrasto_de = _sob.p
				_arrasto_vivo = _sob.p
			else:
				selecionado = String(_sob.get("trecho", ""))
		"apagar":
			_apagar_sob_mouse()
	_ao_mover()


func _ao_soltar() -> void:
	match modo:
		"sala":
			if _inicio != null and not _cursor.is_empty():
				editor.aplicar(EdicaoParedes.sala(editor.dados, editor.andar, _inicio, _cursor.p, _opcoes()))
			_inicio = null
		"mover":
			_soltar_arrasto(true)
	_ao_mover()


func _apagar_sob_mouse() -> void:
	if _sob.has("escada"):
		editor.aplicar(EdicaoEscadas.apagar(editor.dados, editor.andar, String(_sob.escada)))
		_sob = {}
		return
	if _sob.has("pilar"):
		editor.aplicar(EdicaoAndares.apagar_pilar(editor.dados, editor.andar, String(_sob.pilar)))
		_sob = {}
		return
	if _sob.has("abertura"):
		editor.aplicar(EdicaoParedes.apagar_abertura(editor.dados, editor.andar, String(_sob.abertura)))
		_sob = {}
		return
	var alvo := String(_sob.get("trecho", ""))
	if alvo == "" and modo == "mover":
		alvo = selecionado
	if alvo != "":
		editor.aplicar(EdicaoParedes.apagar(editor.dados, editor.andar, alvo))
		_sob = {}
		if alvo == selecionado:
			selecionado = ""


## Espessura da parede escolhida, ou -1 se nenhuma.
func espessura_selecionada() -> float:
	for t in _andar().get("trechos", []):
		if String(t.id) == selecionado:
			return float(t.get("espessura_m", EdicaoParedes.PADRAO.espessura_m))
	return -1.0


## Perfil da parede escolhida, ou "" se nenhuma.
func perfil_selecionado() -> String:
	for t in _andar().get("trechos", []):
		if String(t.id) == selecionado:
			return String(t.get("perfil", "cheia"))
	return ""


## Muda o perfil: da parede escolhida (um passo do histórico) e das próximas.
func mudar_perfil(x: String) -> void:
	perfil = x
	var atual := perfil_selecionado()
	if selecionado != "" and atual != "" and atual != x:
		editor.aplicar(EdicaoParedes.mudar_trecho(editor.dados, editor.andar, selecionado, {"perfil": x}))


## Muda a espessura: da parede escolhida (vira um passo do histórico) e das próximas.
func mudar_espessura(x: float) -> void:
	espessura_m = x
	if selecionado != "" and espessura_selecionada() >= 0.0 and not is_equal_approx(espessura_selecionada(), x):
		var r := EdicaoParedes.mudar_trecho(editor.dados, editor.andar, selecionado, {"espessura_m": snappedf(x, 0.001)})
		r["junta"] = "espessura:" + selecionado
		editor.aplicar(r)


# ------------------------------------------------------------------ arrastar canto
## Durante o arrasto o nó anda direto na receita (sem histórico) só para ver; ao soltar ele volta
## e a mudança entra como um passo só, pelo EdicaoParedes (que também acerta os cômodos).
func _mover_ao_vivo(p: Vector2) -> void:
	if _arrasto == "" or p.distance_to(_arrasto_vivo) < 1e-4:
		return
	_por_no(_arrasto, p)
	_arrasto_vivo = p


func _soltar_arrasto(aplicar: bool) -> void:
	if _arrasto == "":
		return
	var id := _arrasto
	var fim := _arrasto_vivo
	_arrasto = ""
	_por_no(id, _arrasto_de)
	if aplicar and fim.distance_to(_arrasto_de) > 1e-4:
		editor.aplicar(EdicaoParedes.mover_no(editor.dados, editor.andar, id, fim))


func _por_no(id: String, p: Vector2) -> void:
	var op := Operacoes.muda(editor.dados, editor.andar + ["nos", id], {"p": [p.x, p.y]})
	if not op.is_empty() and Operacoes.aplicar(editor.dados, op, 1):
		editor.construtor.atualizar({"ops": [op]})


# ------------------------------------------------------------------ pontos
func _opcoes() -> Dictionary:
	return {"espessura_m": espessura_m, "material_a": material_a, "material_b": material_b, "perfil": perfil}


func _encaixar(p: Vector2, de: Variant, ignorar := "") -> Dictionary:
	return Encaixe.calcular(p, _andar(), _grade_local(), {
		"raio": _raio(),
		"na_grade": na_grade and not Input.is_key_pressed(KEY_ALT),
		"subdiv": subdiv,
		"de": de,
		"angulo": Input.is_key_pressed(KEY_SHIFT),
		"ignorar_no": ignorar,
	})


# ------------------------------------------------------------------ prévia
func _refazer_previa() -> void:
	if not _comecar_previa():
		return
	var lado := editor.grade.lado_m
	var h := espessura_m * 0.5
	if not _cursor.is_empty():
		var c: Vector2 = _cursor.p
		_circulo(c, 0.12, CORES.get(_cursor.tipo, Color.WHITE))
		if _inicio != null and modo == "parede":
			var a: Vector2 = _inicio
			var v := c - a
			if v.length() > 1e-3:
				var n := Vector2(-v.y, v.x).normalized() * h
				_contorno(PackedVector2Array([a + n, c + n, c - n, a - n]), Color(1, 1, 1, 0.9))
				_linha(a, c, Color(1, 1, 1, 0.35))
				medida = "%s m  ·  %s casas" % [_num(v.length()), _num(v.length() / lado)]
				_rotular((a + c) * 0.5, medida)
		elif _inicio != null and modo == "sala":
			var a: Vector2 = _inicio
			_contorno(PackedVector2Array([a, Vector2(c.x, a.y), c, Vector2(a.x, c.y)]), Color(1, 1, 1, 0.9))
			var w := absf(c.x - a.x)
			var z := absf(c.y - a.y)
			medida = "%s × %s m  ·  %s × %s casas" % [_num(w), _num(z), _num(w / lado), _num(z / lado)]
			_rotular((a + c) * 0.5, medida)
	var A := _andar()
	if _sob.has("escada"):
		for esc in A.get("escadas", []):
			if String(esc.get("id", "")) == String(_sob.escada):
				for P in EdicaoEscadas.contorno(esc):
					_contorno(P, CORES.apagar)
	elif _sob.has("pilar"):
		for pil in A.get("pilares", []):
			if String(pil.get("id", "")) == String(_sob.pilar):
				_contorno(EdicaoAndares.contorno_pilar(pil), CORES.apagar)
	elif _sob.has("abertura"):
		_marcar_abertura(A, String(_sob.trecho), float(_sob.d), _largura_da(A, String(_sob.abertura)), CORES.apagar)
	elif _sob.has("trecho"):
		_marcar_trecho(A, String(_sob.trecho), CORES.apagar if modo == "apagar" else CORES.trecho)
	if selecionado != "":
		_marcar_trecho(A, selecionado, CORES.angulo)
	if _sob.has("p"):
		_circulo(_sob.p, 0.2, CORES.no)
	_fechar_previa()
