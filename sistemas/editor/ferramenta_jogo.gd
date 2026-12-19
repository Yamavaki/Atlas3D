class_name FerramentaJogo
extends FerramentaBase
## Modo Jogar (T): mexe no estado da partida, não na receita. Escolher token, ver o caminho, andar,
## abrir e fechar porta. O caminho e o bloqueio vêm de Caminho e Bloqueios; aqui só se pede e se mostra.
## Entrada: mouse e teclas. Saída: EstadoMesa mudado (e a receita só para pôr ou tirar token).
##
##   Clique no token: escolhe, e a tela passa a mostrar só o que ele vê (como no Foundry: o mestre vê
##   tudo sem token escolhido). Com um token escolhido, o mouse mostra o caminho e quantas casas custa;
##   clique na casa para andar. Clique numa porta: abre ou fecha. Clique na escada: sobe por ela (ou
##   desce, se o token está em cima); o token sai dela onde dá (reto ou pelo lado).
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
var _porta := {}  ## porta debaixo do mouse (de qualquer casa): {id, trecho, d, t, largura, casa, cota}
var _caminho_para := Vector2i(1 << 30, 0)  ## para não refazer o A* a cada movimento dentro da mesma casa
var _cota := NAN  ## andar (m) da casa do mouse: o que se vê, ou a outra ponta da escada debaixo do mouse
var _cota_para := NAN
var _escada := ""  ## id da escada debaixo do mouse
const LIMITE_PREVIA := 8000  ## casas visitadas pelo A* da prévia do mouse
const MARCA_MOUSE := Color(1, 1, 1, 0.45)  ## casa debaixo do mouse (pintada na grade do chão)
const MARCA_CAMINHO := Color(0.45, 1.0, 0.55, 0.22)  ## casas por onde o token passa
const PREVIA_US := 8000.0  ## a prévia do caminho não leva mais que isso (sem resposta: não mostra caminho)
const REGIAO_US := 1500.0  ## microssegundos por quadro para conhecer a região do token (_preparar_regiao)
const CLIQUE_US := 40000.0  ## o A* do clique não leva mais que isso (mapa grande, lugar sem caminho)
const PREVIA_MS := 60  ## intervalo mínimo entre dois A* da prévia (mouse correndo pelo mapa não trava)
var _ultima_previa_ms := -100000
var _previa_pendente := false
## A prévia do caminho (A*) e a região do token rodam em outro núcleo (WorkerThreadPool): o quadro não
## espera. Enquanto uma conta roda, a linha principal não toca na Superficies (os pedaços dela são feitos
## aos poucos e não aguentam duas threads); quem precisa dela na hora (o clique) espera a conta acabar.
## false = tudo na hora, na linha principal (fotos e medidas que leem o caminho logo depois do mouse).
var em_outro_nucleo := true
const PREVIA_NUCLEO_US := 30000.0  ## em outro núcleo a prévia pode procurar mais longe sem travar
const REGIAO_NUCLEO_US := 4000.0  ## região por conta em outro núcleo
var _tarefa := -1
var _tarefa_r := {}
var _pedido := []  ## [casa, cota] (do mouse, antes de ajustar) da última prévia pedida
var _incerto := false  ## a última prévia parou antes de saber (tempo/limite): não mostra "sem caminho"
const PASSOS_TERRENO := 3  ## pedaços da linha do caminho entre duas casas no relevo
const PASSOS_TELHADO := 6  ## pedaços da linha do caminho entre duas casas em cima do telhado


func modos() -> Array:
	return ["jogar"]


func cancelar() -> void:
	escolhido = ""
	caminho = []
	cotas = []
	_porta = {}
	_caminho_para = Vector2i(1 << 30, 0)
	_pedido = []


func dica() -> String:
	if not _porta.is_empty():
		return "Clique para %s a porta" % ("fechar" if editor.estado.porta_aberta(String(_porta.id)) else "abrir")
	if escolhido == "":
		if editor.estado.tokens.is_empty():
			return "N põe um token na casa do mouse"
		return "Clique num token para escolher (N põe outro)"
	return "Clique numa casa para andar · Shift+clique leva direto · Esc solta (volta a ver tudo) · F %s · Delete tira o token" % ("para de seguir a visão dele" if seguir_visao else "segue a visão dele")


