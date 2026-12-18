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
##   M (Parede/Sala): alterna reta/curva. Parede curva: clique no começo, no fim e depois na curvatura.
##               Sala redonda: aperte no centro e solte no raio (4 quartos de círculo).
##   Mover: a parede escolhida ganha uma alça no meio; arrastar a alça curva a parede (Shift: de 0,25 em 0,25 m).
##   Shift: ângulo de 15 em 15°.   Alt: sem encaixe.
## As letras dos modos ficam no EditorCena (valem para todas as ferramentas).

var espessura_m := 0.2
var na_grade := true
var subdiv := 1  ## 1 = casa inteira, 2 = meia casa, 4 = quarto de casa
var material_a := "parede"
var material_b := "parede"
var perfil := "cheia"  ## "cheia", "meia", "guarda_corpo", "ameia" ou "balaustrada" (EdicaoAndares.PERFIS_BAIXOS)
var acabamentos: Array = []  ## tipos de EdicaoParedes.ACABAMENTOS das próximas paredes (cornija, embasamento...)
var selecionado := ""  ## parede escolhida no modo Mover (o painel muda a espessura dela)
var canto_escolhido := ""  ## nó (canto) escolhido no modo Mover: o painel arredonda ou chanfra
var canto_m := 1.0  ## quanto cortar de cada parede ao arredondar/chanfrar
var redonda_pelo_canto := false  ## sala redonda: false = aperta no centro e solta no raio; true = de canto a canto (o círculo dentro do quadrado)
var operacao_sala := "nova"  ## modo Sala: "nova", "somar" (junta com o cômodo que toca) ou "tirar" (corta dele)
var curva := false  ## M: parede curva (modo Parede) ou sala redonda (modo Sala)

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
var _fim: Variant = null  ## parede curva: o fim já escolhido (falta a curvatura)
var _puxar: Variant = null  ## parede reta: botão apertado no fim; arrastar puxa a alça e curva (jeito Illustrator)
var _puxar_fecha := false
var _puxar_t0 := 0  ## quando apertou (ms)
const PUXAR_MIN := 0.5  ## arrasto menor que isto (m) é clique: parede reta
const PUXAR_ESPERA_MS := 250  ## só curva depois de segurar o botão um pouquinho (clique rápido = reta)
var _alca := ""  ## parede cuja alça do meio está sendo arrastada
var _alca_f0 := 0.0
var _alca_f := 0.0


func modos() -> Array:
	return ["parede", "sala", "mover", "apagar"]


## Mantido para o painel e os testes: o mesmo que pedir ao editor.
func trocar_modo(novo: String) -> void:
	editor.trocar_modo(novo)


func cancelar() -> void:
	canto_escolhido = ""
	_inicio = null
	_fim = null
	_puxar = null
	_soltar_alca(false)
	selecionado = ""
	_cursor = {}
	_sob = {}
	_soltar_arrasto(false)


