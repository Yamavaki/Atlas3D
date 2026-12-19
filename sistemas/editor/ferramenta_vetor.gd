class_name FerramentaVetor
extends FerramentaBase
## Modo Vetor (espaço Modelar, Etapa 8B): desenha curvas Bézier num plano, como a caneta do Illustrator.
## Clique põe ponto; clicar e arrastar puxa as alças; clicar no primeiro ponto fecha; Enter termina aberta.
## Curvas seguintes somam, subtraem ou cruzam com as de antes (Perfil2D). O perfil vira peça: extrudar,
## tornear ou varrer. Com uma peça de perfil escolhida no modo Formas, edita os pontos dela.
## Pede tudo ao EdicaoFormas (núcleo); aqui só o desenho e o mouse.

const PEGA_PX := 10.0
const PASSO := 0.25  ## encaixe dos pontos (Alt: livre)
const COR_CURVA := Color(1.0, 0.85, 0.3)
const COR_ALCA := Color(0.55, 0.8, 1.0)
const COR_PERFIL := Color(0.4, 1.0, 0.5, 0.9)
const COR_BURACO := Color(1.0, 0.4, 0.35, 0.9)

signal curvas_mudaram

var plano_tipo := "chao"  ## "chao" | "parede"
var op_curva := "somar"  ## operação da próxima curva
var curvas: Array = []  ## [{pontos: [[x, y, ix, iy, ox, oy]], fechado, op}] no plano
var desenhando := false  ## a última curva ainda recebe pontos
## Plano do desenho: origem e eixos (u, v) no mundo. Vazio até o primeiro clique.
var plano := {}
## Peça em edição ({forma, peca, campo: "perfil"|"caminho"}); vazio = desenho novo.
var alvo := {}
var profundidade := 0.3
var raio_varredura := 0.1
var aviso := ""  ## por que a última ação não fez nada (o painel mostra)

var _pego := {}  ## {c, i, parte: "p"|"i"|"o"} ponto ou alça arrastada
var _puxando := false  ## arrastando a alça do ponto que acabou de entrar
var _mudou_no_arrasto := false


func modos() -> Array:
	return ["vetor"]


func dica() -> String:
	if not alvo.is_empty():
		return "Arraste pontos e alças · Delete apaga o ponto debaixo do mouse · Esc sai"
	if desenhando:
		return "Clique: ponto · arrastar: alças · clique no primeiro: fecha · Enter: termina aberta · Esc cancela"
	return "Clique no chão (ou na parede) começa uma curva · Alt: sem encaixe"


func cancelar() -> void:
	if desenhando and not curvas.is_empty():
		curvas.pop_back()
		desenhando = false
	_pego = {}
	_puxando = false
	curvas_mudaram.emit()


## Limpa o desenho (ou sai da peça em edição).
func limpar() -> void:
	curvas = []
	desenhando = false
	plano = {}
	alvo = {}
	curvas_mudaram.emit()
	_refazer_previa()


## Edita o perfil (ou o caminho) de uma peça que já existe.
func editar_peca(forma_id: String, peca_id: String, campo := "perfil") -> bool:
	var f := EdicaoFormas.forma(editor.dados, forma_id)
	var c := Formas.achar(f.get("pecas", []), peca_id)
	if c.is_empty():
		return false
	var p: Dictionary = Receita.resolver(editor.dados, Formas.caminho(forma_id, c))
	var xf := Formas.xf_da_forma(f)
	for i in c.size():
		xf = xf * Formas.xf_da_peca(Receita.resolver(editor.dados, Formas.caminho(forma_id, c.slice(0, i + 1))))
	if campo == "caminho":
		var cam: Dictionary = Formas.param(p, "caminho")
		curvas = [cam.duplicate(true)]
		plano = {"o": xf.origin, "u": xf.basis.x, "v": xf.basis.z}
	else:
		curvas = (Formas.param(p, "perfil") as Dictionary).get("curvas", []).duplicate(true)
		plano = {"o": xf.origin, "u": xf.basis.x, "v": xf.basis.y}
	alvo = {"forma": forma_id, "peca": peca_id, "campo": campo}
	desenhando = false
	curvas_mudaram.emit()
	_refazer_previa()
	return true