# ------------------------------------------------------------------ pedidos (também usados pelos testes)
## Anda com o token escolhido até a casa (no andar "cota"; NAN = o andar que se vê), se houver caminho.
## O caminho pode subir e descer escadas. Devolve true se andou.
func andar_ate(casa: Vector2i, cota := NAN) -> bool:
	if escolhido == "" or not editor.estado.tokens.has(escolhido):
		return false
	_esperar_conta()
	if is_nan(cota):
		cota = editor.altura_ativa()
	# mirou num chão que não se alcança (o telhado visto de fora): vai para o chão dessa casa que se alcança
	# (se a região do token já é conhecida; o clique nunca espera ela: num mapa grande seriam segundos)
	# a prévia do mouse já achou este caminho (em outro núcleo, com a altura já acertada): o clique não
	# refaz as contas
	var r := _previa_para(casa, cota)
	if r.is_empty() and casa == _casa and is_equal_approx(cota, _cota):
		_alvo_alcancavel()
		cota = _cota
	var outro := editor.estado.token_na_casa(editor.grade, casa, cota)
	if outro != "" and outro != escolhido:
		return false  # casa ocupada
	if r.is_empty():
		r = _achar(casa, cota)
	if r.get("casas", []).size() < 2:
		return false
	# o fim pode ser outra casa: clicar no chão embaixo da escada leva ao degrau de cima dela
	editor.estado.por_token(escolhido, r.casas[-1], r.casas, float(r.cotas[-1]), r.cotas)
	_caminho_para = Vector2i(1 << 30, 0)
	_pedido = []
	caminho = []
	cotas = []
	if seguir_visao:  # subiu ou desceu: a vista acompanha (em cima do telhado: o "andar" do telhado)
		var fim: Vector2 = editor.grade.centro(r.casas[-1])
		var bl := editor.bloqueios()
		var h := float(r.cotas[-1])
		# parou no meio da escada: a vista fica no andar de baixo dela (de onde se vê e se clica a escada
		# inteira); só passa para o de cima quando chega lá
		var no_andar := bl.niveis().any(func(n): return absf(float(n) - h) < 0.05)
		editor.ir_para_cota(bl.andar_do_token(fim, h) if no_andar or bl.no_telhado(fim, h) else bl.andar_sob(h))
		if bl.no_telhado(fim, float(r.cotas[-1])):
			editor.ir_para_telhado()
	return true


## Alcance da visão (m) do token escolhido: o campo visao_m dele na receita (sem campo: o padrão da
## CamadaVisao). NAN sem token escolhido.
func visao_do_escolhido() -> float:
	for t in editor.dados.get("tokens_iniciais", []):
		if String(t.get("id", "")) == escolhido and escolhido != "":
			return float(t.get("visao_m", CamadaVisao.VISAO_PADRAO_M))
	return NAN


## Muda o alcance da visão do token escolhido (entra no Desfazer e no arquivo).
func mudar_visao(metros: float) -> bool:
	if escolhido == "" or is_nan(visao_do_escolhido()):
		return false
	var op := Operacoes.muda(editor.dados, ["tokens_iniciais", escolhido], {"visao_m": snappedf(clampf(metros, 1.0, 500.0), 0.5)})
	return not op.is_empty() and editor.aplicar({"ops": [op], "nome": "Visão do token"})


## O mestre leva o token escolhido direto para a casa (sem caminho: Shift+clique). Serve para tirar
## token preso (fora do andar, em cima do nada) e para pôr onde quiser.
func levar_token(casa: Vector2i, cota: float) -> bool:
	if escolhido == "" or not editor.estado.tokens.has(escolhido):
		return false
	var outro := editor.estado.token_na_casa(editor.grade, casa, cota)
	if outro != "" and outro != escolhido:
		return false
	editor.estado.por_token(escolhido, casa, [casa], cota, [cota])
	caminho = []
	cotas = []
	return true


## limite: casas que o A* visita. A prévia do mouse usa LIMITE_PREVIA (lugar sem caminho, como o outro lado
## do rio, não trava a tela); o clique procura tudo.
## limite_us: quanto o A* pode levar (sem a região conhecida, um lugar sem caminho faria o A* andar o mapa
## inteiro). Com a região conhecida, "sem caminho" sai na hora. O clique espera no máximo CLIQUE_US.
func _achar(casa: Vector2i, cota: float, limite := 40000, limite_us := CLIQUE_US) -> Dictionary:
	var tk: Dictionary = editor.estado.tokens[escolhido]
	return Caminho.achar_andares(editor.bloqueios(), editor.grade, tk.casa, float(tk.cota), casa, cota, int(tk.tamanho), limite, limite_us)


## O mouse está numa casa com vários chãos (chão da casa, telhado) e o apontado não se alcança andando
## (o telhado alto, visto de fora): o alvo vira o chão dessa casa que se alcança, o mais perto na altura.
## Só quando a região do token já é conhecida (senão fica como está).
func _alvo_alcancavel() -> void:
	if escolhido == "" or not editor.estado.tokens.has(escolhido):
		return
	var tk: Dictionary = editor.estado.tokens[escolhido]
	var s := Caminho.superficies(editor.bloqueios(), editor.grade)
	var ini := s.no_em(tk.casa, float(tk.cota), Caminho.ALCANCE)
	var fim := Caminho.destino(s, _casa, _cota)
	if fim != Superficies.SEM and s.ligados_se_souber(ini, fim) != 0:
		return
	var lista := s.chaos(_casa)
	var melhor := NAN
	for i in lista.size():
		var y := float(lista[i].y)
		if s.ligados_se_souber(ini, Vector3i(_casa.x, _casa.y, i)) == 1 and (is_nan(melhor) or absf(y - _cota) < absf(melhor - _cota)):
			melhor = y
	if not is_nan(melhor):
		_cota = melhor
		_escada = ""


