class_name FerramentaPintar
extends FerramentaBase
## Modo Pintar (espaço Modelar, Etapa 8B B6): pincel que pinta até 4 texturas numa forma modelada, como o
## terreno (musgo na base da torre, terra, fuligem, neve). Arrastar pinta a camada escolhida; Ctrl apaga;
## [ e ] mudam o tamanho. A tela muda ao vivo (textura 3D da forma) e a receita só no fim da pincelada
## (um passo do Desfazer). Contas: PinturaFormas (núcleo). Aqui só o mouse, o pincel e a prévia.

const INTERVALO_MS := 33  ## sobe a textura no máximo uma vez por quadro de 30 FPS

signal pintura_mudou

var camada := 0  ## 0..3
var raio := 0.3  ## m
var forca := 0.35  ## por toque
var borracha := false
var forma_id := ""  ## a última forma pintada (o painel edita as camadas dela)
## Camadas de quem ainda não tem pintura (a primeira pincelada leva estas).
var camadas_novas: Array = PinturaFormas.CAMADAS_PADRAO.duplicate(true)

var _alvo := {}  ## {forma, ponto, normal} debaixo do mouse
var _traco := {}  ## {forma, p (pintura), b (bytes), apagar, ultimo: Vector3, sujo, ms}


func modos() -> Array:
	return ["pintar"]


func dica() -> String:
	return "Arraste numa forma para pintar a camada %d · Ctrl: apaga · [ e ] tamanho do pincel" % (camada + 1)


func cancelar() -> void:
	if not _traco.is_empty():
		_fim_traco()


# ------------------------------------------------------------------ pedidos (painel e testes)
func forma() -> Dictionary:
	return EdicaoFormas.forma(editor.dados, forma_id) if forma_id != "" else {}


## Camadas que o painel mostra: as da forma pintada ou as das próximas pinturas.
func camadas_atuais() -> Array:
	var f := forma()
	return PinturaFormas.camadas(f.pintura) if PinturaFormas.tem(f) else PinturaFormas.camadas({"camadas": camadas_novas})


## Muda campos da camada k (textura, cor, metros, giro): na forma pintada ou nas próximas.
func mudar_camada(k: int, campos: Dictionary) -> void:
	var f := forma()
	var lista: Array = camadas_atuais().duplicate(true)
	for c in campos:
		if campos[c] == null:
			(lista[k] as Dictionary).erase(c)
		else:
			lista[k][c] = campos[c]
	if PinturaFormas.tem(f):
		var p: Dictionary = (f.pintura as Dictionary).duplicate()
		p["camadas"] = lista
		editor.aplicar(EdicaoFormas.mudar_forma(editor.dados, forma_id, {"pintura": p}))
	else:
		camadas_novas = lista
	pintura_mudou.emit()


## Tira a pintura da forma (Desfazer volta).
func tirar_pintura() -> void:
	if PinturaFormas.tem(forma()):
		editor.aplicar(EdicaoFormas.mudar_forma(editor.dados, forma_id, {"pintura": null}))
		pintura_mudou.emit()


## A forma debaixo do ponto da tela, pelo triângulo da malha assada: {forma, ponto, normal}; {} se nada.
func alvo_em(tela: Vector2) -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	var cm := editor.construtor
	if cam == null or cm == null or cm.formas_m == null:
		return {}
	var o := cam.project_ray_origin(tela)
	var d := cam.project_ray_normal(tela)
	return acertar(o, d)


## O mesmo, para um raio do mundo (testes).
func acertar(o: Vector3, d: Vector3) -> Dictionary:
	var melhor := {}
	var t_min := INF
	var escondidas := Grupos.escondidas(editor.dados)
	for f in editor.dados.get("formas", []):
		var fid := String(f.get("id", ""))
		var mi := editor.construtor.formas_m.no(fid)
		if escondidas.has(fid) or not is_instance_valid(mi) or not mi.mesh is ArrayMesh:
			continue
		var xf := mi.global_transform
		var inv := xf.affine_inverse()
		var ol := inv * o
		var dl := inv.basis * d
		if mi.mesh.get_aabb().grow(0.01).intersects_ray(ol, dl) == null:
			continue
		var tm := _triangulos(mi.mesh as ArrayMesh)
		var hit := tm.intersect_ray(ol, dl.normalized())
		if hit.is_empty():
			continue
		var pw := xf * (hit.position as Vector3)
		var t := pw.distance_to(o)
		if t < t_min:
			t_min = t
			melhor = {"forma": fid, "ponto": pw, "local": hit.position, "normal": (xf.basis * (hit.normal as Vector3)).normalized()}
	return melhor


static func _triangulos(m: ArrayMesh) -> TriangleMesh:
	if not m.has_meta("triangulos"):
		m.set_meta("triangulos", m.generate_triangle_mesh())
	return m.get_meta("triangulos")


