class_name FerramentaAndar
extends FerramentaBase
## Ferramentas do andar: pilares soltos e cômodos sem piso (mezanino, pé-direito duplo, buraco).
##   Pilar (I):    clique põe um pilar (encaixa na grade, em meia casa, e nos cantos das paredes);
##                 arraste um pilar para mover; Delete apaga o que está debaixo do mouse.
##   Sem piso (K): clique num cômodo para tirar o piso (de cima se vê o andar de baixo); outro clique põe de volta.
##   Escada (H):   em linha: clique no pé, clique em cada curva (L, U) e clique de novo no último ponto
##                 (ou Enter) para terminar; caracol: clique no centro e de novo para o tamanho e o começo.
##                 A escada sobe até o andar de cima e abre o buraco no piso dele. Delete apaga.
## Entrada: mouse. Saída: pedidos de EdicaoAndares aplicados pelo EditorCena.

var tam_m := 0.4
var forma := "quadrado"
var selecionado := ""  ## pilar escolhido (o painel muda tamanho e forma dele)
var tipo_escada := "linha"  ## "linha", "caracol" ou "mao" (de mão: linha estreita e íngreme)
var largura_escada := 1.0

var _pontos: Array = []  ## pontos da escada sendo desenhada (espaço da construção)
var _sob_escada := {}

var _cursor := {}
var _sob_pilar := {}
var _sob_comodo := {}
var _arrasto := ""
var _arrasto_vivo := Vector2.ZERO
var _arrasto_de := Vector2.ZERO


func modos() -> Array:
	return ["pilar", "vazio", "escada"]


func cancelar() -> void:
	_pontos = []
	_sob_escada = {}
	_cursor = {}
	_sob_pilar = {}
	_sob_comodo = {}
	_arrasto = ""
	selecionado = ""


func dica() -> String:
	match editor.modo:
		"pilar":
			if _arrasto != "":
				return "Solte onde o pilar deve ficar"
			if selecionado != "":
				return "Pilar escolhido: mude tamanho e forma no painel, Delete apaga, Esc solta"
			return "Clique para pôr um pilar · arraste um pilar para mover · Delete apaga"
		"escada":
			if EdicaoAndares.vizinho(editor.dados, editor.andar, 1).is_empty():
				return "A escada sobe para o andar de cima: crie ele antes (+ Andar)"
			if tipo_escada == "caracol":
				return "Clique no centro da escada caracol" if _pontos.is_empty() else "Clique para o tamanho e onde ela começa (Esc cancela)"
			if _pontos.is_empty():
				return "Clique onde a escada começa (o pé) · Delete apaga a escada do mouse"
			return "Clique na curva ou na chegada · clique de novo no último ponto (ou Enter) termina · Esc cancela"
		"vazio":
			if _sob_comodo.is_empty():
				return "Clique num cômodo para tirar o piso (mezanino, pé-direito duplo)"
			return "Clique para pôr o piso de volta" if _sob_comodo.get("vazio", false) else "Clique para tirar o piso deste cômodo"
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
		if e.physical_keycode in [KEY_ENTER, KEY_KP_ENTER] and editor.modo == "escada":
			_terminar_escada()
			get_viewport().set_input_as_handled()
		elif e.physical_keycode in [KEY_DELETE, KEY_BACKSPACE] and editor.modo == "escada":
			if not _sob_escada.is_empty():
				editor.aplicar(EdicaoEscadas.apagar(editor.dados, editor.andar, String(_sob_escada.id)))
				_sob_escada = {}
			_ao_mover()
			get_viewport().set_input_as_handled()
		elif e.physical_keycode in [KEY_DELETE, KEY_BACKSPACE] and editor.modo == "pilar":
			var alvo := String(_sob_pilar.get("id", selecionado))
			if alvo != "":
				editor.aplicar(EdicaoAndares.apagar_pilar(editor.dados, editor.andar, alvo))
				if alvo == selecionado:
					selecionado = ""
				_sob_pilar = {}
			_ao_mover()
			get_viewport().set_input_as_handled()
		elif e.physical_keycode == KEY_ALT:
			_ao_mover()


func _ao_mover() -> void:
	var p = _ponto_local(mouse_tela)
	if p == null:
		return
	var A := _andar()
	_sob_pilar = {}
	_sob_comodo = {}
	_cursor = {}
	match editor.modo:
		"pilar":
			_cursor = Encaixe.calcular(p, A, _grade_local(), {
				"raio": _raio(), "na_grade": not Input.is_key_pressed(KEY_ALT), "subdiv": 2,
			})
			if _arrasto != "":
				_mover_ao_vivo(_cursor.p)
			else:
				_sob_pilar = EdicaoAndares.pilar_perto(A, p, _raio() * 0.5)
		"vazio":
			_sob_comodo = EdicaoAndares.comodo_em(A, p)
		"escada":
			_cursor = Encaixe.calcular(p, A, _grade_local(), {
				"raio": _raio(), "na_grade": not Input.is_key_pressed(KEY_ALT), "subdiv": 2,
				"de": _pontos[-1] if not _pontos.is_empty() else null, "angulo": Input.is_key_pressed(KEY_SHIFT),
			})
			_sob_escada = EdicaoEscadas.escada_em(A, p) if _pontos.is_empty() else {}
	_refazer_previa()