## Põe um token novo na receita (entra no histórico) e já escolhe. cota: NAN = o andar que se vê
## (em cima do telhado: a altura do telhado na casa).
func por_token(casa: Vector2i, cota := NAN) -> String:
	if is_nan(cota):
		cota = editor.altura_ativa()
	if editor.estado.token_na_casa(editor.grade, casa, cota) != "":
		return ""
	var id := Receita.novo_id(editor.dados, "k")
	var n: int = editor.dados.get("tokens_iniciais", []).size() + 1
	var item := {"id": id, "nome": "Token %d" % n, "casa": [casa.x, casa.y], "tamanho": 1}
	if absf(cota) > 0.01:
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
				_ao_clicar((e as InputEventMouseButton).shift_pressed)
			get_viewport().set_input_as_handled()
		else:
			_clique_direito(e)
	elif e is InputEventKey and e.pressed and not e.echo and not (e.ctrl_pressed or e.meta_pressed):
		match e.physical_keycode:
			KEY_N:
				if _tem_casa:
					por_token(_casa, _cota)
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
	_cota = editor.altura_ativa()
	_escada = ""
	var olhar_porta := true  # no degrau ou no telhado o clique é para andar
	_porta = {}
	var esc := alvo_escada(mouse_tela)
	if not esc.is_empty():
		# mouse em cima de um degrau: o alvo é aquele degrau
		_casa = esc.casa
		_cota = esc.cota
		_escada = esc.id
		olhar_porta = false
	else:
		var tl := alvo_telhado(mouse_tela)
		var pz := {} if not tl.is_empty() else alvo_piso(mouse_tela)
		if not tl.is_empty():  # mouse em cima do telhado (que aparece): anda em cima dele
			_casa = tl.casa
			_cota = tl.cota
			olhar_porta = false
		elif not pz.is_empty():
			# piso de um andar que aparece (o de cima de um sobrado cortado, outra casa com outra base)
			_casa = pz.casa
			_cota = pz.cota
		elif not editor.bloqueios().tem_piso(w, _cota):
			# mapa com relevo, mouse fora do piso do andar que se vê: o alvo é o chão debaixo do mouse
			var alvo_chao := alvo_terreno(mouse_tela)
			if not alvo_chao.is_empty():
				_casa = alvo_chao.casa
				_cota = alvo_chao.cota
	if olhar_porta:
		_porta = porta_no_raio(mouse_tela)
	if escolhido != "" and not editor.estado.tokens.has(escolhido):
		escolhido = ""
	if em_outro_nucleo:
		if escolhido == "" or not _porta.is_empty():
			caminho = []
			cotas = []
			_pedido = []
		elif _pedido != [_casa, _cota]:
			_previa_pendente = true  # a conta vai para outro núcleo no _process
	elif _escada == "":
		_alvo_alcancavel()
	if em_outro_nucleo:
		_refazer_previa()
		return
	if escolhido == "" or not _porta.is_empty():
		caminho = []
		cotas = []
	elif _casa != _caminho_para or not is_equal_approx(_cota, _cota_para):
		# o A* no mapa grande custa alguns ms: no máximo um a cada PREVIA_MS (o resto fica para o _process)
		if Time.get_ticks_msec() - _ultima_previa_ms >= PREVIA_MS:
			_achar_previa()
		else:
			_previa_pendente = true
	_refazer_previa()


## Porta (de qualquer casa, num andar que aparece) que o raio do mouse atravessa; a mais perto da câmera.
func porta_no_raio(tela: Vector2) -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	if cam == null or editor.estado == null or editor.estado.portas.is_empty():
		return {}
	var o := cam.project_ray_origin(tela)
	var dir := cam.project_ray_normal(tela)
	var melhor := {}
	var t_min := INF
	var raio_chao := minf(_raio(), editor.grade.lado_m * 0.3)
	for c: Dictionary in editor.raio_casas().cruzadas(o, dir):
		var cid := String(c.get("id", ""))
		var topo: float = editor.construtor.andar_de_cima_visivel(cid) if editor.construtor else NAN
		var inv := Construcoes.xf3d(c).affine_inverse()
		var lo := inv * o
		var ld := inv.basis * dir
		for A in c.get("andares", []):
			var cota := float(A.get("cota_m", 0.0))
			if not is_nan(topo) and Construcoes.base(c) + cota > topo + 0.01:
				continue  # andar cortado (não aparece)
			# a folha de verdade (aberta: o vão fica livre para clicar dentro); sem folha na cena (testes sem
			# malha) ou fechada vista de cima, o vão no plano da parede e o piso junto dela
			var fechadas := {}
			for ab0 in A.get("aberturas", []):
				var id0 := String(ab0.get("id", ""))
				if not editor.estado.portas.has(id0):
					continue
				if editor.construtor and editor.construtor.porta_cortada(id0):
					continue  # parede rebaixada para ver dentro: a porta não aparece, não se clica
				var tf := editor.construtor.folha_no_raio(id0, o, dir) if editor.construtor else INF
				if tf < t_min:
					t_min = tf
					melhor = _porta_achada(EdicaoParedes.abertura_no_raio(A, lo - Vector3(0, cota, 0), ld, {id0: true}, INF), ab0, tf, cid, A)
				elif tf == INF and not editor.estado.porta_aberta(id0):
					fechadas[id0] = true
			if fechadas.is_empty():
				continue
			var ab := EdicaoParedes.abertura_no_raio(A, lo - Vector3(0, cota, 0), ld, fechadas, raio_chao)
			if not ab.is_empty() and float(ab.t) < t_min:
				t_min = float(ab.t)
				ab["casa"] = cid
				ab["andar"] = String(A.get("id", ""))
				melhor = ab
	return melhor


