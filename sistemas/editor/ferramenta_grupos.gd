class_name FerramentaGrupos
extends FerramentaBase
## Modo Grupos (F3): escolher, juntar e mexer em grupos (casa, mobília, quarteirão, reino). As contas são
## do Grupos (nucleo/estruturas); aqui só se lê o mouse, mostra a seleção e pede.
## Entrada: mouse, teclas e o painel. Saída: lotes para o EditorCena (cada ação é um passo do Desfazer).
##
##   Clique: escolhe o grupo de fora da peça debaixo do mouse (Alt+clique: a peça sozinha). Shift+clique
##   soma ou tira da seleção. Arrastar a seleção: move (na grade; Alt solto). [ e ]: gira 15° (Shift 90°).
##   Ctrl+G agrupa, Ctrl+Shift+G desagrupa, Ctrl+D duplica, Delete apaga. Grupo travado não se escolhe
##   pelo mapa (só pela lista do painel) nem se mexe.

signal selecao_mudou

const COR_SELECAO := Color(1.0, 0.78, 0.25, 0.95)
const COR_ARRASTO := Color(1.0, 1.0, 1.0, 0.7)
const GIRO := 15.0

var selecao: Array = []  ## ids (grupos ou peças da raiz) escolhidos

var _apertou_em := Vector2.INF  ## mundo (x, z) onde o botão desceu em cima da seleção
var _arrasto := Vector2.ZERO  ## deslocamento de agora (mundo), já na grade
var _arrastando := false


func modos() -> Array:
	return ["grupos"]


func dica() -> String:
	if selecao.is_empty():
		return "Clique numa casa ou peça para escolher o grupo dela · Alt+clique: só a peça · Shift+clique: soma"
	return "Arraste para mover · [ ] gira 15° (Shift 90°) · Ctrl+G agrupa · Ctrl+Shift+G desagrupa · Ctrl+D duplica · Delete apaga"


func cancelar() -> void:
	_arrastando = false
	_apertou_em = Vector2.INF
	_arrasto = Vector2.ZERO


# ------------------------------------------------------------------ pedidos (também usados pelos testes e pelo painel)
## Escolhe os ids (troca a seleção; somar = junta com a de agora, e tira quem já estava).
func escolher(ids: Array, somar := false) -> void:
	var nova: Array = selecao.duplicate() if somar else []
	for id in ids:
		if somar and id in nova:
			nova.erase(id)
		elif not id in nova:
			nova.append(id)
	selecao = nova.filter(func(x): return Grupos.lista_da_peca(editor.dados, String(x)) != "")
	selecao_mudou.emit()
	_refazer_previa()


## O que o clique em p (mundo, x e z) escolhe: o grupo de fora (travado não conta), ou a peça sozinha.
## "" se não há peça ali.
func alvo_em(p: Vector2, so_a_peca := false) -> String:
	var peca := _peca_em(p)
	if peca == "" or so_a_peca:
		return peca
	var raiz := Grupos.raiz_de(editor.dados, peca)
	if raiz != peca and bool(Grupos.de(editor.dados, raiz).get("travado", false)):
		return ""
	return raiz


func agrupar() -> bool:
	if selecao.size() < 1:
		return false
	var r := Grupos.criar(editor.dados, selecao)
	if not editor.aplicar(r):
		return false
	escolher([r.grupo])
	return true


func desagrupar() -> bool:
	var feito := false
	var soltos: Array = []
	for id in selecao.duplicate():
		var g := Grupos.de(editor.dados, String(id))
		if g.is_empty():
			soltos.append(id)
			continue
		var membros: Array = g.get("membros", []).duplicate()
		if editor.aplicar(Grupos.desagrupar(editor.dados, String(id))):
			soltos.append_array(membros)
			feito = true
	escolher(soltos)
	return feito


func duplicar() -> bool:
	if selecao.is_empty() or _travada():
		return false
	var lado := editor.grade.lado_m
	var r := Grupos.duplicar(editor.dados, selecao, Vector3(lado * 2.0, 0.0, lado * 2.0))
	if not editor.aplicar(r):
		return false
	escolher(r.novos)
	return true


func apagar() -> bool:
	if selecao.is_empty() or _travada():
		return false
	if not editor.aplicar(Grupos.apagar(editor.dados, selecao)):
		return false
	escolher([])
	return true


func mover(delta: Vector3, giro := 0.0) -> bool:
	if selecao.is_empty() or _travada():
		return false
	var ok := editor.aplicar(Grupos.mover(editor.dados, selecao, delta, giro, "Girar" if absf(giro) > 0.0 else "Mover"))
	_refazer_previa()
	return ok


## Algum escolhido (ou o grupo de fora dele) está travado?
func _travada() -> bool:
	for id in selecao:
		var g := Grupos.de(editor.dados, String(id))
		if bool(g.get("travado", false)):
			return true
		var raiz := Grupos.raiz_de(editor.dados, String(id))
		if raiz != String(id) and bool(Grupos.de(editor.dados, raiz).get("travado", false)):
			return true
	return false


