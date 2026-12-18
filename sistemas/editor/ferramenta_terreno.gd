class_name FerramentaTerreno
extends FerramentaBase
## Modo Terreno (F2): pincéis de altura (subir, descer, alisar, nivelar), pintura por camadas, lago, rio
## e geradores. As contas são do EdicaoTerreno; aqui só se lê o mouse, mostra o pincel e pede.
## Entrada: mouse e o PainelTerreno. Saída: lotes para o EditorCena (cada pincelada é um passo do Desfazer).
##
##   Arrastar com o botão esquerdo: pincel. [ e ] mudam o tamanho. Lago: cliques no contorno, Enter fecha
##   (ou clicar no primeiro ponto). Rio: cliques na linha, Enter termina. Tirar água: clique na água.
##   Clique direito / Esc: cancela o contorno.

const FERRAMENTAS := [["subir", "Subir"], ["descer", "Descer"], ["alisar", "Alisar"], ["nivelar", "Nivelar"],
	["pintar", "Pintar"], ["apagar", "Apagar tinta"], ["lago", "Lago"], ["rio", "Rio"], ["tirar_agua", "Tirar água"]]
const MATERIAIS := [["Grama", "grama"], ["Terra", "terra"], ["Pedra", "pedra"], ["Areia", "areia"], ["Calçamento", "calcamento"],
	["Neve", "neve"], ["Lama", "lama"], ["Musgo", "musgo"]]
const SUBIR_POR_TOQUE := 0.5  ## m no centro, com força 1
const INTERVALO_MS := 70  ## entre toques do pincel parado

var ferramenta := "subir"
var raio := 4.0
var forca := 0.4
var camada := ""  ## camada que o pincel pinta (vazio: a de cima)
var profundidade_lago := 1.5
var largura_rio := 4.0
var pontos: Array[Vector2] = []  ## contorno do lago ou linha do rio sendo desenhados

var _mouse := Vector2.INF  ## ponto do terreno debaixo do mouse (mundo, x e z)
var _arrastando := false
var _ultimo_toque := Vector2.INF
var _ultimo_ms := 0
var _alvo_nivelar := 0.0
var _tracos := 0
var _t: Terreno  ## cópia de leitura (refeita quando a receita muda)


func modos() -> Array:
	return ["terreno"]


func dica() -> String:
	match ferramenta:
		"lago":
			return "Clique o contorno do lago · Enter (ou o primeiro ponto) fecha · Esc cancela" if not pontos.is_empty() else "Clique para começar o contorno do lago"
		"rio":
			return "Clique a linha do rio · Enter termina · Esc cancela"
		"tirar_agua":
			return "Clique num lago ou rio para tirar"
		"pintar", "apagar":
			return "Arraste para %s a camada \"%s\" · [ e ] tamanho" % ["pintar" if ferramenta == "pintar" else "apagar", _nome_camada()]
	return "Arraste para %s o terreno · [ e ] tamanho do pincel" % FERRAMENTAS[FERRAMENTAS.map(func(x): return x[0]).find(ferramenta)][1].to_lower()


func cancelar() -> void:
	pontos.clear()
	_arrastando = false


func _ready() -> void:
	super._ready()
	if editor:
		editor.mudou.connect(func(): _t = null)


func terreno() -> Terreno:
	if _t == null:
		_t = Terreno.de(editor.dados)
	return _t


# ------------------------------------------------------------------ pedidos (também usados pelos testes)
## Um toque do pincel em p (mundo). A pincelada inteira (comecar_traco..fim) vira um passo do Desfazer.
func tocar(p: Vector2) -> bool:
	var r := {}
	match ferramenta:
		"subir", "descer":
			r = EdicaoTerreno.pincel(editor.dados, ferramenta, p, raio, forca * SUBIR_POR_TOQUE)
		"alisar":
			r = EdicaoTerreno.pincel(editor.dados, "alisar", p, raio, forca)
		"nivelar":
			r = EdicaoTerreno.pincel(editor.dados, "nivelar", p, raio, forca, _alvo_nivelar)
		"pintar", "apagar":
			var cm := _camada_do_pincel()
			if cm == "":
				return false
			r = EdicaoTerreno.pintar(editor.dados, cm, p, raio, forca, ferramenta == "apagar")
	if r.get("ops", []).is_empty():
		return false
	r["junta"] = Historico.ACUMULA + "terreno%d" % _tracos
	return editor.aplicar(r)