## Começa a pincelada na forma (cria a pintura dela, se ainda não tem).
func comecar_traco(a: Dictionary, apagar := false) -> void:
	var f := EdicaoFormas.forma(editor.dados, String(a.forma))
	if f.is_empty():
		return
	forma_id = String(a.forma)
	var p: Dictionary
	if PinturaFormas.tem(f):
		p = (f.pintura as Dictionary).duplicate(true)
	else:
		p = PinturaFormas.nova(Formas.caixa(f.get("pecas", [])))
		p["camadas"] = camadas_novas.duplicate(true)
	var b := PinturaFormas.bytes(p).duplicate()  # a do cache fica como está (Desfazer)
	_traco = {"forma": forma_id, "p": p, "b": b, "apagar": apagar, "ultimo": Vector3.INF, "sujo": false, "ms": 0}
	if not PinturaFormas.tem(f):
		editor.construtor.formas_m.pintar_ao_vivo(forma_id, p, b)
	tocar(a)


## Um toque do pincel no ponto (mundo) da forma da pincelada.
func tocar(a: Dictionary) -> bool:
	if _traco.is_empty() or String(a.get("forma", "")) != String(_traco.forma):
		return false
	var mi := editor.construtor.formas_m.no(_traco.forma)
	var esc := mi.global_transform.basis.get_scale()
	var local: Vector3 = mi.global_transform.affine_inverse() * (a.ponto as Vector3)
	var r := raio / maxf(0.01, (esc.x + esc.y + esc.z) / 3.0)
	var mudou := PinturaFormas.pincel(_traco.p, _traco.b, local, r, camada, forca, bool(_traco.apagar))
	_traco.ultimo = a.ponto
	if mudou.size == Vector3.ZERO:
		return false
	_traco.sujo = true
	_subir(false)
	return true


func _subir(ja: bool) -> void:
	if not ja and Time.get_ticks_msec() - int(_traco.ms) < INTERVALO_MS:
		return
	_traco.ms = Time.get_ticks_msec()
	var tex := editor.construtor.formas_m.textura_pintura(_traco.forma)
	if tex:
		tex.update(PinturaFormas.imagens(_traco.p, _traco.b))


## Fim da pincelada: a máscara vai para a receita (um passo do Desfazer).
func _fim_traco() -> void:
	var t := _traco
	_traco = {}
	if t.is_empty() or not bool(t.sujo):
		return
	var p: Dictionary = t.p
	p["dados"] = PinturaFormas.codificar(t.b)
	editor.aplicar(EdicaoFormas.mudar_forma(editor.dados, String(t.forma), {"pintura": p}))
	pintura_mudou.emit()


func fim_traco() -> void:
	_fim_traco()


# ------------------------------------------------------------------ entrada
func _unhandled_input(e: InputEvent) -> void:
	if not ativa() or editor.historico == null:
		return
	if e is InputEventMouseMotion:
		mouse_tela = e.position
		_alvo = alvo_em(mouse_tela)
		if not _traco.is_empty() and not _alvo.is_empty() and (_alvo.ponto as Vector3).distance_to(_traco.ultimo) >= raio * 0.3:
			tocar(_alvo)
		_refazer_previa()
	elif e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		mouse_tela = b.position
		_alvo = alvo_em(mouse_tela)
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed and not _alvo.is_empty():
				get_viewport().gui_release_focus()
				comecar_traco(_alvo, borracha or b.ctrl_pressed)
			elif not b.pressed:
				_fim_traco()
			get_viewport().set_input_as_handled()
		elif _clique_direito(b):
			editor.cancelar.emit()
		_refazer_previa()
	elif e is InputEventKey and e.pressed and not (e.ctrl_pressed or e.meta_pressed):
		match e.physical_keycode:
			KEY_BRACKETLEFT:
				raio = maxf(0.05, snappedf(raio / 1.25, 0.01))
			KEY_BRACKETRIGHT:
				raio = minf(5.0, snappedf(raio * 1.25, 0.01))
			KEY_1, KEY_2, KEY_3, KEY_4:
				camada = e.physical_keycode - KEY_1
			_:
				return
		_refazer_previa()
		pintura_mudou.emit()
		get_viewport().set_input_as_handled()


func _process(_d: float) -> void:
	# o último toque pode ter ficado esperando o intervalo: sobe agora
	if not _traco.is_empty() and bool(_traco.sujo) and Time.get_ticks_msec() - int(_traco.ms) >= INTERVALO_MS:
		_subir(true)


func _refazer_previa() -> void:
	if not _comecar_previa():
		return
	_previa.transform = Transform3D.IDENTITY
	if not _alvo.is_empty():
		var apaga := borracha or Input.is_key_pressed(KEY_CTRL)
		var cor: Color = CORES.apagar if apaga else CORES.angulo
		var n: Vector3 = _alvo.normal
		var u := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
		var v := n.cross(u)
		var c: Vector3 = (_alvo.ponto as Vector3) + n * 0.01
		var passos := 32
		for i in passos:
			var a0 := TAU * i / passos
			var a1 := TAU * (i + 1) / passos
			_tem_linha = true
			_linhas.surface_set_color(cor)
			_linhas.surface_add_vertex(c + (u * cos(a0) + v * sin(a0)) * raio)
			_linhas.surface_set_color(cor)
			_linhas.surface_add_vertex(c + (u * cos(a1) + v * sin(a1)) * raio)
		medida = "pincel %s m · camada %d" % [_num(raio), camada + 1]
	_fechar_previa()