func _ao_apertar() -> void:
	match editor.modo:
		"pilar":
			if not _sob_pilar.is_empty():
				_arrasto = String(_sob_pilar.id)
				_arrasto_de = Vector2(float(_sob_pilar.p[0]), float(_sob_pilar.p[1]))
				_arrasto_vivo = _arrasto_de
				selecionado = _arrasto
			elif not _cursor.is_empty():
				var r := EdicaoAndares.por_pilar(editor.dados, editor.andar, _cursor.p, {"tam_m": tam_m, "forma": forma})
				editor.aplicar(r)
				selecionado = ""
		"vazio":
			var p = _ponto_local(mouse_tela)
			if p != null:
				editor.aplicar(EdicaoAndares.alternar_vazio(editor.dados, editor.andar, p))
		"escada":
			if _cursor.is_empty():
				return
			var c: Vector2 = _cursor.p
			if tipo_escada == "caracol":
				if _pontos.is_empty():
					_pontos = [c]
				else:
					editor.aplicar(EdicaoEscadas.por_caracol(editor.dados, editor.andar, _pontos[0], _opc_caracol(c)))
					_pontos = []
			elif not _pontos.is_empty() and c.distance_to(_pontos[-1]) < 0.05:
				_terminar_escada()
			else:
				_pontos.append(c)
	_ao_mover()


func _ao_soltar() -> void:
	if _arrasto != "":
		var id := _arrasto
		var fim := _arrasto_vivo
		_arrasto = ""
		_por_pilar(id, _arrasto_de)  # volta e entra no histórico como um passo só
		if fim.distance_to(_arrasto_de) > 1e-4:
			editor.aplicar(EdicaoAndares.mover_pilar(editor.dados, editor.andar, id, fim))
	_ao_mover()


## Escada em linha com os pontos clicados (precisa de pelo menos o pé e a chegada).
func _terminar_escada() -> void:
	if _pontos.size() >= 2:
		var opc := {"largura_m": largura_escada}
		if tipo_escada == "mao":
			opc.mao = true
		editor.aplicar(EdicaoEscadas.por_linha(editor.dados, editor.andar, _pontos, opc))
	_pontos = []
	_ao_mover()


## Caracol: o centro já clicado; o mouse dá o raio e onde ela começa.
func _opc_caracol(mouse: Vector2) -> Dictionary:
	var c: Vector2 = _pontos[0]
	var v := mouse - c
	var r := clampf(v.length(), 0.6, 4.0) if v.length() > 0.3 else largura_escada
	return {"raio_m": snappedf(r, 0.05), "inicio_graus": snappedf(rad_to_deg(v.angle()), 15.0) if v.length() > 0.3 else 0.0}


## A escada que está sendo desenhada, como ficaria na receita (para a prévia).
func escada_previa() -> Dictionary:
	if _pontos.is_empty() or _cursor.is_empty():
		return {}
	if tipo_escada == "caracol":
		var o := _opc_caracol(_cursor.p)
		return {"tipo": "caracol", "centro": [_pontos[0].x, _pontos[0].y], "raio_m": o.raio_m, "inicio_graus": o.inicio_graus, "giro_graus": EdicaoEscadas.GIRO_CARACOL}
	var lp: Array = []
	for p in _pontos + [_cursor.p]:
		if lp.is_empty() or Vector2(p).distance_to(Vector2(lp[-1][0], lp[-1][1])) > 0.05:
			lp.append([p.x, p.y])
	return {"tipo": "linha", "pontos": lp, "largura_m": largura_escada, "mao": tipo_escada == "mao"}


## Durante o arrasto o pilar anda direto na receita (sem histórico), só para ver.
func _mover_ao_vivo(p: Vector2) -> void:
	if p.distance_to(_arrasto_vivo) < 1e-4:
		return
	_por_pilar(_arrasto, p)
	_arrasto_vivo = p


func _por_pilar(id: String, p: Vector2) -> void:
	var op := Operacoes.muda(editor.dados, editor.andar + ["pilares", id], {"p": [snappedf(p.x, 0.0001), snappedf(p.y, 0.0001)]})
	if not op.is_empty() and Operacoes.aplicar(editor.dados, op, 1):
		editor.construtor.atualizar({"ops": [op]})


