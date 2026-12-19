class_name TokensMapa
extends RefCounted
## Os tokens em pé do mapa (parte do ConstrutorMapa): cria os nós a partir da receita e do estado, anda
## pelo caminho do estado (tween casa a casa), esconde o token acima do corte da casa onde ele está e acha
## o token sob o mouse. Não guarda regra: o caminho e a casa vêm do EstadoMesa.

var _cm: ConstrutorMapa
var _raiz: Node3D
var _nos := {}  ## id do token -> TokenEmPe
var _casas := {}  ## id -> [lugar, construção]: procurar entre 140 casas custava ~1,4 ms por token


func _init(cm: ConstrutorMapa) -> void:
	_cm = cm


func ids() -> Array:
	return _nos.keys()


func no(id: String) -> Node3D:
	var n: Node3D = _nos.get(id)
	return n if is_instance_valid(n) else null


## A receita mudou: a casa sob cada token é procurada de novo.
func esquecer_casas() -> void:
	_casas.clear()


## O corte mudou: cada token aparece ou some de novo.
func reaplicar_cortes() -> void:
	for id in _nos:
		corte(id)


## Leva o token à casa do estado, passando pelas casas do caminho.
func andar(id: String) -> void:
	var tk: TokenEmPe = _nos.get(id)
	if not is_instance_valid(tk) or _cm.estado == null or not _cm.estado.tokens.has(id):
		return
	var e: Dictionary = _cm.estado.tokens[id]
	var tam := int(e.tamanho)
	var cam: Array = e.get("caminho", [])
	var cotas: Array = e.get("cotas", [])
	corte(id)
	if cam.is_empty() or not _cm.is_inside_tree():
		tk.position = _pos(e.casa, tam, float(e.cota))
		return
	var tw := ConstrutorMapa._trocar_tween(tk)
	for i in range(1, cam.size()):
		var y := float(cotas[i]) if i < cotas.size() else float(e.cota)
		var y_antes := float(cotas[i - 1]) if i - 1 < cotas.size() else y
		# escada: o pulo do pé ao topo leva o tempo das casas que ela atravessa
		var tempo := ConstrutorMapa.TEMPO_CASA * (Caminho._pulo(cam[i - 1], cam[i]) if absf(y - y_antes) > 0.01 else 1)
		tw.tween_property(tk, "position", _pos(cam[i], tam, y), tempo)




func _pos(casa: Vector2i, tamanho: int, y := 0.0) -> Vector3:
	var c := _cm.grade.centro(casa, tamanho)
	return Vector3(c.x, y, c.y)


## Token num andar acima do corte da casa em que ele está fica escondido (junto com o andar).
func corte(id: String) -> void:
	var tk: Node3D = _nos.get(id)
	if is_instance_valid(tk) and _cm.estado and _cm.estado.tokens.has(id):
		tk.visible = no_corte(id)


## A construção sob o token (guardada enquanto ele não sai da casa da grade e a receita não muda).
func _construcao(id: String, e: Dictionary) -> String:
	var lugar := Vector3i(e.casa.x, e.casa.y, int(e.tamanho))
	var c: Array = _casas.get(id, [])
	if c.is_empty() or c[0] != lugar:
		c = [lugar, EdicaoAndares.construcao_em(_cm.dados, _cm.grade.centro(e.casa, int(e.tamanho)))]
		_casas[id] = c
	return c[1]


## O token está abaixo do corte (da casa onde ele está; fora de casa, do corte geral)?
func no_corte(id: String) -> bool:
	if _cm.estado == null or not _cm.estado.tokens.has(id):
		return true
	var e: Dictionary = _cm.estado.tokens[id]
	var casa := _construcao(id, e)
	var limite := _cm.corte_de(casa) if casa != "" else _cm.corte_m
	var y_tk := float(e.cota)
	if y_tk <= limite + ConstrutorMapa.FOLGA_CORTE:
		return true
	# num degrau da escada (entre dois andares): aparece para quem olha o andar de baixo da escada (e o
	# de cima). Em cima do telhado (acima do último andar) ou num andar cortado: escondido.
	if casa == "":
		return typeof(_cm.dados.get("terreno")) == TYPE_DICTIONARY  # no relevo, fora de casa: sempre aparece
	for c in _cm.dados.get("construcoes", []):
		if String(c.get("id", "")) == casa:
			var y := Construcoes.base(c)
			var abaixo := -INF  # o andar logo abaixo do token
			var acima := INF    # o andar logo acima
			for a in c.get("andares", []):
				var ya := y + float(a.get("cota_m", 0))
				if absf(ya - y_tk) < 0.05:
					return false
				if ya < y_tk:
					abaixo = maxf(abaixo, ya)
				else:
					acima = minf(acima, ya)
			return acima < INF and abaixo <= limite + ConstrutorMapa.FOLGA_CORTE
	return false


## A cota (m) do token no estado, ou 0.
func cota(id: String) -> float:
	return float(_cm.estado.tokens[id].cota) if _cm.estado and _cm.estado.tokens.has(id) else 0.0


# ---------- tokens ----------
## O token visível mais perto do mouse na tela (o boneco inteiro, da base à cabeça), até raio px; "" se nenhum.
## Acha também token fora do andar que se vê (por exemplo, sobrou num andar apagado).
func na_tela(cam: Camera3D, tela: Vector2, raio := 28.0) -> String:
	var melhor := ""
	var dist := raio
	for id in _nos:
		var tk: Node3D = _nos[id]
		if not is_instance_valid(tk) or not tk.is_visible_in_tree():
			continue
		var base := tk.global_position
		var cabeca := base + Vector3.UP * float(tk.get("altura_m"))
		if cam.is_position_behind(base) or cam.is_position_behind(cabeca):
			continue
		var a := cam.unproject_position(base)
		var b := cam.unproject_position(cabeca)
		var q := Geometry2D.get_closest_point_to_segment(tela, a, b)
		if q.distance_to(tela) < dist:
			dist = q.distance_to(tela)
			melhor = String(id)
	return melhor


func criar(raiz: Node3D) -> void:
	_raiz = raiz
	_casas.clear()
	for id in _nos:
		var velho: Node = _nos[id]
		if is_instance_valid(velho):
			velho.get_parent().remove_child(velho)
			velho.queue_free()
	_nos.clear()
	for t in _cm.dados.get("tokens_iniciais", []):
		_criar_um(t)


func _criar_um(t: Dictionary) -> void:
	var tk := TokenEmPe.new()
	tk.name = String(t.get("nome", "Token"))
	var img := String(t.get("imagem", ""))
	tk.imagem = load(img) if img != "" and ResourceLoader.exists(img) else null
	tk.altura_m = float(t.get("altura_m", 1.8))
	var tamanho := int(t.get("tamanho", 1))
	tk.raio_base_m = _cm.grade.lado_m * tamanho * 0.4
	var casa: Array = t.get("casa", [0, 0])
	var id := String(t.get("id", tk.name))
	var onde := Vector2i(int(casa[0]), int(casa[1]))
	var y_tk := float(t.get("cota_m", 0))
	if _cm.estado and _cm.estado.tokens.has(id):
		onde = _cm.estado.tokens[id].casa
		y_tk = float(_cm.estado.tokens[id].cota)
	tk.position = _pos(onde, tamanho, y_tk)
	_raiz.add_child(tk)
	_nos[id] = tk
	corte(id)
