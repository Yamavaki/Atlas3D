class_name FerramentaTelhado
extends FerramentaBase
## Modo Telhado (Y): telhado à mão, ala por ala (o automático continua no botão do painel). Subir (PageUp)
## no último andar vai para o "andar" do telhado: a casa aparece inteira e o modo passa para este.
##   Clique numa ala: escolhe; o painel muda tipo, inclinação, beiral, perfil, altura máxima e base.
##   Com uma ala escolhida, clique perto de um lado dela: troca entre água (o telhado sobe dali) e oitão.
##   Arraste no chão do andar ativo: ala nova em cima dele, apoiada no topo das paredes (telhado num andar
##   do meio, com outro andar subindo ao lado). Encaixa na grade (Alt solta).
##   D: o cômodo do mouse vira pátio descoberto (ou volta a ser coberto); com telhado automático, ele é refeito.
##   Delete: tira a chaminé ou o furo debaixo do mouse, senão a ala escolhida. Esc: solta.
##   Arraste uma chaminé, um furo, uma água-furtada ou um lanternim: muda de lugar (a água-furtada corre ao
##   longo da parede, o lanternim ao longo da cumeeira). Com um detalhe armado, a prévia segue o mouse.
##   Painel (Detalhes): + Água-furtada (depois clique num lado da ala escolhida), + Lanternim (na ala
##   escolhida), + Chaminé (depois clique no telhado), material Telha ou Vidro.
## Entrada: mouse e teclas. Saída: pedidos de EdicaoTelhado aplicados pelo EditorCena.

var selecionado := {}  ## {telhado, ala} da ala escolhida
var armado := ""  ## "agua_furtada", "chamine", "furo" ou "automatico" (telhado só da casa clicada): o próximo clique

var _sob := {}  # ala debaixo do mouse: {telhado, ala, contorno, base, ponto (planta da construção)}
var _lado := -1  # lado da ala escolhida debaixo do mouse
var _p = null  # ponto do mouse no chão do andar (espaço da construção) ou null
var _arrasto := false
var _de := Vector2.ZERO
var _livre := false
var _movendo := {}  # arrasto de detalhe: {tipo: chamine|furo|ala, telhado, id, y (altura do plano), de, agora}


func modos() -> Array:
	return ["telhado"]


func cancelar() -> void:
	selecionado = {}
	armado = ""
	_sob = {}
	_lado = -1
	_arrasto = false
	_movendo = {}


func dica() -> String:
	if armado == "automatico":
		return "Clique na casa que vai ganhar o telhado automático (as outras ficam como estão) · Esc cancela"
	if armado == "chamine":
		return "Clique no telhado onde vai a chaminé · Esc cancela"
	if armado == "furo":
		return "Clique no telhado onde vai o furo (1 m) · Esc cancela"
	if armado == "agua_furtada":
		return "Clique num lado (água) da ala escolhida para a água-furtada · Esc cancela"
	if not _movendo.is_empty():
		return "Solte para pôr no lugar novo · Esc cancela"
	if _arrasto:
		return "Solte para criar a ala (retângulo) · Esc cancela"
	if not selecionado.is_empty():
		if _lado >= 0:
			return "Clique para trocar este lado entre água e oitão"
		return "Ala escolhida: mude no painel · clique num lado dela troca água/oitão · Delete tira · Esc solta"
	if not _sob.is_empty():
		return "Clique para escolher esta ala"
	if editor.vendo_telhado and _construcao().get("telhados", []).is_empty():
		return "Telhado vazio: Telhado > Automático no painel, ou arraste para fazer uma ala"
	return "Arraste para uma ala nova (nasce no topo das paredes deste andar; sem parede, no chão dele) · clique numa ala para escolher · D pátio descoberto"


## A ala escolhida como está na receita ({} se nenhuma).
func ala_selecionada() -> Dictionary:
	if selecionado.is_empty():
		return {}
	var a = Receita.resolver(editor.dados, editor.andar.slice(0, 2) + ["telhados", String(selecionado.telhado), "alas", String(selecionado.ala)])
	return a if typeof(a) == TYPE_DICTIONARY else {}