## A porta achada pela folha: os dados do vão (trecho, d, largura) e onde o raio bateu.
func _porta_achada(vao: Dictionary, ab: Dictionary, t: float, cid: String, A: Dictionary) -> Dictionary:
	var r := vao.duplicate()
	r["id"] = String(ab.get("id", ""))
	r["trecho"] = String(ab.get("trecho", ""))
	r["d"] = float(ab.get("d", 0.0))
	r["largura"] = float(ab.get("largura_m", 1.0))
	r["t"] = t
	r["casa"] = cid
	r["andar"] = String(A.get("id", ""))
	return r


## Contorno da porta p (de qualquer casa) na prévia, que fica no espaço da casa ativa.
func _marcar_porta(p: Dictionary) -> void:
	var c = Receita.resolver(editor.dados, ["construcoes", String(p.casa)])
	if typeof(c) != TYPE_DICTIONARY:
		return
	var A = Receita.resolver(editor.dados, ["construcoes", String(p.casa), "andares", String(p.andar)])
	if typeof(A) != TYPE_DICTIONARY:
		return
	var nos := Planta.pontos(A)
	var trc := EdicaoParedes._trecho(A, String(p.trecho))
	if trc.is_empty() or not nos.has(String(trc.de)) or not nos.has(String(trc.para)):
		return
	var a: Vector2 = nos[String(trc.de)]
	var b: Vector2 = nos[String(trc.para)]
	var f := float(trc.get("curva_m", 0.0))
	var dd := float(p.d)
	var L := Arco.comprimento(a, b, f)
	var u := Arco.tangente(a, b, f, 0.0 if L < 1e-6 else dd / L)
	var n := Vector2(-u.y, u.x) * (float(trc.get("espessura_m", 0.2)) * 0.5 + 0.06)
	var m := u * float(p.largura) * 0.5
	var meio := Arco.ponto_na_distancia(a, b, f, dd)
	var y := Construcoes.cota_mundo(c, A) + 0.03
	var de_casa := Construcoes.xf3d(c)
	var para_ativa := _previa.global_transform.affine_inverse()
	var P: Array = []
	for q in [meio - m + n, meio + m + n, meio + m - n, meio - m - n]:
		var w := para_ativa * (de_casa * Vector3(q.x, 0, q.y))
		P.append(Vector2(w.x, w.z))
	for i in 4:
		_linha_y(P[i], P[(i + 1) % 4], y, y, CORES.trecho)
	# contorno da folha nas duas faces da parede (como no BG3: a porta inteira fica marcada) e o nome
	var baixo := y + float(p.get("peitoril", 0.0))
	var alto := baixo + float(p.get("altura", 2.1))
	var folhas: Array = editor.construtor.folhas_da_porta(String(p.id)) if editor.construtor else []
	if folhas.is_empty():
		for face in [[0, 1], [3, 2]]:
			var a0: Vector2 = P[face[0]]
			var a1: Vector2 = P[face[1]]
			_linha_y(a0, a0, baixo, alto, CORES.trecho)
			_linha_y(a1, a1, baixo, alto, CORES.trecho)
			_linha_y(a0, a1, alto, alto, CORES.trecho)
	for fc in folhas:
		_caixa_y(fc[0], fc[1], para_ativa, CORES.trecho)  # a folha onde ela está (aberta, fechada ou girando)
	var aberta := editor.estado.porta_aberta(String(p.id))
	_rotular((P[0] + P[2]) * 0.5, "Porta · clique para %s" % ("fechar" if aberta else "abrir"), alto)


## As 12 arestas de uma caixa do mundo (meio xf, tamanho tam) na prévia (para_ativa: mundo -> prévia).
func _caixa_y(xf: Transform3D, tam: Vector3, para_ativa: Transform3D, cor: Color) -> void:
	var h := tam * 0.5
	var v: Array = []
	for k in 8:
		var w := xf * Vector3(h.x * (1 if k & 1 else -1), h.y * (1 if k & 2 else -1), h.z * (1 if k & 4 else -1))
		v.append(w)
	for par in [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]:
		var a: Vector3 = v[par[0]]
		var b: Vector3 = v[par[1]]
		var la := para_ativa * a
		var lb := para_ativa * b
		_linha_y(Vector2(la.x, la.z), Vector2(lb.x, lb.z), a.y - 0.05, b.y - 0.05, cor)


## O caminho da prévia, se ela foi para esta casa e altura e começa onde o token está; {} se não.
func _previa_para(casa: Vector2i, cota: float) -> Dictionary:
	if caminho.size() < 2 or cotas.size() != caminho.size() or casa != _caminho_para or not is_equal_approx(cota, _cota_para):
		return {}
	var tk: Dictionary = editor.estado.tokens[escolhido]
	if caminho[0] != tk.casa or absf(cotas[0] - float(tk.cota)) > 0.05:
		return {}
	return {"casas": caminho.duplicate(), "cotas": cotas.duplicate()}


## A prévia já respondeu para a casa debaixo do mouse (enquanto a conta roda, nada de "sem caminho").
func _pedido_respondido() -> bool:
	return _caminho_para == _casa


func _achar_previa() -> void:
	_ultima_previa_ms = Time.get_ticks_msec()
	_previa_pendente = false
	var r := _achar(_casa, _cota, LIMITE_PREVIA, PREVIA_US)
	_incerto = Caminho.parou_no_tempo
	caminho.assign(r.get("casas", []))
	cotas.assign(r.get("cotas", []))
	_caminho_para = _casa
	_cota_para = _cota