func dica() -> String:
	match modo:
		"parede":
			if curva:
				if _inicio == null:
					return "Parede curva: clique no começo (M volta para reta)"
				return "Clique no fim da parede curva" if _fim == null else "Mova para curvar e clique (Esc cancela)"
			if _puxar != null:
				return "Arraste para curvar (a alça mostra para onde a parede chega) · solte para fazer · Shift: de 0,25 em 0,25 m"
			return "Clique para começar a parede (M: curva)" if _inicio == null else "Clique no fim da parede · aperte e arraste para curvar · Esc termina"
		"sala":
			var junto: String = {"nova": "", "somar": " · SOMA com o cômodo que tocar (+)", "tirar": " · TIRA dos cômodos que tocar (−)"}[operacao_sala]
			if curva:
				if redonda_pelo_canto:
					return "Sala redonda: aperte num canto e solte no oposto (o círculo cabe no quadrado; M volta para retângulo)" + junto
				return "Sala redonda: aperte no centro e solte no raio (M volta para retângulo)" + junto
			return "Aperte num canto e solte no canto oposto (M: sala redonda)" + junto
		"mover":
			if _alca != "":
				return "Solte para curvar a parede (Shift: de 0,25 em 0,25 m; de volta ao meio fica reta)"
			if canto_escolhido != "":
				return "Canto escolhido: painel > Canto > Arredondar ou Chanfrar (tamanho ao lado) · Esc solta"
			if selecionado != "":
				return "Parede escolhida: arraste a alça do meio para curvar · painel muda espessura e tipo · Delete apaga"
			return "Arraste um canto (clique nele para arredondar/chanfrar) ou clique numa parede para escolher"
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
		elif e.physical_keycode == KEY_M and modo in ["parede", "sala"]:
			alternar_curva()
			get_viewport().set_input_as_handled()
		elif modo == "sala" and e.physical_keycode in [KEY_EQUAL, KEY_KP_ADD, KEY_MINUS, KEY_KP_SUBTRACT]:
			# + soma, − tira; a mesma tecla de novo volta para sala nova
			var op := "somar" if e.physical_keycode in [KEY_EQUAL, KEY_KP_ADD] else "tirar"
			operacao_sala = "nova" if operacao_sala == op else op
			_ao_mover()
			get_viewport().set_input_as_handled()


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
			if _alca != "":
				_curvar_ao_vivo(p)
			elif _arrasto != "":
				_cursor = _encaixar(p, null, _arrasto)
				_mover_ao_vivo(_cursor.p)
			else:
				_cursor = {}
				var al := _alca_perto(A, p, raio)
				if not al.is_empty():
					_sob = al
					_refazer_previa()
					return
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
			if curva:
				if _inicio == null:
					_inicio = p
				elif _fim == null:
					if p.distance_to(_inicio) > 0.2:
						_fim = p
				else:
					var o := _opcoes()
					o["curva_m"] = _flecha_do_mouse()
					var ds := _destino([_inicio, _fim], false)
					editor.aplicar(EdicaoParedes.desenhar(editor.dados, ds.cam, ds.pts[0], ds.pts[1], o))
					_fim = ds.pts[1]
					_inicio = _fim  # continua a linha do fim (Esc termina)
					_fim = null
				_ao_mover()
				return
			if _inicio == null:
				_inicio = p
			elif p.distance_to(_inicio) > 0.05:
				# a parede sai ao soltar: se arrastar, a alça curva o fim
				_puxar = p
				_puxar_fecha = _cursor.tipo == "no"
				_puxar_t0 = Time.get_ticks_msec()
		"sala":
			if not _cursor.is_empty():
				_inicio = _cursor.p
		"mover":
			if _sob.has("alca"):
				_alca = String(_sob.alca)
				_alca_f0 = float(_sob.f)
				_alca_f = _alca_f0
				selecionado = _alca
			elif _sob.has("p") and _sob.has("id"):
				_arrasto = _sob.id
				_arrasto_de = _sob.p
				_arrasto_vivo = _sob.p
			else:
				selecionado = String(_sob.get("trecho", ""))
				canto_escolhido = ""
		"apagar":
			_apagar_sob_mouse()
	_ao_mover()


func _ao_soltar() -> void:
	match modo:
		"parede":
			if _puxar != null and _inicio != null:
				var o := _opcoes()
				var f := _flecha_puxada()
				if absf(f) > 0.01:
					o["curva_m"] = f
				var ds := _destino([_inicio, _puxar], false)
				editor.aplicar(EdicaoParedes.desenhar(editor.dados, ds.cam, ds.pts[0], ds.pts[1], o))
				_inicio = null if _puxar_fecha else ds.pts[1]
			_puxar = null
		"sala":
			if _inicio != null and not _cursor.is_empty():
				var forma := _forma_redonda() if curva else {"tipo": "retangulo", "a": _inicio, "b": _cursor.p}
				var contorno: Array = []
				if curva:
					for i in 16:
						contorno.append(forma.c + Vector2.from_angle(TAU * i / 16.0) * float(forma.r))
				else:
					contorno = [forma.a, Vector2(forma.b.x, forma.a.y), forma.b, Vector2(forma.a.x, forma.b.y)]
				var ds := _destino(contorno + ([forma.c] if curva else [forma.a, forma.b]), true, contorno.size())
				var k := contorno.size()
				if curva:
					forma.c = ds.pts[k]
				else:
					forma.a = ds.pts[k]
					forma.b = ds.pts[k + 1]
				editor.aplicar(EdicaoParedes.sala_combinada(editor.dados, ds.cam, forma, operacao_sala, _opcoes()))
			_inicio = null
		"mover":
			_soltar_alca(true)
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


## Tipos de acabamento da parede escolhida, ou null se nenhuma.
func acabamentos_selecionados() -> Variant:
	for t in _andar().get("trechos", []):
		if String(t.id) == selecionado:
			var tipos: Array = []
			for ac in t.get("acabamentos", []):
				tipos.append(String(ac.get("tipo", "")))
			return tipos
	return null