# ------------------------------------------------------------------ pedidos (também usados pelos testes)
## Muda campos da ala escolhida (tipo, inclinacao_graus, beiral_m, perfil, altura_max_m, base_m).
func mudar(campos: Dictionary) -> bool:
	if selecionado.is_empty():
		return false
	return editor.aplicar(EdicaoTelhado.mudar_ala_a_mao(editor.dados, editor.andar, String(selecionado.telhado), String(selecionado.ala), campos))


func nova_ala(a: Vector2, b: Vector2) -> bool:
	var r := EdicaoTelhado.nova_ala(editor.dados, editor.andar, a, b)
	if not editor.aplicar(r):
		return false
	selecionado = {"telhado": r.telhado, "ala": r.ala}
	return true


func tirar_ala() -> bool:
	if selecionado.is_empty():
		return false
	var ok := editor.aplicar(EdicaoTelhado.apagar_ala(editor.dados, editor.andar, String(selecionado.telhado), String(selecionado.ala)))
	if ok:
		selecionado = {}
	return ok


func alternar_oitao(lado: int) -> bool:
	if selecionado.is_empty():
		return false
	return editor.aplicar(EdicaoTelhado.alternar_oitao(editor.dados, editor.andar, String(selecionado.telhado), String(selecionado.ala), lado))


func agua_furtada(lado: int, t := 0.5) -> bool:
	if selecionado.is_empty():
		return false
	return editor.aplicar(EdicaoTelhado.agua_furtada(editor.dados, editor.andar, String(selecionado.telhado), String(selecionado.ala), lado, t))


func lanternim() -> bool:
	if selecionado.is_empty():
		return false
	var r := EdicaoTelhado.lanternim(editor.dados, editor.andar, String(selecionado.telhado), String(selecionado.ala))
	if not editor.aplicar(r):
		return false
	selecionado = {"telhado": r.telhado, "ala": r.ala}
	return true


## O furo do telhado debaixo do mouse ({telhado, furo} ou {}): o raio bate na altura do telhado em volta.
func furo_na_tela(tela: Vector2) -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	var c := _construcao()
	if cam == null or c.is_empty():
		return {}
	var pos: Array = c.get("pos", [0, 0, 0])
	var xc := Transform3D(Basis(Vector3.UP, deg_to_rad(float(c.get("giro", 0)))), Vector3(float(pos[0]), float(pos[1]), float(pos[2])))
	var inv := xc.affine_inverse()
	var o := inv * cam.project_ray_origin(tela)
	var d := inv.basis * cam.project_ray_normal(tela)
	if absf(d.y) < 1e-6:
		return {}
	for t in c.get("telhados", []):
		var furos: Array = t.get("furos", [])
		if furos.is_empty():
			continue
		var inteiro := Telhado.visiveis(Telhado.alas_de(t, 4))
		for i in furos.size():
			var um := Telhado.furos_de({"furos": [furos[i]]})
			if um.is_empty():
				continue
			var F: PackedVector2Array = um[0]
			var h := Telhado.altura_em(inteiro, Vetor2D.caixa(F).get_center())
			if is_nan(h):
				continue
			var tt := (h - o.y) / d.y
			var q := Vector2(o.x + d.x * tt, o.z + d.z * tt)
			if tt > 0.0 and Geometry2D.is_point_in_polygon(q, F):
				return {"telhado": String(t.get("id", "")), "furo": String(furos[i].get("id", ""))}
	return {}


func furo(id_telhado: String, p: Vector2, tam_m := 1.0) -> bool:
	return editor.aplicar(EdicaoTelhado.furo(editor.dados, editor.andar, id_telhado, p, tam_m))


func chamine(id_telhado: String, p: Vector2) -> bool:
	return editor.aplicar(EdicaoTelhado.chamine(editor.dados, editor.andar, id_telhado, p))