# ------------------------------------------------------------------ mouse e teclas
func _unhandled_input(e: InputEvent) -> void:
	if not ativa() or editor.historico == null:
		return
	if e is InputEventMouseMotion:
		mouse_tela = e.position
		if _apertou_em != Vector2.INF:
			var p := _no_mundo(mouse_tela)
			if p != Vector2.INF:
				var d := p - _apertou_em
				if not _arrastando and d.length() > editor.grade.lado_m * 0.4:
					_arrastando = true
				if _arrastando:
					var lado := editor.grade.lado_m
					_arrasto = d if Input.is_key_pressed(KEY_ALT) else Vector2(snappedf(d.x, lado), snappedf(d.y, lado))
					_refazer_previa()
	elif e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		mouse_tela = b.position
		if b.button_index != MOUSE_BUTTON_LEFT:
			if _clique_direito(b):
				editor.cancelar.emit()
			return
		get_viewport().set_input_as_handled()
		var p := _no_mundo(mouse_tela)
		if b.pressed:
			get_viewport().gui_release_focus()
			var alvo := alvo_em(p, b.alt_pressed) if p != Vector2.INF else ""
			if b.shift_pressed:
				if alvo != "":
					escolher([alvo], true)
			elif alvo != "" and (alvo in selecao or Grupos.raiz_de(editor.dados, alvo) in selecao):
				_apertou_em = p  # em cima da seleção: pode arrastar
			else:
				escolher([alvo] if alvo != "" else [])
				if alvo != "":
					_apertou_em = p
		else:
			if _arrastando and not _arrasto.is_zero_approx():
				mover(Vector3(_arrasto.x, 0.0, _arrasto.y))
			cancelar()
			_refazer_previa()
	elif e is InputEventKey and e.pressed and not e.echo:
		var k := e as InputEventKey
		var feito := true
		if k.ctrl_pressed or k.meta_pressed:
			match k.physical_keycode:
				KEY_G:
					if k.shift_pressed:
						desagrupar()
					else:
						agrupar()
				KEY_D:
					duplicar()
				_:
					feito = false
		else:
			match k.physical_keycode:
				KEY_DELETE, KEY_BACKSPACE:
					apagar()
				KEY_BRACKETLEFT:
					mover(Vector3.ZERO, -(90.0 if k.shift_pressed else GIRO))
				KEY_BRACKETRIGHT:
					mover(Vector3.ZERO, 90.0 if k.shift_pressed else GIRO)
				_:
					feito = false
		if feito:
			get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ prévia (no mundo)
func _refazer_previa() -> void:
	if not _comecar_previa():
		return
	_previa.transform = Transform3D.IDENTITY  # desenha no mundo (a seleção pode ter várias casas)
	selecao = selecao.filter(func(x): return Grupos.lista_da_peca(editor.dados, String(x)) != "")
	for id in selecao:
		var r := Grupos.caixa(editor.dados, [id])
		if r.position.x == INF:
			continue
		var y := _chao(r.get_center())
		_caixa(r.grow(0.15), y, COR_SELECAO)
		if _arrastando:
			_caixa(Rect2(r.position + _arrasto, r.size).grow(0.15), y, COR_ARRASTO)
	if selecao.size() == 1 and not _so_uma_casa(String(selecao[0])):  # casa sozinha: o destaque já dá o nome
		var r1 := Grupos.caixa(editor.dados, selecao)
		if r1.position.x != INF:
			_rotular(r1.get_center(), _nome(String(selecao[0])), _chao(r1.get_center()) + 0.5)
	if _arrastando:
		medida = "%.1f m" % _arrasto.length()
	_fechar_previa()


func _so_uma_casa(id: String) -> bool:
	var pecas := Grupos.pecas(editor.dados, id) if Grupos.lista_da_peca(editor.dados, id) == Grupos.LISTA else [id]
	return pecas.size() == 1 and Grupos.lista_da_peca(editor.dados, String(pecas[0])) == "construcoes"


## Altura do chão em p (terreno, ou zero) para a caixa da seleção não ficar enterrada.
func _chao(p: Vector2) -> float:
	var t: Terreno = editor.construtor.terreno() if editor.construtor else null
	return t.altura_em(p) if t else 0.0


func _caixa(r: Rect2, y: float, cor: Color) -> void:
	var c := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		_linha_y(c[i], c[(i + 1) % 4], y, y, cor)


## Nome para mostrar: o do grupo, o da casa, ou o id.
func _nome(id: String) -> String:
	var onde := Grupos.lista_da_peca(editor.dados, id)
	var item = Receita.resolver(editor.dados, [onde, id])
	if typeof(item) == TYPE_DICTIONARY and String(item.get("nome", "")) != "":
		return String(item.nome)
	return id


# ------------------------------------------------------------------ onde está o mouse
## Ponto do mundo (x, z) debaixo do mouse: no relevo, senão no plano do andar que se vê.
func _no_mundo(tela: Vector2) -> Vector2:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return Vector2.INF
	var t: Terreno = editor.construtor.terreno() if editor.construtor else null
	var hit = t.raio(cam.project_ray_origin(tela), cam.project_ray_normal(tela)) if t else null
	if hit == null:
		hit = RaioTela.no_plano(cam, tela, editor.altura_ativa())
	return Vector2.INF if hit == null else Vector2(hit.x, hit.z)


## A peça da raiz em p: a construção com cômodo ali (ou a caixa dela), senão a luz ou o objeto mais perto.
func _peca_em(p: Vector2) -> String:
	var escondidas := Grupos.escondidas(editor.dados)  # o que não se vê não se escolhe pelo mapa
	var cid := EdicaoAndares.construcao_em(editor.dados, p)
	if cid != "" and not escondidas.has(cid):
		return cid
	for c in editor.dados.get("construcoes", []):
		if Construcoes.caixa(c, 0.3).has_point(p) and not escondidas.has(String(c.get("id", ""))):
			return String(c.get("id", ""))
	var melhor := ""
	var dist := editor.grade.lado_m * 0.8
	for lista in ["luzes", "objetos"]:
		for it in editor.dados.get(lista, []):
			var pos: Array = it.get("pos", [])
			if pos.size() < 3 or escondidas.has(String(it.get("id", ""))):
				continue
			var d := p.distance_to(Vector2(float(pos[0]), float(pos[2])))
			if d < dist:
				dist = d
				melhor = String(it.get("id", ""))
	return melhor