## A escada debaixo do mouse (o raio da câmera bate num degrau ou patamar de um andar que aparece):
## {id, casa, cota} do degrau clicado (a casa da escada mais perto, na altura do degrau): o token anda
## degrau por degrau só até ali (sem token escolhido: serve para escolher o token que está no degrau).
## {} se não há escada debaixo do mouse.
func alvo_escada(tela: Vector2) -> Dictionary:
	if editor.estado == null:
		return {}
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return {}
	var o := cam.project_ray_origin(tela)
	var d := cam.project_ray_normal(tela)
	var melhor := INF
	var id := ""
	var ponto := Vector2.ZERO  # onde o raio bateu no degrau (mundo)
	for c in editor.dados.get("construcoes", []):
		var xf := Construcoes.xf3d(c)
		var inv := xf.affine_inverse()
		var ol := inv * o
		var dl := inv.basis * d
		if absf(dl.y) < 1e-6:
			continue
		var corte := editor.construtor.corte_de(String(c.get("id", ""))) if editor.construtor else INF
		for a in c.get("andares", []):
			var cota := float(a.get("cota_m", 0))
			if Construcoes.cota_mundo(c, a) > corte + ConstrutorMapa.FOLGA_CORTE:
				continue  # andar cortado: a escada dele não aparece
			for e in a.get("escadas", []):
				for dg in EdicaoEscadas.degraus(e, EdicaoEscadas.altura(c, a, e)):
					var t := (cota + float(dg.y1) - ol.y) / dl.y
					if t <= 0.0 or t >= melhor:
						continue
					var q := Vector2(ol.x + dl.x * t, ol.z + dl.z * t)
					var P: PackedVector2Array = dg.poligono if dg.has("poligono") else PackedVector2Array([dg.a, dg.b, dg.c, dg.d])
					if Geometry2D.is_point_in_polygon(q, P):
						melhor = t
						id = String(e.get("id", ""))
						var w := xf * Vector3(q.x, 0, q.y)
						ponto = Vector2(w.x, w.z)
	if id == "":
		return {}
	var bl := editor.bloqueios()
	for lg in bl.ligacoes:
		if String(lg.id) != id:
			continue
		# o degrau clicado: a casa da escada mais perto de onde o raio bateu (anda só até ali)
		var g := editor.grade
		var alvo := {}
		var dist := INF
		for dg in Caminho.casas_da_escada(g, lg):
			var dd := ponto.distance_to(g.centro(dg.casa))
			if dd < dist:
				dist = dd
				alvo = {"id": id, "casa": dg.casa, "cota": float(dg.cota)}
		return alvo
	return {}


## O terreno debaixo do mouse (mapa com relevo): {casa, cota (altura do chão no meio da casa)}; {} sem
## terreno, se o raio não bate nele ou se ali não dá para ficar (água funda, debaixo de casa).
func alvo_terreno(tela: Vector2) -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	var bl := editor.bloqueios()
	if cam == null or bl.terreno == null:
		return {}
	var hit = bl.terreno.raio(cam.project_ray_origin(tela), cam.project_ray_normal(tela))
	if hit == null:
		return {}
	var casa := editor.grade.casa_de(Vector2(hit.x, hit.z))
	var c := editor.grade.centro(casa)
	if not bl.terreno_andavel(c):
		return {}
	return {"casa": casa, "cota": bl.chao_em(c)}


## O piso que o raio do mouse acerta primeiro, entre os andares que aparecem das casas que ele cruza (casa
## inteira, com telhado, não conta: o raio passaria pela parede): {casa, cota}; {} se nenhum, ou se o
## terreno vem antes. Sem isto o clique usava o plano do andar ativo e caía no térreo.
func alvo_piso(tela: Vector2) -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	if cam == null or editor.construtor == null:
		return {}
	var o := cam.project_ray_origin(tela)
	var d := cam.project_ray_normal(tela)
	if d.y > -1e-4:
		return {}
	var bl := editor.bloqueios()
	var melhor := {}
	var t_min := INF
	if bl.terreno != null:
		var hit = bl.terreno.raio(o, d)
		if hit != null:
			t_min = (hit as Vector3).distance_to(o)
	for c: Dictionary in editor.raio_casas().cruzadas(o, d):
		var topo: float = editor.construtor.andar_de_cima_visivel(String(c.get("id", "")))
		if is_nan(topo):
			continue  # casa inteira: os pisos ficam escondidos atrás das paredes e do telhado
		for A in c.get("andares", []):
			var y := Construcoes.cota_mundo(c, A)
			if y > topo + 0.01:
				continue  # andar cortado
			var t := (y - o.y) / d.y
			if t <= 0.0 or t >= t_min:
				continue
			var q := o + d * t
			var w := Vector2(q.x, q.z)
			if bl.tem_piso(w, y):
				t_min = t
				melhor = {"casa": editor.grade.casa_de(w), "cota": y}
	var tp := bl.topo_no_raio(o, d, t_min, _topo_cortado.bind(bl))
	if not tp.is_empty():
		var q: Vector3 = o + d * float(tp.t)
		var w := Vector2(q.x, q.z)
		var meia: Vector2 = tp.topo.meia
		if maxf(meia.x, meia.y) < editor.grade.lado_m * 0.5:
			w = tp.topo.centro  # cadeira pequena: é chão da casa onde está o meio dela
		melhor = {"casa": editor.grade.casa_de(w), "cota": float(tp.topo.y)}
	return melhor