func comecar_traco(p: Vector2) -> void:
	_tracos += 1
	_alvo_nivelar = terreno().altura_em(p)
	_arrastando = true
	_ultimo_toque = p
	_ultimo_ms = Time.get_ticks_msec()
	tocar(p)


func fim_traco() -> void:
	_arrastando = false


## Lago (contorno) ou rio (linha) com os pontos clicados. Devolve true se fez.
func fechar_agua() -> bool:
	var P := PackedVector2Array(pontos)
	var r := {}
	if ferramenta == "lago" and P.size() >= 3:
		r = EdicaoTerreno.lago(editor.dados, P, profundidade_lago)
	elif ferramenta == "rio" and P.size() >= 2:
		r = EdicaoTerreno.rio(editor.dados, P, largura_rio)
	pontos.clear()
	return editor.aplicar(r) if not r.is_empty() else false


## Tira o lago ou rio que passa em p.
func tirar_agua(p: Vector2) -> bool:
	for a in terreno().aguas:
		var dentro := false
		if String(a.get("tipo", "")) == "lago":
			dentro = Geometry2D.is_point_in_polygon(p, _poli(a.get("contorno", [])))
		else:
			var L := _poli(a.get("linha", []))
			for i in L.size() - 1:
				dentro = dentro or Geometry2D.get_closest_point_to_segment(p, L[i], L[i + 1]).distance_to(p) <= float(a.get("largura_m", 3.0)) * 0.5 + 0.5
		if dentro:
			return editor.aplicar(EdicaoTerreno.apagar_agua(editor.dados, String(a.get("id", ""))))
	return false


## Gerador numa área (mundo): "plano" ou "acidentado" (opc: semente, amplitude_m, escala_m). A área vira a do
## mapa (area_m), para a borda do terreno ficar onde o mestre quer.
func gerar(tipo: String, area: Rect2, opc := {}) -> bool:
	var r := EdicaoTerreno.gerar(editor.dados, tipo, area, opc)
	var ops: Array = r.get("ops", []).duplicate()
	if ops.is_empty():
		return false
	var d := editor.dados.duplicate(true)
	for o in ops:
		Operacoes.aplicar(d, o, 1)
	ops.append(Operacoes.muda(d, ["terreno"], {"area_m": [area.position.x, area.position.y, area.end.x, area.end.y]}))
	return editor.aplicar({"ops": ops, "nome": "Gerar terreno (%s)" % tipo})


func _camada_do_pincel() -> String:
	var lista := terreno().camadas
	for cm in lista:
		if String(cm.get("id", "")) == camada:
			return camada
	return String(lista[-1].get("id", "")) if lista.size() > 1 else ""


func _nome_camada() -> String:
	var id := _camada_do_pincel()
	for cm in terreno().camadas:
		if String(cm.get("id", "")) == id:
			return String(cm.get("nome", id))
	return "—"


# ------------------------------------------------------------------ entrada
func _unhandled_input(e: InputEvent) -> void:
	if not ativa() or editor.historico == null:
		return
	if e is InputEventMouseMotion:
		mouse_tela = e.position
		_mouse = _no_chao(mouse_tela)
		if _arrastando and _mouse != Vector2.INF and _mouse.distance_to(_ultimo_toque) >= raio * 0.3:
			_ultimo_toque = _mouse
			_ultimo_ms = Time.get_ticks_msec()
			tocar(_mouse)
		_refazer_previa()
	elif e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		mouse_tela = b.position
		_mouse = _no_chao(mouse_tela)
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				get_viewport().gui_release_focus()
				_clique()
			else:
				fim_traco()
			get_viewport().set_input_as_handled()
		elif _clique_direito(b):
			editor.cancelar.emit()
		_refazer_previa()
	elif e is InputEventKey and e.pressed and not (e.ctrl_pressed or e.meta_pressed):
		match e.physical_keycode:
			KEY_BRACKETLEFT:
				raio = maxf(0.5, snappedf(raio / 1.25, 0.1))
			KEY_BRACKETRIGHT:
				raio = minf(40.0, snappedf(raio * 1.25, 0.1))
			KEY_ENTER, KEY_KP_ENTER:
				if pontos.is_empty():
					return
				fechar_agua()
			_:
				return
		_refazer_previa()
		get_viewport().set_input_as_handled()