## Telhado automático só da casa (cômodos ligados) no ponto p do andar ativo.
func telhado_da_casa(p: Vector2) -> bool:
	if not editor.aplicar(EdicaoTelhado.automatico(editor.dados, editor.andar, {"ponto": p})):
		return false
	editor.ver_tudo = true
	return true


## Cômodo do ponto p (andar ativo, espaço da construção) descoberto/coberto; telhado automático é refeito.
func alternar_descoberto(p: Vector2) -> bool:
	if not editor.aplicar(EdicaoTelhado.alternar_descoberto(editor.dados, editor.andar, p)):
		return false
	var c := _construcao()
	if not c.get("telhados", []).is_empty() and bool(c.telhados[0].get("auto", false)):
		editor.aplicar(EdicaoTelhado.automatico(editor.dados, editor.andar))
	return true


# ------------------------------------------------------------------ entrada
func _unhandled_input(e: InputEvent) -> void:
	if not ativa() or editor.historico == null:
		return
	if e is InputEventMouseMotion:
		mouse_tela = e.position
		_livre = (e as InputEventMouseMotion).alt_pressed
		_ao_mover()
	elif e is InputEventMouseButton:
		mouse_tela = e.position
		if e.pressed:
			get_viewport().gui_release_focus()
		if e.button_index == MOUSE_BUTTON_LEFT:
			_livre = (e as InputEventMouseButton).alt_pressed
			if e.pressed:
				_ao_apertar()
			else:
				_ao_soltar()
			get_viewport().set_input_as_handled()
		else:
			_clique_direito(e)
	elif e is InputEventKey and e.pressed and not e.echo and not (e.ctrl_pressed or e.meta_pressed):
		match e.physical_keycode:
			KEY_DELETE, KEY_BACKSPACE:
				var ch := EdicaoTelhado.chamine_em(_construcao(), _sob.ponto) if not _sob.is_empty() else {}
				var fu := furo_na_tela(mouse_tela)
				if not ch.is_empty():
					editor.aplicar(EdicaoTelhado.apagar_chamine(editor.dados, editor.andar, String(ch.telhado), String(ch.chamine)))
				elif not fu.is_empty():
					editor.aplicar(EdicaoTelhado.apagar_furo(editor.dados, editor.andar, String(fu.telhado), String(fu.furo)))
				else:
					tirar_ala()
			KEY_D:
				if _p != null:
					alternar_descoberto(_p)
			_:
				return
		_ao_mover()
		get_viewport().set_input_as_handled()


func _ao_mover() -> void:
	if not _movendo.is_empty():
		var q = _no_plano(mouse_tela, float(_movendo.y))
		if q != null:
			_movendo.agora = q
	_p = _ponto_local(mouse_tela)
	_sob = ala_na_tela(mouse_tela)
	_lado = -1
	if not selecionado.is_empty() and not _sob.is_empty() and _sob.ala == selecionado.ala:
		var P: PackedVector2Array = _sob.contorno
		var beiral := float(ala_selecionada().get("beiral_m", Telhado.BEIRAL))
		_lado = EdicaoTelhado.lado_perto(P, _sob.ponto, _raio() + beiral)
	_refazer_previa()


func _ao_apertar() -> void:
	_ao_mover()
	if armado == "automatico":
		var ponto: Variant = _sob.ponto if not _sob.is_empty() else _p
		if ponto != null and telhado_da_casa(ponto):
			armado = ""
	elif armado == "chamine":
		if not _sob.is_empty():
			chamine(String(_sob.telhado), _sob.ponto)
			armado = ""
	elif armado == "furo":
		if not _sob.is_empty():
			furo(String(_sob.telhado), _sob.ponto)
			armado = ""
	elif armado == "agua_furtada":
		if _lado >= 0:
			var P: PackedVector2Array = _sob.contorno
			var a := P[_lado]
			var b := P[(_lado + 1) % P.size()]
			var t := clampf((_sob.ponto - a).dot(b - a) / maxf(a.distance_squared_to(b), 1e-6), 0.0, 1.0)
			agua_furtada(_lado, t)
			armado = ""
	elif _lado >= 0:
		alternar_oitao(_lado)
	elif _pegar_detalhe():
		pass  # arrastando: solta em _ao_soltar (sem sair do lugar, vale como clique)
	elif not _sob.is_empty():
		selecionado = {} if (not selecionado.is_empty() and selecionado.ala == _sob.ala) else {"telhado": _sob.telhado, "ala": _sob.ala}
	elif _p != null:
		_arrasto = true
		_de = _encaixa(_p)
	_ao_mover()