## Mesa ou cadeira num andar cortado (olhando de baixo): o mouse não para nela.
func _topo_cortado(t: Dictionary, bl: Bloqueios) -> bool:
	var cid := bl.construcao_em(t.centro, float(t.y0))
	return cid != "" and editor.construtor != null and float(t.y0) > editor.construtor.corte_de(cid) + ConstrutorMapa.FOLGA_CORTE


## O telhado debaixo do mouse (só o que aparece, não cortado): {casa, cota (altura do telhado no meio da
## casa)}; {} se o raio não bate em telhado ou o meio da casa fica fora dele.
func alvo_telhado(tela: Vector2) -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	if cam == null or editor.estado == null:
		return {}
	var o := cam.project_ray_origin(tela)
	var d := cam.project_ray_normal(tela)
	var bl := editor.bloqueios()
	var melhor := INF
	for tl in bl.telhados:
		var corte := editor.construtor.corte_de(String(tl.construcao)) if editor.construtor else INF
		if float(tl.y) + float(tl.base) > corte + ConstrutorMapa.FOLGA_CORTE:
			continue  # telhado cortado (olhando de dentro da casa)
		var inv: Transform2D = tl.inv
		var lo: Vector2 = inv * Vector2(o.x, o.z)
		var ld: Vector2 = inv.basis_xform(Vector2(d.x, d.z))
		for pc in tl.pecas:
			var c: Vector3 = pc.plano
			# o.y + d.y t - y = c.x + c.y (lo.x + ld.x t) + c.z (lo.y + ld.y t)
			var den := d.y - c.y * ld.x - c.z * ld.y
			if absf(den) < 1e-6:
				continue
			var t := (c.x + c.y * lo.x + c.z * lo.y + float(tl.y) - o.y) / den
			if t <= 0.0 or t >= melhor:
				continue
			if Geometry2D.is_point_in_polygon(lo + ld * t, pc.poli):
				melhor = t
	if melhor == INF:
		return {}
	var w := o + d * melhor
	var casa := editor.grade.casa_de(Vector2(w.x, w.z))
	var h := bl.telhado_em(editor.grade.centro(casa))
	if is_nan(h):
		return {}
	return {"casa": casa, "cota": h}


func _ao_clicar(levar := false) -> void:
	_ao_mover()
	var cam3d := get_viewport().get_camera_3d()
	var na_tela := editor.construtor.token_na_tela(cam3d, mouse_tela) if editor.construtor and cam3d else ""
	if levar and escolhido != "" and _tem_casa:
		levar_token(_casa, _cota)
	elif na_tela != "":
		escolhido = "" if na_tela == escolhido else na_tela
		_caminho_para = Vector2i(1 << 30, 0)
	elif not _porta.is_empty():
		editor.estado.alternar_porta(String(_porta.id))
		_caminho_para = Vector2i(1 << 30, 0)  # a porta mudou: o caminho pode mudar
	elif _tem_casa:
		var t := editor.estado.token_na_casa(editor.grade, _casa, _cota)  # num degrau: o token que está nele
		if t != "":
			escolhido = "" if t == escolhido else t
			_caminho_para = Vector2i(1 << 30, 0)
		elif escolhido != "":
			andar_ate(_casa, _cota)
	_ao_mover()


