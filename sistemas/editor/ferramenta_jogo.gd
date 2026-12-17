class_name FerramentaJogo
extends FerramentaBase
## Modo Jogar (T): mexe no estado da partida, não na receita. Escolher token, ver o caminho, andar,
## abrir e fechar porta. O caminho e o bloqueio vêm de Caminho e Bloqueios; aqui só se pede e se mostra.
## Entrada: mouse e teclas. Saída: EstadoMesa mudado (e a receita só para pôr ou tirar token).
##
##   Clique no token: escolhe, e a tela passa a mostrar só o que ele vê (como no Foundry: o mestre vê
##   tudo sem token escolhido). Com um token escolhido, o mouse mostra o caminho e quantas casas custa;
##   clique na casa para andar. Clique numa porta: abre ou fecha.
##   N: põe um token na casa do mouse.  Delete: tira o token escolhido.  Esc: solta o token.
##   L: põe uma tocha na casa do mouse (a luz não passa parede nem porta fechada).
##   F: liga ou desliga "a visão segue o token escolhido" (desligado, o mestre vê tudo mesmo com token escolhido).

## Token escolhido. Com seguir_visao, a névoa passa a ser a dele (EditorCena.ver_como).
var escolhido := "":
	set(v):
		escolhido = v
		if seguir_visao and editor and editor.historico:
			editor.ver_como_token(v)
var seguir_visao := true
var caminho: Array[Vector2i] = []  ## caminho até a casa do mouse
var cotas: Array[float] = []  ## andar (m) de cada casa do caminho (muda nas escadas)

var _casa := Vector2i.ZERO  ## casa do mouse (grade do mundo)
var _tem_casa := false
var _porta := {}  ## porta debaixo do mouse: {id, trecho, d}
var _caminho_para := Vector2i(1 << 30, 0)  ## para não refazer o A* a cada movimento dentro da mesma casa


func modos() -> Array:
	return ["jogar"]


func cancelar() -> void:
	escolhido = ""
	caminho = []
	cotas = []
	_porta = {}
	_caminho_para = Vector2i(1 << 30, 0)


func dica() -> String:
	if not _porta.is_empty():
		return "Clique para %s a porta" % ("fechar" if editor.estado.porta_aberta(String(_porta.id)) else "abrir")
	if escolhido == "":
		if editor.estado.tokens.is_empty():
			return "N põe um token na casa do mouse"
		return "Clique num token para escolher (N põe outro)"
	return "Clique numa casa para andar · Esc solta (volta a ver tudo) · F %s · Delete tira o token" % ("para de seguir a visão dele" if seguir_visao else "segue a visão dele")


# ------------------------------------------------------------------ pedidos (também usados pelos testes)
## Anda com o token escolhido até a casa (no andar "cota"; NAN = o andar que se vê), se houver caminho.
## O caminho pode subir e descer escadas. Devolve true se andou.
func andar_ate(casa: Vector2i, cota := NAN) -> bool:
	if escolhido == "" or not editor.estado.tokens.has(escolhido):
		return false
	if is_nan(cota):
		cota = editor.altura_ativa()
	var outro := editor.estado.token_na_casa(editor.grade, casa, cota)
	if outro != "" and outro != escolhido:
		return false  # casa ocupada
	var r := _achar(casa, cota)
	if r.get("casas", []).size() < 2:
		return false
	editor.estado.por_token(escolhido, casa, r.casas, float(r.cotas[-1]), r.cotas)
	_caminho_para = Vector2i(1 << 30, 0)
	caminho = []
	cotas = []
	if seguir_visao:
		editor.ir_para_cota(float(r.cotas[-1]))  # subiu ou desceu: a vista acompanha
	return true


func _achar(casa: Vector2i, cota: float) -> Dictionary:
	var tk: Dictionary = editor.estado.tokens[escolhido]
	return Caminho.achar_andares(editor.bloqueios(), editor.grade, tk.casa, float(tk.cota), casa, cota, int(tk.tamanho))


## Põe um token novo na receita (entra no histórico) e já escolhe.
func por_token(casa: Vector2i) -> String:
	var cota := editor.altura_ativa()
	if editor.estado.token_na_casa(editor.grade, casa, cota) != "":
		return ""
	var id := Receita.novo_id(editor.dados, "k")
	var n: int = editor.dados.get("tokens_iniciais", []).size() + 1
	var item := {"id": id, "nome": "Token %d" % n, "casa": [casa.x, casa.y], "tamanho": 1}
	if cota > 0.01:
		item["cota_m"] = snappedf(cota, 0.01)
	if editor.aplicar({"ops": [Operacoes.cria(["tokens_iniciais"], item)], "nome": "Pôr token"}):
		escolhido = id
		return id
	return ""


## Põe uma tocha (luz da receita, entra no histórico) a 2 m do chão no meio da casa.
func por_tocha(casa: Vector2i) -> String:
	var c := editor.grade.centro(casa)
	var id := Receita.novo_id(editor.dados, "l")
	var y := snappedf(editor.altura_ativa() + 2.0, 0.01)
	var item := {"id": id, "tipo": "tocha", "pos": [snappedf(c.x, 0.001), y, snappedf(c.y, 0.001)], "alcance_m": 9, "cor": "#ffad5c", "energia": 2.2}
	if editor.aplicar({"ops": [Operacoes.cria(["luzes"], item)], "nome": "Pôr tocha"}):
		return id
	return ""