## Ponto do plano (coordenadas u, v) debaixo do mouse; null se o raio não corta.
func no_plano(tela: Vector2) -> Variant:
	var cam := get_viewport().get_camera_3d()
	if cam == null or plano.is_empty():
		return null
	var o := cam.project_ray_origin(tela)
	var d := cam.project_ray_normal(tela)
	var u: Vector3 = plano.u
	var v: Vector3 = plano.v
	var n := u.cross(v).normalized()
	var den := n.dot(d)
	if absf(den) < 1e-5:
		return null
	var t := n.dot((plano.o as Vector3) - o) / den
	if t <= 0.0:
		return null
	var w := o + d * t - (plano.o as Vector3)
	return Vector2(w.dot(u) / u.length_squared(), w.dot(v) / v.length_squared())


func no_mundo(q: Vector2) -> Vector3:
	return (plano.o as Vector3) + (plano.u as Vector3) * q.x + (plano.v as Vector3) * q.y


## Começa o plano no ponto do mundo: chão (u = x, v = -z) ou parede de frente para a câmera.
func comecar_plano(p: Vector3) -> void:
	if plano_tipo == "parede":
		var cam := get_viewport().get_camera_3d()
		var frente := -cam.global_transform.basis.z if cam else Vector3.FORWARD
		var ang := snappedf(atan2(frente.x, frente.z), deg_to_rad(15.0))
		var u := Vector3(cos(ang), 0, -sin(ang))  # perpendicular à frente, no chão
		plano = {"o": p, "u": u, "v": Vector3.UP}
	else:
		plano = {"o": p, "u": Vector3.RIGHT, "v": Vector3.FORWARD}


## Põe um ponto (coordenadas do plano) na curva em desenho; começa uma curva nova se preciso.
func por_ponto(q: Vector2) -> void:
	if not desenhando:
		var c := {"pontos": [], "fechado": false}
		if not curvas.is_empty() and op_curva != "somar":
			c["op"] = op_curva
		curvas.append(c)
		desenhando = true
	var pts: Array = curvas[-1].pontos
	pts.append([snappedf(q.x, 0.001), snappedf(q.y, 0.001)])
	curvas_mudaram.emit()


## Alças do último ponto (saída = d, entrada = -d), como arrastar a caneta.
func puxar_alcas(d: Vector2) -> void:
	if curvas.is_empty():
		return
	var pts: Array = curvas[-1].pontos
	var p: Array = pts[-1]
	if d.length() < 0.03:
		pts[-1] = [p[0], p[1]]
		return
	pts[-1] = [p[0], p[1], snappedf(-d.x, 0.001), snappedf(-d.y, 0.001), snappedf(d.x, 0.001), snappedf(d.y, 0.001)]


func fechar() -> void:
	if desenhando and (curvas[-1].pontos as Array).size() >= 3:
		curvas[-1].fechado = true
	terminar()


func terminar() -> void:
	if desenhando and (curvas[-1].pontos as Array).size() < 2:
		curvas.pop_back()
	desenhando = false
	curvas_mudaram.emit()
	_refazer_previa()


func perfil() -> Dictionary:
	return {"curvas": curvas.duplicate(true)}


# ------------------------------------------------------------------ virar peça
## Extrusão do perfil (forma nova): no chão sobe a espessura; na parede, de frente.
func extrudar() -> String:
	if not _tem_fechada():
		aviso = "Feche uma curva (clique no primeiro ponto) para extrudar."
		curvas_mudaram.emit()
		return ""
	var peca := {"perfil": perfil(), "profundidade": profundidade}
	if plano_tipo == "chao":
		peca["giro"] = [-90, 0, 0]
		peca["pos"] = [0, snappedf(profundidade * 0.5, 0.001), 0]
	return _criar("extrusao", peca, "Extrusão")


## Torno: o perfil gira em volta do eixo vertical que passa no começo do plano (u = 0).
func tornear() -> String:
	if not _tem_fechada():
		return ""
	if plano_tipo != "parede":
		aviso = "O torno usa o perfil desenhado na parede (o eixo é a vertical do primeiro ponto)."
		curvas_mudaram.emit()
		return ""
	return _criar("torno", {"perfil": perfil()}, "Torno")


## Varre um círculo (raio_varredura) ao longo da primeira curva desenhada no chão.
func varrer() -> String:
	if curvas.is_empty() or (curvas[0].pontos as Array).size() < 2:
		return ""
	var cam := (curvas[0] as Dictionary).duplicate(true)
	cam.erase("op")
	if plano_tipo == "chao":  # v = -z no plano do chão; o caminho é (x, z) da peça
		var P: Array = []
		for p in cam.pontos:
			var q: Array = (p as Array).duplicate()
			for k in range(1, q.size(), 2):
				q[k] = -float(q[k])
			P.append(q)
		cam.pontos = P
	var peca := {"perfil": {"curvas": [Perfil2D.circulo(raio_varredura)]}, "caminho": cam,
		"pos": [0, snappedf(raio_varredura, 0.001), 0]}
	return _criar("varredura", peca, "Varredura", plano_tipo == "chao")


