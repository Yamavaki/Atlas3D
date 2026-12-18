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
##   Painel (Detalhes): + Água-furtada (depois clique num lado da ala escolhida), + Lanternim (na ala
##   escolhida), + Chaminé (depois clique no telhado), material Telha ou Vidro.
## Entrada: mouse e teclas. Saída: pedidos de EdicaoTelhado aplicados pelo EditorCena.

var selecionado := {}  ## {telhado, ala} da ala escolhida
var armado := ""  ## "agua_furtada", "chamine" ou "furo": o próximo clique põe o detalhe

var _sob := {}  # ala debaixo do mouse: {telhado, ala, contorno, base, ponto (planta da construção)}
var _lado := -1  # lado da ala escolhida debaixo do mouse
var _p = null  # ponto do mouse no chão do andar (espaço da construção) ou null
var _arrasto := false
var _de := Vector2.ZERO
var _livre := false


func modos() -> Array:
	return ["telhado"]


func cancelar() -> void:
	selecionado = {}
	armado = ""
	_sob = {}
	_lado = -1
	_arrasto = false


func dica() -> String:
	if armado == "chamine":
		return "Clique no telhado onde vai a chaminé · Esc cancela"
	if armado == "furo":
		return "Clique no telhado onde vai o furo (1 m) · Esc cancela"
	if armado == "agua_furtada":
		return "Clique num lado (água) da ala escolhida para a água-furtada · Esc cancela"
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
	return "Arraste no chão para uma ala nova em cima deste andar · clique numa ala para escolher · D pátio descoberto"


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
	if armado == "chamine":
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
	elif not _sob.is_empty():
		selecionado = {} if (not selecionado.is_empty() and selecionado.ala == _sob.ala) else {"telhado": _sob.telhado, "ala": _sob.ala}
	elif _p != null:
		_arrasto = true
		_de = _encaixa(_p)
	_ao_mover()


func _ao_soltar() -> void:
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
	if _arrasto and _p != null:
		var a := _de
		var b := _encaixa(_p)
		_contorno(PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]), CORES.ok)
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