# ------------------------------------------------------------------ painel
## Tamanho e forma do pilar escolhido, ou {} se nenhum.
func pilar_selecionado() -> Dictionary:
	for pil in _andar().get("pilares", []):
		if String(pil.get("id", "")) == selecionado:
			return pil
	return {}


## Muda o pilar escolhido (um passo do histórico) e os próximos.
func mudar_pilar(campos: Dictionary) -> void:
	tam_m = float(campos.get("tam_m", tam_m))
	forma = String(campos.get("forma", forma))
	var pil := pilar_selecionado()
	if pil.is_empty():
		return
	var op := Operacoes.muda(editor.dados, editor.andar + ["pilares", selecionado], campos)
	if not op.is_empty():
		editor.aplicar({"ops": [op], "nome": "Mudar pilar", "andar": editor.andar, "junta": "pilar:%s:%s" % [selecionado, ",".join(campos.keys())]})


# ------------------------------------------------------------------ prévia
func _refazer_previa() -> void:
	if not _comecar_previa():
		return
	var A := _andar()
	match editor.modo:
		"pilar":
			if not _sob_pilar.is_empty() and _arrasto == "":
				_contorno(EdicaoAndares.contorno_pilar(_sob_pilar), CORES.trecho)
			elif not _cursor.is_empty() and _arrasto == "":
				var fantasma := {"p": [_cursor.p.x, _cursor.p.y], "tam_m": tam_m, "forma": forma}
				_contorno(EdicaoAndares.contorno_pilar(fantasma), Color(1, 1, 1, 0.85))
				_circulo(_cursor.p, 0.06, CORES.get(_cursor.tipo, Color.WHITE))
			var sel := pilar_selecionado()
			if not sel.is_empty():
				_contorno(EdicaoAndares.contorno_pilar(sel), CORES.angulo)
		"escada":
			for esc in A.get("escadas", []):
				var cor := CORES.apagar if not _sob_escada.is_empty() and String(_sob_escada.id) == String(esc.id) else Color(1, 1, 1, 0.35)
				for P in EdicaoEscadas.contorno(esc):
					_contorno(P, cor)
			if not _cursor.is_empty():
				_circulo(_cursor.p, 0.08, CORES.get(_cursor.tipo, Color.WHITE))
			var prev := escada_previa()
			if not prev.is_empty():
				var c := _construcao()
				var alt := EdicaoEscadas.altura(c, A, prev) if not c.is_empty() else 0.0
				var dgs := EdicaoEscadas.degraus(prev, alt)
				for P in EdicaoEscadas.contorno(prev):
					_contorno(P, Color(1, 1, 1, 0.9))
				for dg in dgs:
					if not dg.has("poligono"):
						_linha(dg.a, dg.b, Color(1, 1, 1, 0.4))
				var comp := Vetor2D.comprimento(EdicaoEscadas.linha(prev))
				var n := dgs.filter(func(x): return not x.has("poligono")).size()
				if prev.tipo == "caracol":
					medida = "%d degraus · raio %s m" % [n, _num(float(prev.raio_m))]
				else:
					# piso confortável: ~28 cm por degrau (escada de mão: bem menos)
					var ideal := n * (0.12 if prev.get("mao", false) else 0.28)
					medida = "%d degraus · %s m (bom: %s m)" % [n, _num(comp), _num(ideal)]
				_rotular(_cursor.p, medida)
		"vazio":
			for q in Planta.do_andar(A).comodos:
				if q.vazio:
					_hachurar(q.contorno, Color(0.45, 0.8, 1.0, 0.55))
			if not _sob_comodo.is_empty():
				var cor: Color = CORES.ok if _sob_comodo.vazio else CORES.apagar
				_contorno(_sob_comodo.contorno, cor)
				var area := absf(Vetor2D.area(_sob_comodo.contorno))
				medida = "%s  ·  %s m²" % ["sem piso" if _sob_comodo.vazio else "com piso", _num(area)]
				_rotular(Planta.ponto_interno(_sob_comodo.contorno), medida)
	_fechar_previa()


## Contorno com riscos diagonais: o cômodo sem piso.
func _hachurar(P: PackedVector2Array, cor: Color) -> void:
	_contorno(P, cor)
	var cx := Vetor2D.caixa(P)
	var passo := 0.6
	var k := cx.position.x + cx.position.y
	while k < cx.end.x + cx.end.y:
		var a := Vector2(k - cx.end.y, cx.end.y)
		var b := Vector2(k - cx.position.y, cx.position.y)
		for s in Geometry2D.clip_polyline_with_polygon(PackedVector2Array([a, b]), P):
			_linha(s[0], s[-1], cor)
		k += passo