func _criar(tipo: String, peca: Dictionary, nome: String, sem_giro_do_plano := false) -> String:
	if plano.is_empty():
		return ""
	if not sem_giro_do_plano and plano_tipo == "parede":
		var b := Basis(plano.u as Vector3, plano.v as Vector3, (plano.u as Vector3).cross(plano.v as Vector3))
		peca["giro"] = EdicaoFormas._vec(b.get_euler() * (180.0 / PI))
	var r := EdicaoFormas.criar(editor.dados, tipo, plano.o as Vector3, {"peca": peca, "nome": nome})
	if not editor.aplicar(r):
		return ""
	var fid := String(r.novos[0])
	limpar()
	aviso = ""
	return fid


## Grava o desenho na peça em edição.
func aplicar_na_peca() -> void:
	if alvo.is_empty():
		return
	var campos := {}
	if String(alvo.campo) == "caminho":
		campos["caminho"] = curvas[0].duplicate(true) if not curvas.is_empty() else {"pontos": []}
	else:
		campos["perfil"] = perfil()
	editor.aplicar(EdicaoFormas.mudar_peca(editor.dados, String(alvo.forma), String(alvo.peca), campos))


func _tem_fechada() -> bool:
	return curvas.any(func(c): return c.get("fechado", false) and (c.pontos as Array).size() >= 3)


# ------------------------------------------------------------------ mouse
## {c, i, parte} do ponto ou alça debaixo do mouse; {} se nada.
func pegar(tela: Vector2) -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	if cam == null or plano.is_empty():
		return {}
	var melhor := {}
	var d_min := PEGA_PX
	for c in curvas.size():
		var P: Array = curvas[c].pontos
		for i in P.size():
			var p: Array = P[i]
			var base := Vector2(float(p[0]), float(p[1]))
			var partes := [["p", base]]
			if p.size() >= 6:
				partes.append(["i", base + Vector2(float(p[2]), float(p[3]))])
				partes.append(["o", base + Vector2(float(p[4]), float(p[5]))])
			for par in partes:
				var w := no_mundo(par[1] as Vector2)
				if cam.is_position_behind(w):
					continue
				var d := cam.unproject_position(w).distance_to(tela)
				if d < d_min:
					d_min = d
					melhor = {"c": c, "i": i, "parte": par[0]}
	return melhor


func _arrastar(q: Vector2) -> void:
	var P: Array = curvas[_pego.c].pontos
	var p: Array = (P[_pego.i] as Array).duplicate()
	var base := Vector2(float(p[0]), float(p[1]))
	match String(_pego.parte):
		"p":
			p[0] = snappedf(q.x, 0.001)
			p[1] = snappedf(q.y, 0.001)
		"i", "o":
			var d := q - base
			var k := 2 if _pego.parte == "i" else 4
			p[k] = snappedf(d.x, 0.001)
			p[k + 1] = snappedf(d.y, 0.001)
			if not Input.is_key_pressed(KEY_ALT):  # Alt: canto (alças soltas)
				var j := 4 if k == 2 else 2
				p[j] = snappedf(-d.x, 0.001)
				p[j + 1] = snappedf(-d.y, 0.001)
	P[_pego.i] = p
	_mudou_no_arrasto = true
	curvas_mudaram.emit()


func apagar_ponto(pego: Dictionary) -> void:
	if pego.is_empty():
		return
	var P: Array = curvas[pego.c].pontos
	P.remove_at(int(pego.i))
	if P.size() < 2:
		curvas.remove_at(int(pego.c))
	elif P.size() < 3:
		curvas[pego.c].fechado = false
	curvas_mudaram.emit()
	if not alvo.is_empty():
		aplicar_na_peca()
	_refazer_previa()


func _encaixar(q: Vector2, livre: bool) -> Vector2:
	return q if livre else Vector2(snappedf(q.x, PASSO), snappedf(q.y, PASSO))