func _ao_soltar() -> void:
	if not _movendo.is_empty():
		_soltar_detalhe()
		_ao_mover()
		return
	if not _arrasto:
		return
	_arrasto = false
	if _p != null:
		nova_ala(_de, _encaixa(_p))
	_ao_mover()


func _encaixa(p: Vector2) -> Vector2:
	if _livre:
		return p
	var g := _grade_local()
	return g.origem + ((p - g.origem) / g.lado_m).round() * g.lado_m


## A ala debaixo do mouse (o raio da câmera bate num pano dela): {telhado, ala, contorno, base, ponto}.
func ala_na_tela(tela: Vector2) -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	var c := _construcao()
	if cam == null or c.is_empty():
		return {}
	var pos: Array = c.get("pos", [0, 0, 0])
	var xc := Transform3D(Basis(Vector3.UP, deg_to_rad(float(c.get("giro", 0)))), Vector3(float(pos[0]), float(pos[1]), float(pos[2])))
	var inv := xc.affine_inverse()
	var o := inv * cam.project_ray_origin(tela)
	var d := inv.basis * cam.project_ray_normal(tela)
	var melhor := INF
	var achou := {}
	for t in c.get("telhados", []):
		var alas := Telhado.alas_de(t, 4)
		for pc in Telhado.sem_furos(Telhado.visiveis(alas), t):
			var pl: Vector3 = pc.plano
			var den := d.y - pl.y * d.x - pl.z * d.z
			if absf(den) < 1e-6:
				continue
			var tt := (pl.x + pl.y * o.x + pl.z * o.z - o.y) / den
			if tt <= 0.0 or tt >= melhor:
				continue
			var q := Vector2(o.x + d.x * tt, o.z + d.z * tt)
			if Geometry2D.is_point_in_polygon(q, pc.poli):
				melhor = tt
				var A: Telhado.Ala = alas[int(pc.ala)]
				achou = {"telhado": String(t.get("id", "")), "ala": A.id, "contorno": A.P, "base": A.base, "ponto": q}
	return achou


# ------------------------------------------------------------------ mover detalhes
## Começa a arrastar a chaminé, o furo ou o detalhe de ala (com saia) debaixo do mouse. false se não há.
func _pegar_detalhe() -> bool:
	if _sob.is_empty() and furo_na_tela(mouse_tela).is_empty():
		return false
	var c := _construcao()
	var ponto: Vector2 = _sob.ponto if not _sob.is_empty() else Vector2.ZERO
	var y := NAN
	if not _sob.is_empty():
		for t in c.get("telhados", []):
			if String(t.get("id", "")) == String(_sob.telhado):
				y = Telhado.altura_em(Telhado.pecas(t, 4), ponto)
	var ch := EdicaoTelhado.chamine_em(c, ponto) if not _sob.is_empty() else {}
	var fu := furo_na_tela(mouse_tela)
	if not ch.is_empty():
		_movendo = {"tipo": "chamine", "telhado": ch.telhado, "id": ch.chamine}
	elif not fu.is_empty():
		_movendo = {"tipo": "furo", "telhado": fu.telhado, "id": fu.furo}
		var F := _furo_contorno(String(fu.telhado), String(fu.furo))
		var t := _telhado(String(fu.telhado))
		y = Telhado.altura_em(Telhado.visiveis(Telhado.alas_de(t, 4)), Vetor2D.caixa(F).get_center())
	elif not _sob.is_empty() and float(_ala_da_receita(String(_sob.telhado), String(_sob.ala)).get("saia_m", 0.0)) > 0.01:
		_movendo = {"tipo": "ala", "telhado": _sob.telhado, "id": _sob.ala}
	else:
		return false
	if is_nan(y):
		_movendo = {}
		return false
	_movendo.y = y
	_movendo.de = _no_plano(mouse_tela, y) if _no_plano(mouse_tela, y) != null else ponto
	_movendo.agora = _movendo.de
	return true