# ------------------------------------------------------------------ prévia (desenhada no mundo, convertida para a construção)
func _refazer_previa() -> void:
	editor.marcas.limpar()
	if not _comecar_previa():
		_mostrar_fantasma(false)
		return
	var g := editor.grade
	var lado := g.lado_m
	var com_fantasma := false
	# as casas (mouse, token, caminho, destino) são pintadas na própria grade do chão (MarcasGrade)
	if _tem_casa and _porta.is_empty():
		editor.marcas.marcar([_casa], MARCA_MOUSE, _cota)
	if escolhido != "" and editor.estado.tokens.has(escolhido):
		var tk: Dictionary = editor.estado.tokens[escolhido]
		editor.marcas.marcar(g.casas_ocupadas(tk.casa, int(tk.tamanho)), Color(CORES.angulo, 0.6), float(tk.cota))
		if caminho.size() >= 2:
			for i in range(1, caminho.size() - 1):
				editor.marcas.marcar(g.casas_ocupadas(caminho[i], int(tk.tamanho)), MARCA_CAMINHO, _cota_i(i))
			# o caminho na altura de cada casa (telhado, degraus), não no piso do andar que se vê
			var meio := Vector2.ONE * lado * (int(tk.tamanho) - 1) * 0.5
			var bl := editor.bloqueios()
			for i in range(1, caminho.size()):
				var p0 := g.centro(caminho[i - 1]) + meio
				var p1 := g.centro(caminho[i]) + meio
				if bl.no_telhado(p0, _cota_i(i - 1)) and bl.no_telhado(p1, _cota_i(i)):
					# em cima do telhado: a linha acompanha as águas (não corta a cumeeira por dentro)
					var antes := p0
					var y_antes := _cota_i(i - 1)
					for k in range(1, PASSOS_TELHADO + 1):
						var q := p0.lerp(p1, float(k) / PASSOS_TELHADO)
						var yq := bl.telhado_em(q)
						if is_nan(yq):
							yq = lerpf(_cota_i(i - 1), _cota_i(i), float(k) / PASSOS_TELHADO)
						_linha_y(_local_de_mundo(antes), _local_de_mundo(q), y_antes, yq, CORES.ok)
						antes = q
						y_antes = yq
				elif bl.no_terreno(p0, _cota_i(i - 1)) and bl.no_terreno(p1, _cota_i(i)):
					# no relevo: a linha acompanha o chão entre os meios das casas (não entra no morro)
					var antes_t := p0
					var y_t := _cota_i(i - 1)
					for k in range(1, PASSOS_TERRENO + 1):
						var q := p0.lerp(p1, float(k) / PASSOS_TERRENO)
						var yq := bl.chao_em(q)
						_linha_y(_local_de_mundo(antes_t), _local_de_mundo(q), y_t, yq, CORES.ok)
						antes_t = q
						y_t = yq
				else:
					_linha_y(_local_de_mundo(p0), _local_de_mundo(p1), _cota_i(i - 1), _cota_i(i), CORES.ok)
			editor.marcas.marcar(g.casas_ocupadas(caminho[-1], int(tk.tamanho)), Color(CORES.ok, 0.7), _cota_i(caminho.size() - 1))
			var n := Caminho.casas_andares(g, {"casas": caminho, "cotas": cotas})
			medida = "%d casas · %s m" % [n, _num(n * lado)]
			if _escada != "":
				medida += " · %s a escada" % ("sobe" if float(cotas[-1]) > float(cotas[0]) + 0.01 else "desce")
			elif editor.bloqueios().no_telhado(g.centro(caminho[-1]), float(cotas[-1])):
				medida += " · no telhado"
			elif editor.bloqueios().no_terreno(g.centro(caminho[-1]), float(cotas[-1])):
				var sobe := float(cotas[-1]) - float(cotas[0])
				if absf(sobe) >= 0.5:
					medida += " · %s %s m" % ["sobe" if sobe > 0.0 else "desce", _num(absf(snappedf(sobe, 0.1)))]
			elif float(cotas[-1]) != editor.bloqueios().andar_de(float(cotas[-1])):
				medida += " · para no degrau"
			var fim := g.centro(caminho[-1], int(tk.tamanho))
			_rotular(_local_de_mundo(fim), medida, _cota_i(caminho.size() - 1) + 1.6)
			# cópia transparente do token onde ele vai parar
			_por_fantasma(Vector3(fim.x, _cota_i(caminho.size() - 1), fim.y))
			com_fantasma = true
		elif _tem_casa and _casa != tk.casa and _porta.is_empty() and not _incerto and _pedido_respondido() and editor.estado.token_na_casa(g, _casa, _cota) == "":
			var c := _local_de_mundo(g.centro(_casa))
			var r := lado * 0.3
			var y := _cota if not is_nan(_cota) else editor.altura_ativa()
			_linha_y(c + Vector2(-r, -r), c + Vector2(r, r), y, y, CORES.nao)
			_linha_y(c + Vector2(-r, r), c + Vector2(r, -r), y, y, CORES.nao)
			medida = "Sem caminho até aqui"
	_mostrar_fantasma(com_fantasma)
	if not _porta.is_empty():
		_marcar_porta(_porta)
	_fechar_previa()


## No "andar" do telhado o plano do mouse é o topo das paredes (onde fica a grade), não o piso do último andar.
func _xf() -> Transform3D:
	var xf := super._xf()
	if editor and editor.vendo_telhado:
		xf.origin.y += float(_andar().get("pe_direito_m", 3.0))
	return xf


func _cota_i(i: int) -> float:
	return float(cotas[i]) if i < cotas.size() else editor.altura_ativa()


## Cópia transparente do token escolhido no fim do caminho (a mesma imagem; funciona em qualquer nível).
var fantasma: TokenEmPe


func _por_fantasma(p: Vector3) -> void:
	var orig: TokenEmPe = editor.construtor.token_no(escolhido) as TokenEmPe if editor.construtor else null
	var img: Texture2D = orig.imagem if orig else null
	if fantasma == null or fantasma.imagem != img or String(fantasma.get_meta("de", "")) != escolhido:
		if fantasma:
			fantasma.queue_free()
		fantasma = TokenEmPe.new()
		fantasma.name = "Fantasma"
		fantasma.fantasma = true
		fantasma.imagem = img
		if orig:
			fantasma.altura_m = orig.altura_m
			fantasma.raio_base_m = orig.raio_base_m
		fantasma.set_meta("de", escolhido)
		add_child(fantasma)
	fantasma.top_level = true
	fantasma.global_position = p


func _mostrar_fantasma(sim: bool) -> void:
	if fantasma:
		fantasma.visible = sim


func _casa_contorno(casa: Vector2i, tamanho: int, cor: Color, y_mundo := NAN) -> void:
	var g := editor.grade
	var a := g.canto(casa)
	var t := g.lado_m * tamanho
	var P := PackedVector2Array()
	for q in [a, a + Vector2(t, 0), a + Vector2(t, t), a + Vector2(0, t)]:
		P.append(_local_de_mundo(q))
	var y := editor.altura_ativa() if is_nan(y_mundo) else y_mundo
	for i in P.size():
		_linha_y(P[i], P[(i + 1) % P.size()], y, y, cor)