func _unhandled_input(e: InputEvent) -> void:
	if not ativa() or editor.historico == null:
		return
	if e is InputEventMouseMotion:
		var mm := e as InputEventMouseMotion
		mouse_tela = mm.position
		var q = no_plano(mm.position)
		if q != null:
			if _puxando:
				var pts: Array = curvas[-1].pontos
				var base := Vector2(float(pts[-1][0]), float(pts[-1][1]))
				puxar_alcas((q as Vector2) - base)
			elif not _pego.is_empty():
				var qq: Vector2 = q
				if _pego.parte == "p":
					qq = _encaixar(qq, mm.alt_pressed)
				_arrastar(qq)
		_refazer_previa()
	elif e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		if b.button_index != MOUSE_BUTTON_LEFT:
			_clique_direito(b)
			return
		get_viewport().set_input_as_handled()
		if not b.pressed:
			_puxando = false
			if not _pego.is_empty() and _mudou_no_arrasto and not alvo.is_empty():
				aplicar_na_peca()
			_pego = {}
			_mudou_no_arrasto = false
			_refazer_previa()
			return
		get_viewport().gui_release_focus()
		var pego := pegar(b.position)
		if desenhando and pego.get("c", -1) == curvas.size() - 1 and pego.get("i", -1) == 0 and pego.parte == "p":
			fechar()
			return
		if not desenhando and not pego.is_empty():
			_pego = pego
			_mudou_no_arrasto = false
			return
		if not alvo.is_empty():
			return  # editando uma peça: só arrasta
		if plano.is_empty():
			var p := (editor.get_node("Formas") as FerramentaFormas).ponto_chao(b.position) if editor.has_node("Formas") else Vector3.INF
			if p == Vector3.INF:
				return
			var livre := b.alt_pressed
			comecar_plano(Vector3(snappedf(p.x, PASSO), p.y, snappedf(p.z, PASSO)) if not livre else p)
		var q = no_plano(b.position)
		if q == null:
			return
		por_ponto(_encaixar(q as Vector2, b.alt_pressed))
		_puxando = true
		_refazer_previa()
	elif e is InputEventKey and e.pressed and not e.echo:
		var k := e as InputEventKey
		var feito := true
		match k.physical_keycode:
			KEY_ENTER, KEY_KP_ENTER:
				terminar()
			KEY_DELETE, KEY_BACKSPACE:
				apagar_ponto(pegar(mouse_tela))
			KEY_ESCAPE:
				if desenhando:
					cancelar()
				elif not alvo.is_empty() or not curvas.is_empty():
					limpar()
				else:
					feito = false
			_:
				feito = false
		if feito:
			get_viewport().set_input_as_handled()
			_refazer_previa()


# ------------------------------------------------------------------ prévia
func _refazer_previa() -> void:
	if not _comecar_previa():
		return
	_previa.transform = Transform3D.IDENTITY
	if not plano.is_empty():
		# o resultado das booleanas 2D (verde; buracos em vermelho)
		for pl in Perfil2D.poligonos(perfil()):
			var P: PackedVector2Array = pl.pontos
			for i in P.size():
				_seg3(no_mundo(P[i]), no_mundo(P[(i + 1) % P.size()]), COR_BURACO if pl.buraco else COR_PERFIL)
		for c in curvas:
			var pts := Perfil2D.pontos(c)
			var n := pts.size()
			for i in (n if c.get("fechado", false) else n - 1):
				_seg3(no_mundo(pts[i]), no_mundo(pts[(i + 1) % n]), COR_CURVA)
			for p in c.pontos:
				var base := Vector2(float(p[0]), float(p[1]))
				_cruz(no_mundo(base), COR_CURVA)
				if (p as Array).size() >= 6:
					for k in [2, 4]:
						var h := base + Vector2(float(p[k]), float(p[k + 1]))
						_seg3(no_mundo(base), no_mundo(h), COR_ALCA)
						_cruz(no_mundo(h), COR_ALCA)
		# a linha do último ponto até o mouse
		if desenhando and not (curvas[-1].pontos as Array).is_empty() and not _puxando:
			var q = no_plano(mouse_tela)
			if q != null:
				var u: Array = curvas[-1].pontos[-1]
				_seg3(no_mundo(Vector2(float(u[0]), float(u[1]))), no_mundo(_encaixar(q as Vector2, Input.is_key_pressed(KEY_ALT))), Color(COR_CURVA, 0.5))
	_fechar_previa()


func _seg3(a: Vector3, b: Vector3, cor: Color) -> void:
	_tem_linha = true
	_linhas.surface_set_color(cor)
	_linhas.surface_add_vertex(a)
	_linhas.surface_set_color(cor)
	_linhas.surface_add_vertex(b)


func _cruz(p: Vector3, cor: Color) -> void:
	var s := 0.06
	_seg3(p - Vector3(s, 0, 0), p + Vector3(s, 0, 0), cor)
	_seg3(p - Vector3(0, s, 0), p + Vector3(0, s, 0), cor)
	_seg3(p - Vector3(0, 0, s), p + Vector3(0, 0, s), cor)