func _soltar_detalhe() -> void:
	var m := _movendo
	_movendo = {}
	var delta: Vector2 = m.agora - m.de
	if delta.length() < 0.05:
		if m.tipo == "ala":  # não saiu do lugar: é um clique (escolhe a ala)
			selecionado = {} if (not selecionado.is_empty() and selecionado.ala == m.id) else {"telhado": m.telhado, "ala": m.id}
		return
	match String(m.tipo):
		"chamine":
			var ch: Dictionary = _detalhe(String(m.telhado), "chamines", String(m.id))
			var p0 := Vector2(float(ch.p[0]), float(ch.p[1]))
			editor.aplicar(EdicaoTelhado.mover_chamine(editor.dados, editor.andar, String(m.telhado), String(m.id), p0 + delta))
		"furo":
			editor.aplicar(EdicaoTelhado.mover_furo(editor.dados, editor.andar, String(m.telhado), String(m.id), delta))
		"ala":
			editor.aplicar(EdicaoTelhado.mover_ala(editor.dados, editor.andar, String(m.telhado), String(m.id), delta))
			selecionado = {"telhado": m.telhado, "ala": m.id}


## Ponto (planta da construção) onde o raio do mouse corta a altura y (espaço da construção), ou null.
func _no_plano(tela: Vector2, y: float) -> Variant:
	var cam := get_viewport().get_camera_3d()
	var c := _construcao()
	if cam == null or c.is_empty():
		return null
	var pos: Array = c.get("pos", [0, 0, 0])
	var xc := Transform3D(Basis(Vector3.UP, deg_to_rad(float(c.get("giro", 0)))), Vector3(float(pos[0]), float(pos[1]), float(pos[2])))
	var inv := xc.affine_inverse()
	var o := inv * cam.project_ray_origin(tela)
	var d := inv.basis * cam.project_ray_normal(tela)
	if absf(d.y) < 1e-6:
		return null
	var tt := (y - o.y) / d.y
	if tt <= 0.0:
		return null
	return Vector2(o.x + d.x * tt, o.z + d.z * tt)


func _telhado(id_telhado: String) -> Dictionary:
	for t in _construcao().get("telhados", []):
		if String(t.get("id", "")) == id_telhado:
			return t
	return {}


func _detalhe(id_telhado: String, lista: String, id: String) -> Dictionary:
	for x in _telhado(id_telhado).get(lista, []):
		if String(x.get("id", "")) == id:
			return x
	return {}


func _ala_da_receita(id_telhado: String, id_ala: String) -> Dictionary:
	return _detalhe(id_telhado, "alas", id_ala)


func _furo_contorno(id_telhado: String, id_furo: String) -> PackedVector2Array:
	var um := Telhado.furos_de({"furos": [_detalhe(id_telhado, "furos", id_furo)]})
	return um[0] if not um.is_empty() else PackedVector2Array()