## Liga ou desliga um acabamento: na parede escolhida (um passo do histórico) e nas próximas.
func alternar_acabamento(tipo: String, ligado: bool) -> void:
	if ligado and not acabamentos.has(tipo):
		acabamentos.append(tipo)
	elif not ligado:
		acabamentos.erase(tipo)
	var sel: Variant = acabamentos_selecionados()
	if sel == null or (sel as Array).has(tipo) == ligado:
		return
	var lista: Array = []
	for t in _andar().get("trechos", []):
		if String(t.id) == selecionado:
			for ac in t.get("acabamentos", []):
				if String(ac.get("tipo", "")) != tipo:
					lista.append(ac)
	if ligado:
		lista.append(EdicaoParedes.ACABAMENTOS[tipo].duplicate())
	var campo: Variant = null
	if not lista.is_empty():
		campo = lista
	editor.aplicar(EdicaoParedes.mudar_trecho(editor.dados, editor.andar, selecionado, {"acabamentos": campo}))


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
		canto_escolhido = ""
	elif aplicar:
		canto_escolhido = id  # clique sem arrastar: escolhe o canto
		selecionado = ""


func _por_no(id: String, p: Vector2) -> void:
	var op := Operacoes.muda(editor.dados, editor.andar + ["nos", id], {"p": [p.x, p.y]})
	if not op.is_empty() and Operacoes.aplicar(editor.dados, op, 1):
		editor.construtor.atualizar({"ops": [op]})


## Arredonda ("arco") ou chanfra ("chanfro") o canto escolhido.
func fazer_canto(tipo: String) -> bool:
	if canto_escolhido == "":
		return false
	var ok := editor.aplicar(EdicaoParedes.canto(editor.dados, editor.andar, canto_escolhido, canto_m, tipo))
	if ok:
		canto_escolhido = ""
	return ok


## Em que casa vai o desenho (pts no espaço da casa ativa; os n primeiros são o contorno que encosta):
## {cam, pts} com cam = andar de destino ([] = casa nova) e pts no espaço dele. Ver Construcoes.alvo.
func _destino(pts: Array, fechada: bool, n := -1) -> Dictionary:
	var x3 := _xf()
	var mundo: Array = pts.map(func(p: Vector2) -> Vector2:
		var w := x3 * Vector3(p.x, 0, p.y)
		return Vector2(w.x, w.z))
	var cam: Array = editor.andar
	if editor.nova_casa:
		cam = []
		editor.nova_casa = false  # vale para um desenho: o resto da linha já encosta nele
	elif not editor.travar_casa or editor.andar.size() < 4:
		cam = Construcoes.alvo(editor.dados, editor.andar, mundo.slice(0, n) if n >= 0 else mundo, fechada, x3.origin.y)
	if cam == editor.andar:
		return {"cam": cam, "pts": pts}
	var c = Receita.resolver(editor.dados, cam.slice(0, 2)) if cam.size() >= 2 else {}
	var inv: Transform2D = Construcoes.xf(c if typeof(c) == TYPE_DICTIONARY else {}).affine_inverse()
	return {"cam": cam, "pts": mundo.map(func(w: Vector2) -> Vector2: return inv * w)}


## A parede escolhida no Mover é um canto (arredondado ou chanfrado) que dá para tirar?
func pode_tirar_canto() -> bool:
	return selecionado != "" and EdicaoParedes.e_canto(_andar(), selecionado)


## Tira o arredondado/chanfro da parede escolhida: as vizinhas voltam a formar o canto.
func tirar_canto() -> bool:
	if not pode_tirar_canto():
		return false
	var ok := editor.aplicar(EdicaoParedes.tirar_canto(editor.dados, editor.andar, selecionado))
	if ok:
		selecionado = ""
	return ok


# ------------------------------------------------------------------ curvas
## M: parede reta/curva (modo Parede) e sala retângulo/redonda (modo Sala).
func alternar_curva() -> void:
	curva = not curva
	_inicio = null
	_fim = null
	_ao_mover()


## Flecha da parede curva sendo desenhada: o arco passa pelo mouse (Shift: de 0,25 em 0,25 m).
## Flecha da parede que está sendo puxada: a alça é o mouse (o fim chega andando na direção dela).
func _flecha_puxada() -> float:
	if _puxar == null or _inicio == null:
		return 0.0
	var p = _ponto_local(mouse_tela)
	if p == null:
		return 0.0
	var alca: Vector2 = p - _puxar
	if alca.length() < PUXAR_MIN or Time.get_ticks_msec() - _puxar_t0 < PUXAR_ESPERA_MS:
		return 0.0
	return _passo_flecha(Arco.flecha_pela_tangente(_inicio, _puxar, alca))


func _flecha_do_mouse() -> float:
	if _inicio == null or _fim == null:
		return 0.0
	var p = _ponto_local(mouse_tela)
	if p == null:
		return 0.0
	var f := Arco.flecha_por_ponto(_inicio, _fim, p)
	return _passo_flecha(f)