func _process(_d: float) -> void:
	if em_outro_nucleo:
		_contas_em_outro_nucleo()
		return
	_preparar_regiao()
	if _previa_pendente and ativa() and Time.get_ticks_msec() - _ultima_previa_ms >= PREVIA_MS:
		if escolhido != "" and editor.estado and editor.estado.tokens.has(escolhido) and _porta.is_empty():
			_achar_previa()
			_refazer_previa()
		else:
			_previa_pendente = false


## Com um token escolhido, percorre aos poucos (REGIAO_US por quadro) a região do chão dele: depois disso a
## prévia para um lugar sem caminho (o outro lado do rio, o telhado alto) responde na hora, sem A*.
func _preparar_regiao() -> void:
	if not ativa() or editor.estado == null or editor.estado.tokens.is_empty():
		return
	# o escolhido; sem nenhum, um token qualquer (o mapa quase todo é uma região só)
	var id: String = escolhido if editor.estado.tokens.has(escolhido) else String(editor.estado.tokens.keys()[0])
	var tk: Dictionary = editor.estado.tokens[id]
	var s := Caminho.superficies(editor.bloqueios(), editor.grade)
	s.preparar(s.no_em(tk.casa, float(tk.cota), Caminho.ALCANCE))
	s.avancar(REGIAO_US)


# ------------------------------------------------------------------ contas em outro núcleo
## Recebe a conta pronta e pede a próxima: a prévia do mouse (se mudou) ou mais um pedaço da região.
func _contas_em_outro_nucleo() -> void:
	if _tarefa >= 0:
		if not WorkerThreadPool.is_task_completed(_tarefa):
			return
		_receber_conta()
	if not ativa() or editor.estado == null or editor.estado.tokens.is_empty():
		return
	var com_previa := _previa_pendente and escolhido != "" and editor.estado.tokens.has(escolhido) and _porta.is_empty()
	_previa_pendente = false
	var id: String = escolhido if editor.estado.tokens.has(escolhido) else String(editor.estado.tokens.keys()[0])
	var tk: Dictionary = editor.estado.tokens[id].duplicate()
	var bl := editor.bloqueios()
	var g := editor.grade
	var sup := Caminho.superficies(bl, g)  # na linha principal (guarda a última numa variável estática)
	var pedido := [_casa, _cota] if com_previa else []
	var escada := _escada
	if com_previa:
		_pedido = pedido
	_tarefa_r = {}
	_tarefa = WorkerThreadPool.add_task(func(): _tarefa_r = _conta(sup, bl, g, tk, pedido, escada), false, "Caminho do token")


## A conta (só dados; roda em outro núcleo): o alvo que se alcança, o A* da prévia e mais um pedaço da
## região do token. Devolve {pedido, cota, casas, cotas} ({} sem prévia).
static func _conta(sup: Superficies, bl: Bloqueios, g: Grade, tk: Dictionary, pedido: Array, escada: String) -> Dictionary:
	var r := {}
	var ini := sup.no_em(tk.casa, float(tk.cota), Caminho.ALCANCE)
	if not pedido.is_empty():
		var cota: float = pedido[1]
		if escada == "":
			cota = _cota_alcancavel(sup, ini, pedido[0], cota)
		var a := Caminho.achar_andares(bl, g, tk.casa, float(tk.cota), pedido[0], cota, int(tk.tamanho), LIMITE_PREVIA, PREVIA_NUCLEO_US)
		r = {"pedido": pedido, "cota": cota, "casas": a.get("casas", []), "cotas": a.get("cotas", []),
			"incerto": Caminho.parou_no_tempo}
	sup.preparar(ini)
	sup.avancar(REGIAO_NUCLEO_US)
	return r


## O mesmo de _alvo_alcancavel, só com dados: a cota do chão da casa que o token alcança.
static func _cota_alcancavel(sup: Superficies, ini: Vector3i, casa: Vector2i, cota: float) -> float:
	var fim := Caminho.destino(sup, casa, cota)
	if fim != Superficies.SEM and sup.ligados_se_souber(ini, fim) != 0:
		return cota
	var lista := sup.chaos(casa)
	var melhor := NAN
	for i in lista.size():
		var y := float(lista[i].y)
		if sup.ligados_se_souber(ini, Vector3i(casa.x, casa.y, i)) == 1 and (is_nan(melhor) or absf(y - cota) < absf(melhor - cota)):
			melhor = y
	return cota if is_nan(melhor) else melhor


func _receber_conta() -> void:
	WorkerThreadPool.wait_for_task_completion(_tarefa)
	_tarefa = -1
	var r := _tarefa_r
	_tarefa_r = {}
	if r.is_empty() or r.pedido != _pedido or r.pedido[0] != _casa:
		return  # o mouse já foi para outra casa: a próxima conta resolve
	_cota = float(r.cota)
	if escolhido == "" or not _porta.is_empty():
		return
	caminho.assign(r.casas)
	cotas.assign(r.cotas)
	_incerto = bool(r.incerto)
	_caminho_para = _casa
	_cota_para = _cota
	_refazer_previa()


## Espera a conta que roda em outro núcleo (o clique vai usar a Superficies na linha principal).
func esperar_contas() -> void:
	_esperar_conta()


func _esperar_conta() -> void:
	if _tarefa >= 0:
		_receber_conta()


func _exit_tree() -> void:
	if _tarefa >= 0:
		WorkerThreadPool.wait_for_task_completion(_tarefa)
		_tarefa = -1