# ------------------------------------------------------------------ prévia (no espaço da construção, na altura de cada ala)
func _refazer_previa() -> void:
	if not _comecar_previa():
		return
	var cota := float(_andar().get("cota_m", 0.0))
	if not _sob.is_empty() and (selecionado.is_empty() or _sob.ala != selecionado.ala):
		_contorno_ala(_sob.contorno, float(_sob.base) - cota, Color(1, 1, 1, 0.6))
	var sel := ala_selecionada()
	if not sel.is_empty():
		var A := Telhado._ala(sel, 1, "")
		if A:
			_contorno_ala(A.P, A.base - cota, CORES.angulo)
			for i in A.oitoes:
				_lado_ala(A.P, i, A.base - cota, CORES.trecho)
			if _lado >= 0:
				_lado_ala(A.P, _lado, A.base - cota, CORES.ok)
				medida = "oitão" if _lado in A.oitoes else "água"
	_previa_detalhes(cota)
	if _arrasto and _p != null:
		var a := _de
		var b := _encaixa(_p)
		var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y))
		var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y))
		var h := EdicaoTelhado.base_da_ala(_andar(), lo, hi) - cota
		var rq := PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])
		_contorno(rq, CORES.ok)
		if h > 0.05:
			_contorno_ala(rq, h, CORES.ok)  # onde a ala vai nascer (topo das paredes daqui)
		medida = "%s × %s m" % [_num(absf(b.x - a.x)), _num(absf(b.y - a.y))]
		_rotular((a + b) * 0.5, medida)
	_fechar_previa()


## Contorno da ala na altura dela (y relativo ao andar ativo, que é a altura da prévia).
func _contorno_ala(P: PackedVector2Array, y: float, cor: Color) -> void:
	for i in P.size():
		_linha3(P[i], P[(i + 1) % P.size()], y, cor)


func _lado_ala(P: PackedVector2Array, i: int, y: float, cor: Color) -> void:
	var a := P[i]
	var b := P[(i + 1) % P.size()]
	_linha3(a, b, y, cor)
	var n := (b - a).normalized().orthogonal() * 0.08
	_linha3(a + n, b + n, y, cor)


func _linha3(a: Vector2, b: Vector2, y: float, cor: Color) -> void:
	_tem_linha = true
	_linhas.surface_set_color(cor)
	_linhas.surface_add_vertex(Vector3(a.x, y + 0.02, a.y))
	_linhas.surface_set_color(cor)
	_linhas.surface_add_vertex(Vector3(b.x, y + 0.02, b.y))


# ------------------------------------------------------------------ prévia dos detalhes (onde vai cair)
func _previa_detalhes(cota: float) -> void:
	var cor := CORES.ok
	if not _movendo.is_empty():
		var delta: Vector2 = _movendo.agora - _movendo.de
		match String(_movendo.tipo):
			"chamine":
				var ch := _detalhe(String(_movendo.telhado), "chamines", String(_movendo.id))
				if not ch.is_empty():
					_caixa_chamine(String(_movendo.telhado), Vector2(float(ch.p[0]), float(ch.p[1])) + delta, float(ch.get("tam_m", 0.8)), float(ch.get("altura_m", 1.2)), cota, cor)
			"furo":
				var F := _furo_contorno(String(_movendo.telhado), String(_movendo.id))
				var G := PackedVector2Array()
				for q in F:
					G.append(q + delta)
				_contorno_no_telhado(String(_movendo.telhado), G, cota, cor)
			"ala":
				var a := _ala_da_receita(String(_movendo.telhado), String(_movendo.id))
				var trilho := EdicaoTelhado.trilho_da_ala(a)
				if trilho != Vector2.ZERO:
					delta = trilho * delta.dot(trilho)
				_arame_ala(a, delta, cota, cor)
		return
	if armado == "" or _sob.is_empty():
		return
	match armado:
		"chamine":
			_caixa_chamine(String(_sob.telhado), _sob.ponto, 0.8, 1.2, cota, cor)
		"furo":
			var r := 0.5
			var p: Vector2 = _sob.ponto
			_contorno_no_telhado(String(_sob.telhado), PackedVector2Array([p + Vector2(-r, -r), p + Vector2(r, -r), p + Vector2(r, r), p + Vector2(-r, r)]), cota, cor)
		"agua_furtada":
			if _lado >= 0 and not selecionado.is_empty():
				var P: PackedVector2Array = _sob.contorno
				var a := P[_lado]
				var b := P[(_lado + 1) % P.size()]
				var t := clampf((_sob.ponto - a).dot(b - a) / maxf(a.distance_squared_to(b), 1e-6), 0.0, 1.0)
				var r := EdicaoTelhado.agua_furtada(editor.dados, editor.andar, String(selecionado.telhado), String(selecionado.ala), _lado, t)
				for op in r.get("ops", []):
					if op.get("item") is Dictionary and (op.item as Dictionary).has("contorno"):
						_arame_ala(op.item, Vector2.ZERO, cota, cor)