func tirar_token(id: String) -> void:
	var op := Operacoes.apaga(editor.dados, ["tokens_iniciais"], id)
	if not op.is_empty():
		editor.aplicar({"ops": [op], "nome": "Tirar token"})
	if escolhido == id:
		escolhido = ""
	caminho = []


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
				_ao_clicar()
			get_viewport().set_input_as_handled()
		else:
			_clique_direito(e)
	elif e is InputEventKey and e.pressed and not e.echo and not (e.ctrl_pressed or e.meta_pressed):
		match e.physical_keycode:
			KEY_N:
				if _tem_casa:
					por_token(_casa)
			KEY_DELETE, KEY_BACKSPACE:
				if escolhido != "":
					tirar_token(escolhido)
			KEY_L:
				if _tem_casa:
					por_tocha(_casa)
			KEY_F:
				seguir_visao = not seguir_visao
				editor.ver_como_token(escolhido if seguir_visao else "")
			_:
				return
		_ao_mover()
		get_viewport().set_input_as_handled()


func _ao_mover() -> void:
	var w = _ponto_mundo(mouse_tela)
	if w == null:
		return
	_casa = editor.grade.casa_de(w)
	_tem_casa = true
	var p = _ponto_local(mouse_tela)
	_porta = {}
	if p != null:
		# raio curto: clicar no meio da casa ao lado da porta tem que andar, não abrir a porta
		var ab := EdicaoParedes.abertura_perto(_andar(), p, minf(_raio(), editor.grade.lado_m * 0.3))
		if not ab.is_empty() and editor.estado.portas.has(String(ab.id)):
			_porta = ab
	if escolhido != "" and not editor.estado.tokens.has(escolhido):
		escolhido = ""
	if escolhido == "" or not _porta.is_empty():
		caminho = []
		cotas = []
	elif _casa != _caminho_para:
		var r := _achar(_casa, editor.altura_ativa())
		caminho.assign(r.get("casas", []))
		cotas.assign(r.get("cotas", []))
		_caminho_para = _casa
	_refazer_previa()


func _ao_clicar() -> void:
	_ao_mover()
	if not _porta.is_empty():
		editor.estado.alternar_porta(String(_porta.id))
		_caminho_para = Vector2i(1 << 30, 0)  # a porta mudou: o caminho pode mudar
	elif _tem_casa:
		var t := editor.estado.token_na_casa(editor.grade, _casa, editor.altura_ativa())
		if t != "":
			escolhido = "" if t == escolhido else t
			_caminho_para = Vector2i(1 << 30, 0)
		elif escolhido != "":
			andar_ate(_casa)
	_ao_mover()


# ------------------------------------------------------------------ prévia (desenhada no mundo, convertida para a construção)
func _refazer_previa() -> void:
	if not _comecar_previa():
		return
	var g := editor.grade
	var lado := g.lado_m
	if _tem_casa and _porta.is_empty():
		_casa_contorno(_casa, 1, Color(1, 1, 1, 0.5))
	if escolhido != "" and editor.estado.tokens.has(escolhido):
		var tk: Dictionary = editor.estado.tokens[escolhido]
		_casa_contorno(tk.casa, int(tk.tamanho), CORES.angulo)
		if caminho.size() >= 2:
			var meio := Vector2.ONE * lado * (int(tk.tamanho) - 1) * 0.5
			for i in range(1, caminho.size()):
				_linha(_local_de_mundo(g.centro(caminho[i - 1]) + meio), _local_de_mundo(g.centro(caminho[i]) + meio), CORES.ok)
			var n := Caminho.casas_andares(g, {"casas": caminho, "cotas": cotas})
			medida = "%d casas · %s m" % [n, _num(n * lado)]
			_rotular(_local_de_mundo(g.centro(caminho[-1]) + meio), medida)
		elif _tem_casa and _casa != tk.casa and _porta.is_empty() and editor.estado.token_na_casa(g, _casa, editor.altura_ativa()) == "":
			var c := _local_de_mundo(g.centro(_casa))
			var r := lado * 0.3
			_linha(c + Vector2(-r, -r), c + Vector2(r, r), CORES.nao)
			_linha(c + Vector2(-r, r), c + Vector2(r, -r), CORES.nao)
			medida = "Sem caminho até aqui"
	if not _porta.is_empty():
		_marcar_abertura(_andar(), String(_porta.trecho), float(_porta.d), _largura_da(_andar(), String(_porta.id)), CORES.trecho)
	_fechar_previa()


func _casa_contorno(casa: Vector2i, tamanho: int, cor: Color) -> void:
	var g := editor.grade
	var a := g.canto(casa)
	var t := g.lado_m * tamanho
	var P := PackedVector2Array()
	for q in [a, a + Vector2(t, 0), a + Vector2(t, t), a + Vector2(0, t)]:
		P.append(_local_de_mundo(q))
	_contorno(P, cor)