func _process(_d: float) -> void:
	# pincel parado com o botão apertado: continua subindo (ou pintando) devagar
	if _arrastando and ativa() and ferramenta in ["subir", "descer", "pintar", "apagar", "alisar"] and _mouse != Vector2.INF:
		if Time.get_ticks_msec() - _ultimo_ms >= INTERVALO_MS * 3:
			_ultimo_ms = Time.get_ticks_msec()
			tocar(_mouse)
			_refazer_previa()


func _clique() -> void:
	if _mouse == Vector2.INF:
		return
	match ferramenta:
		"lago", "rio":
			if ferramenta == "lago" and pontos.size() >= 3 and _mouse.distance_to(pontos[0]) < maxf(1.0, raio * 0.3):
				fechar_agua()
			else:
				pontos.append(_mouse)
		"tirar_agua":
			tirar_agua(_mouse)
		_:
			comecar_traco(_mouse)


## Ponto do terreno debaixo do mouse (mundo, x e z); sem terreno, o chão na altura 0. INF se não há.
func _no_chao(tela: Vector2) -> Vector2:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return Vector2.INF
	var o := cam.project_ray_origin(tela)
	var d := cam.project_ray_normal(tela)
	var hit = terreno().raio(o, d)
	if hit == null:
		if absf(d.y) < 1e-6:
			return Vector2.INF
		var t := -o.y / d.y
		if t <= 0.0:
			return Vector2.INF
		hit = o + d * t
	return Vector2(hit.x, hit.z)


# ------------------------------------------------------------------ prévia (no mundo, seguindo o relevo)
func _refazer_previa() -> void:
	if not _comecar_previa():
		return
	_previa.transform = Transform3D.IDENTITY
	var t := terreno()
	var cor := CORES.apagar if ferramenta in ["descer", "apagar", "tirar_agua"] else CORES.angulo
	if _mouse != Vector2.INF and ferramenta not in ["lago", "rio", "tirar_agua"]:
		_circulo_no_chao(t, _mouse, raio, cor)
		_circulo_no_chao(t, _mouse, raio * 0.5, Color(cor, 0.4))
		medida = "pincel %s m · força %d%%" % [_num(raio), roundi(forca * 100.0)]
	if not pontos.is_empty():
		var lista: Array[Vector2] = pontos.duplicate()
		if _mouse != Vector2.INF:
			lista.append(_mouse)
		for i in range(1, lista.size()):
			_linha_chao(t, lista[i - 1], lista[i], CORES.angulo)
		if ferramenta == "lago" and lista.size() >= 3:
			_linha_chao(t, lista[-1], lista[0], Color(CORES.angulo, 0.4))
		for p in pontos:
			_circulo_no_chao(t, p, 0.3, CORES.no)
		medida = "%d pontos" % pontos.size()
	_fechar_previa()


func _circulo_no_chao(t: Terreno, c: Vector2, r: float, cor: Color) -> void:
	var n := clampi(int(r * 6.0), 16, 64)
	var antes := c + Vector2(r, 0)
	for i in range(1, n + 1):
		var q := c + Vector2.from_angle(TAU * i / n) * r
		_linha_y(antes, q, t.altura_em(antes), t.altura_em(q), cor)
		antes = q


func _linha_chao(t: Terreno, a: Vector2, b: Vector2, cor: Color) -> void:
	var n := maxi(1, ceili(a.distance_to(b) / 1.0))
	var antes := a
	for i in range(1, n + 1):
		var q := a.lerp(b, float(i) / n)
		_linha_y(antes, q, t.altura_em(antes), t.altura_em(q), cor)
		antes = q


static func _poli(a: Array) -> PackedVector2Array:
	var P := PackedVector2Array()
	for p in a:
		P.append(Vector2(float(p[0]), float(p[1])))
	return P