## Caixa de arame da chaminé: do telhado (no centro) até o topo.
func _caixa_chamine(id_telhado: String, p: Vector2, tam: float, alt: float, cota: float, cor: Color) -> void:
	var h := Telhado.altura_em(Telhado.pecas(_telhado(id_telhado), 4), p)
	if is_nan(h):
		return
	var r := tam * 0.5
	var Q := PackedVector2Array([p + Vector2(-r, -r), p + Vector2(r, -r), p + Vector2(r, r), p + Vector2(-r, r)])
	for i in 4:
		_linha3(Q[i], Q[(i + 1) % 4], h - cota, cor)
		_linha3(Q[i], Q[(i + 1) % 4], h + alt - cota, cor)
		_vertical(Q[i], h - cota, h + alt - cota, cor)


## Contorno em cima do telhado (cada lado em pedacinhos, na altura do telhado inteiro).
func _contorno_no_telhado(id_telhado: String, P: PackedVector2Array, cota: float, cor: Color) -> void:
	var vis := Telhado.visiveis(Telhado.alas_de(_telhado(id_telhado), 4))
	for i in P.size():
		var a := P[i]
		var b := P[(i + 1) % P.size()]
		var n := maxi(1, ceili(a.distance_to(b) / 0.25))
		for k in n:
			var p := a.lerp(b, float(k) / n)
			var q := a.lerp(b, float(k + 1) / n)
			var hp := Telhado.altura_em(vis, p)
			var hq := Telhado.altura_em(vis, q)
			if is_nan(hp) or is_nan(hq):
				continue
			_seg(p, hp + 0.05 - cota, q, hq + 0.05 - cota, cor)


## Arame da ala (água-furtada, lanternim): contorno na base, as quinas descendo pela saia e a cumeeira.
func _arame_ala(a: Dictionary, delta: Vector2, cota: float, cor: Color) -> void:
	var A := Telhado._ala(a, 1, "")
	if A == null:
		return
	var P := PackedVector2Array()
	for q in A.P:
		P.append(q + delta)
	var base := A.base - cota
	var saia := float(a.get("saia_m", 0.0))
	for i in P.size():
		_linha3(P[i], P[(i + 1) % P.size()], base, cor)
		if saia > 0.01:
			_vertical(P[i], base - saia, base, cor)
	# cumeeira: o ponto mais alto de cada peça da ala
	var topo := -INF
	var pontos: Array[Vector2] = []
	for pc: Dictionary in A.pecas:
		for q: Vector2 in pc.poli:
			var y := Telhado.altura_plano(pc.plano, q)
			if y > topo + 0.01:
				topo = y
				pontos = [q]
			elif absf(y - topo) <= 0.01:
				pontos.append(q)
	if pontos.size() >= 2:
		var ini: Vector2 = pontos[0]
		var fim: Vector2 = pontos[0]
		for q in pontos:
			if q.distance_to(pontos[0]) > fim.distance_to(pontos[0]):
				fim = q
		_linha3(ini + delta, fim + delta, topo - cota, cor)
		_vertical(ini + delta, base, topo - cota, cor)
		_vertical(fim + delta, base, topo - cota, cor)


func _vertical(p: Vector2, y0: float, y1: float, cor: Color) -> void:
	_seg(p, y0, p, y1, cor)


## Linha de (a, ya) até (b, yb), alturas relativas ao andar ativo (a altura da prévia).
func _seg(a: Vector2, ya: float, b: Vector2, yb: float, cor: Color) -> void:
	_tem_linha = true
	_linhas.surface_set_color(cor)
	_linhas.surface_add_vertex(Vector3(a.x, ya + 0.02, a.y))
	_linhas.surface_set_color(cor)
	_linhas.surface_add_vertex(Vector3(b.x, yb + 0.02, b.y))