func _passo_flecha(f: float) -> float:
	if Input.is_key_pressed(KEY_SHIFT):
		f = snappedf(f, 0.25)
	return 0.0 if absf(f) < 0.05 else snappedf(f, 0.01)


## Raio da sala redonda: do centro até o mouse; com a grade, de meia em meia casa.
## A sala redonda que está sendo puxada: {"tipo": "circulo", "c", "r"} (pelo centro ou de canto a canto).
func _forma_redonda() -> Dictionary:
	if not redonda_pelo_canto or _cursor.is_empty():
		return {"tipo": "circulo", "c": _inicio, "r": _raio_redonda()}
	var a: Vector2 = _inicio
	var d: Vector2 = _cursor.p - a
	var lado := maxf(absf(d.x), absf(d.y))  # quadrado: o lado maior manda
	var sx := 1.0 if d.x >= 0.0 else -1.0
	var sy := 1.0 if d.y >= 0.0 else -1.0
	return {"tipo": "circulo", "c": a + Vector2(sx, sy) * lado * 0.5, "r": lado * 0.5}


func _raio_redonda() -> float:
	var p = _ponto_local(mouse_tela)  # o raio sai do mouse (o encaixe do ponto prenderia na grade)
	if _inicio == null or p == null:
		return 0.0
	var r: float = (p as Vector2).distance_to(_inicio)
	if na_grade and not Input.is_key_pressed(KEY_ALT):
		var meia := editor.grade.lado_m * 0.5
		r = maxf(meia, roundf(r / meia) * meia)
	return r


## A alça do meio da parede escolhida (ou da que está debaixo do mouse) perto de p: {alca, p, f} ou {}.
func _alca_perto(A: Dictionary, p: Vector2, raio: float) -> Dictionary:
	var nos := Planta.pontos(A)
	var candidatos: Array = []
	if selecionado != "":
		candidatos.append(selecionado)
	var t_mouse := EdicaoParedes.trecho_perto(A, p, raio)
	if not t_mouse.is_empty():
		candidatos.append(String(t_mouse.id))
	for id in candidatos:
		for t in A.get("trechos", []):
			if String(t.id) != id or not nos.has(String(t.de)) or not nos.has(String(t.para)):
				continue
			var f := float(t.get("curva_m", 0.0))
			var m := Arco.ponto(nos[String(t.de)], nos[String(t.para)], f, 0.5)
			if m.distance_to(p) <= raio * 0.8:
				return {"alca": id, "p": m, "f": f}
	return {}


## Durante o arrasto da alça a curva muda direto na receita (sem histórico); ao soltar entra como um passo.
func _curvar_ao_vivo(p: Vector2) -> void:
	var t := EdicaoParedes._trecho(_andar(), _alca)
	if t.is_empty():
		return
	var nos := Planta.pontos(_andar())
	var f := _passo_flecha(Arco.flecha_pela_alca(nos[String(t.de)], nos[String(t.para)], p))
	if is_equal_approx(f, _alca_f):
		return
	_alca_f = f
	_por_curva(_alca, f)


func _soltar_alca(aplicar: bool) -> void:
	if _alca == "":
		return
	var id := _alca
	var f := _alca_f
	_alca = ""
	_por_curva(id, _alca_f0)
	if aplicar and not is_equal_approx(f, _alca_f0):
		var r := EdicaoParedes.mudar_trecho(editor.dados, editor.andar, id, {"curva_m": _valor_curva(f)})
		r.nome = "Curvar parede"
		editor.aplicar(r)


func _por_curva(id: String, f: float) -> void:
	var op := Operacoes.muda(editor.dados, editor.andar + ["trechos", id], {"curva_m": _valor_curva(f)})
	if not op.is_empty() and Operacoes.aplicar(editor.dados, op, 1):
		editor.construtor.atualizar({"ops": [op]})


## Valor de curva_m na receita: null (tira o campo) quando a parede fica reta.
static func _valor_curva(f: float) -> Variant:
	if absf(f) < Arco.RETA:
		return null
	return f


## Curva (flecha, m) da parede escolhida, ou NAN se nenhuma.
func curva_selecionada() -> float:
	var t := EdicaoParedes._trecho(_andar(), selecionado)
	return NAN if t.is_empty() else float(t.get("curva_m", 0.0))


## Muda a curva da parede escolhida pelo painel (um passo do histórico).
func mudar_curva(f: float) -> void:
	if selecionado == "" or is_nan(curva_selecionada()) or is_equal_approx(curva_selecionada(), f):
		return
	var r := EdicaoParedes.mudar_trecho(editor.dados, editor.andar, selecionado, {"curva_m": _valor_curva(snappedf(f, 0.01))})
	r["junta"] = "curva:" + selecionado
	r.nome = "Curvar parede"
	editor.aplicar(r)


# ------------------------------------------------------------------ pontos
func _opcoes() -> Dictionary:
	var o := {"espessura_m": espessura_m, "material_a": material_a, "material_b": material_b, "perfil": perfil}
	if not acabamentos.is_empty():
		var lista: Array = []
		for tipo in acabamentos:
			lista.append(EdicaoParedes.ACABAMENTOS[tipo].duplicate())
		o["acabamentos"] = lista
	return o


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
## Cor da prévia da sala: branca (nova), verde (soma) ou vermelha (tira).
func _cor_sala() -> Color:
	match operacao_sala:
		"somar":
			return Color(0.45, 1.0, 0.5, 0.95)
		"tirar":
			return Color(1.0, 0.4, 0.35, 0.95)
	return Color(1, 1, 1, 0.9)


func _refazer_previa() -> void:
	if not _comecar_previa():
		return
	var lado := editor.grade.lado_m
	var h := espessura_m * 0.5
	if not _cursor.is_empty():
		var c: Vector2 = _cursor.p
		_circulo(c, 0.12, CORES.get(_cursor.tipo, Color.WHITE))
		if _inicio != null and modo == "parede" and _puxar != null:
			var a3: Vector2 = _inicio
			var b3: Vector2 = _puxar
			var f3 := _flecha_puxada()
			_marcar_arco(a3, b3, f3, h, Color(1, 1, 1, 0.9))
			var pm = _ponto_local(mouse_tela)
			if pm != null and absf(f3) > 0.0:
				var alca: Vector2 = pm - b3
				_linha(b3 - alca, b3 + alca, CORES.angulo)  # a alça, dos dois lados (como no Illustrator)
				_circulo(b3 + alca, 0.08, CORES.angulo)
			medida = "%s m  ·  curva %s m" % [_num(Arco.comprimento(a3, b3, f3)), _num(absf(f3))]
			_rotular(Arco.ponto(a3, b3, f3, 0.5), medida)
		elif _inicio != null and modo == "parede" and curva and _fim != null:
			var a2: Vector2 = _inicio
			var b2: Vector2 = _fim
			var f := _flecha_do_mouse()
			_marcar_arco(a2, b2, f, h, Color(1, 1, 1, 0.9))
			medida = "%s m  ·  curva %s m" % [_num(Arco.comprimento(a2, b2, f)), _num(absf(f))]
			_rotular(Arco.ponto(a2, b2, f, 0.5), medida)
		elif _inicio != null and modo == "sala" and curva:
			var fr := _forma_redonda()
			var rr := float(fr.r)
			var cc: Vector2 = fr.c
			_circulo(cc, rr, _cor_sala())
			_circulo(cc, 0.08, CORES.angulo)
			if redonda_pelo_canto:
				_contorno(PackedVector2Array([cc + Vector2(-rr, -rr), cc + Vector2(rr, -rr), cc + Vector2(rr, rr), cc + Vector2(-rr, rr)]), Color(1, 1, 1, 0.3))
			medida = "raio %s m  ·  %s casas de diâmetro" % [_num(rr), _num(rr * 2.0 / lado)]
			_rotular(cc, medida)
		elif _inicio != null and modo == "parede":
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
			_contorno(PackedVector2Array([a, Vector2(c.x, a.y), c, Vector2(a.x, c.y)]), _cor_sala())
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
	if canto_escolhido != "" and Planta.pontos(A).has(canto_escolhido):
		_circulo(Planta.pontos(A)[canto_escolhido], 0.22, CORES.angulo)
	if modo == "mover":
		# alças do meio: da parede escolhida e da que está debaixo do mouse
		var nos := Planta.pontos(A)
		for id in [selecionado, String(_sob.get("trecho", _sob.get("alca", "")))]:
			var t := EdicaoParedes._trecho(A, String(id))
			if not t.is_empty() and nos.has(String(t.de)) and nos.has(String(t.para)):
				var m := Arco.ponto(nos[String(t.de)], nos[String(t.para)], float(t.get("curva_m", 0.0)), 0.5)
				_circulo(m, 0.15, CORES.ok if (_sob.has("alca") or _alca != "") else CORES.angulo)
	if _sob.has("p") and not _sob.has("alca"):
		_circulo(_sob.p, 0.2, CORES.no)
	_fechar_previa()
