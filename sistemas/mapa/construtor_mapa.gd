class_name ConstrutorMapa
extends Node3D
## Monta a cena a partir de uma receita (JSON, v2; a v1 da Prova 1 é convertida na leitura).
## Entrada: caminho da receita e nível de qualidade. Saída: nós 3D filhos + sinal mapa_construido.
## Não guarda regra de jogo: só traduz a receita em cena. Reconstruir é barato e não destrutivo.

signal mapa_construido(info: Dictionary)

const NIVEIS := ["baixo", "medio", "alto"]
const ABRE_PORTA := PI * 0.5  # a folha gira 90° em volta da dobradiça
const TEMPO_PORTA := 0.35
const TEMPO_CASA := 0.12  # o token leva isso para passar de uma casa à outra

@export_file("*.json") var receita: String = "res://mapas/sala_teste.json"
@export_enum("baixo", "medio", "alto") var nivel: String = "medio"
## Lado (m) dos pedaços em que paredes e pisos são juntados: cada pedaço vira 1 desenho por material.
## Maior = menos desenhos (e menos passadas de sombra); menor = recorte melhor fora da tela.
@export var pedaco_m := 8.0

## A receita carregada (v2) e a grade dela. Outros módulos leem daqui; ninguém escreve direto.
var dados: Dictionary = {}
var grade: Grade = Grade.new()

var _raiz: Node3D
var _mats: Dictionary = {}
var _mat_padrao: StandardMaterial3D
var _construcoes: Dictionary = {}  # id -> Node3D
var _folhas: Dictionary = {}  # id da abertura -> Node3D (com um pivô por folha)
var _tokens: Dictionary = {}  # id do token -> TokenEmPe
var _tochas: Array = []
var _luz_pintada := false
var _ja_montou := false

## Corte de visão: altura (m, no mundo) do andar que se vê. Andares acima dela ficam escondidos,
## com as portas e janelas deles. INF = tudo aparece. Esconder não refaz malha nenhuma.
var corte_m := INF:
	set(v):
		if is_equal_approx(v, corte_m):
			return
		corte_m = v
		for id in _construcoes:
			_aplicar_corte(_construcoes[id])
		for id in _tokens:
			_corte_token(id)

## Estado da partida (portas abertas, onde os tokens estão). Sem ele vale a receita (estado inicial).
var estado: EstadoMesa:
	set(v):
		if estado and estado.mudou.is_connected(_ao_mudar_estado):
			estado.mudou.disconnect(_ao_mudar_estado)
		estado = v
		if estado:
			estado.mudou.connect(_ao_mudar_estado)


func _ready() -> void:
	construir.call_deferred()  # espera os outros nós ligarem o sinal


func trocar_nivel(novo: String) -> void:
	if novo in NIVEIS and novo != nivel:
		nivel = novo
		if dados.is_empty():
			construir()
		else:
			montar(dados)  # mantém o que foi editado e ainda não foi gravado


## Lê a receita do arquivo e monta tudo.
func construir() -> void:
	if receita == "":
		return  # quem monta é outro módulo (por exemplo, o editor)
	var r := Receita.ler(receita)
	for a in r.avisos:
		print("Receita: ", a)
	for e in r.erros:
		push_error("Receita %s: %s" % [receita, e])
	if not r.erros.is_empty():
		return
	montar(r.dados)


## Monta a partir de uma receita já carregada (o editor e os testes usam esta).
func montar(receita_v2: Dictionary) -> void:
	dados = receita_v2
	grade = Grade.de_receita(dados)
	if is_instance_valid(_raiz):
		remove_child(_raiz)
		_raiz.queue_free()
	_raiz = Node3D.new()
	_raiz.name = "Mapa"
	add_child(_raiz)
	_construcoes.clear()
	_folhas.clear()
	_tokens.clear()
	_tochas.clear()

	_aplicar_qualidade()
	_mats = _criar_materiais(dados.get("materiais", {}))
	var n_pecas := 0
	for c in dados.get("construcoes", []):
		n_pecas += _montar_construcao(c)
	var n_obj := 0
	for o in dados.get("objetos", []):
		if _criar_objeto(o):
			n_obj += 1
	for l in dados.get("luzes", []):
		_criar_luz(l)
	_criar_tokens()
	var caixa := caixa_construcoes()
	mapa_construido.emit({
		"nivel": nivel,
		"pedacos": n_pecas,
		"objetos": n_obj,
		"centro": caixa.get_center(),
		"primeira": not _ja_montou,
	})
	_ja_montou = true


## Refaz só o que um lote do Histórico mexeu. Construções: só as tocadas; o resto: tudo.
func atualizar(lote: Dictionary, _sentido := 1) -> void:
	var al := Historico.alcance(lote)
	if al.tudo or al.secoes.any(func(x): return x != "construcoes" and x != "tokens_iniciais"):
		montar(dados)
		return
	if "tokens_iniciais" in al.secoes:
		_criar_tokens()
	if not "construcoes" in al.secoes:
		return
	var ids := {}
	for i in al.ids:
		ids[i] = true
	var existentes := {}
	for c in dados.get("construcoes", []):
		var id := String(c.get("id", ""))
		existentes[id] = true
		if ids.has(id) or not _construcoes.has(id):
			_tirar_construcao(id)
			_montar_construcao(c)
	for id in _construcoes.keys():
		if not existentes.has(id):
			_tirar_construcao(id)


## Caixa (AABB) dos nós de todas as construções, no mundo.
func caixa_construcoes() -> AABB:
	var caixa := AABB()
	var tem := false
	for c in dados.get("construcoes", []):
		var pos: Array = c.get("pos", [0, 0, 0])
		var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(float(c.get("giro", 0)))), Vector3(float(pos[0]), float(pos[1]), float(pos[2])))
		for a in c.get("andares", []):
			for nn in a.get("nos", []):
				var p: Vector3 = xf * Vector3(float(nn.p[0]), float(a.get("cota_m", 0)), float(nn.p[1]))
				caixa = caixa.expand(p) if tem else AABB(p, Vector3.ZERO)
				tem = true
	return caixa


func _montar_construcao(c: Dictionary) -> int:
	var r := MalhaEstrutura.construir(c, _mats, pedaco_m, _material_padrao())
	_raiz.add_child(r.no)
	_construcoes[String(c.get("id", ""))] = r.no
	_aplicar_corte(r.no)
	for id in r.folhas:
		_folhas[id] = r.folhas[id]
		_por_folha(id, false)
	return r.pecas


func _aplicar_corte(no: Node3D) -> void:
	if not is_instance_valid(no):
		return
	for filho in no.get_children():
		var andar := filho as Node3D
		if andar and andar.name.begins_with("Andar_"):
			andar.visible = no.position.y + andar.position.y <= corte_m + 0.01


## Andares que aparecem com o corte atual (para os testes e o painel): nomes dos nós.
func andares_visiveis() -> Array:
	var saida: Array = []
	for id in _construcoes:
		var no: Node3D = _construcoes[id]
		if is_instance_valid(no):
			for filho in no.get_children():
				if filho.name.begins_with("Andar_") and (filho as Node3D).visible:
					saida.append("%s/%s" % [id, filho.name])
	return saida


func _tirar_construcao(id: String) -> void:
	if _construcoes.has(id):
		var no: Node = _construcoes[id]
		if is_instance_valid(no):
			no.get_parent().remove_child(no)
			no.queue_free()
		_construcoes.erase(id)


## Material de quem não tem material definido na receita: cinza neutro.
func _material_padrao() -> StandardMaterial3D:
	if _mat_padrao == null:
		_mat_padrao = StandardMaterial3D.new()
		_mat_padrao.albedo_color = Color(0.72, 0.7, 0.66)
		_mat_padrao.roughness = 0.95
	return _mat_padrao


# ---------- qualidade ----------
## Os ajustes do nível atual (tabela em Qualidade).
func ajustes() -> Dictionary:
	return Qualidade.de(nivel)


func _aplicar_qualidade() -> void:
	if not is_inside_tree():
		return
	var q := ajustes()
	var vp := get_viewport()
	if vp:
		vp.msaa_3d = q.msaa
	# sol e lua da cena. SSAO funciona no Compatibility do Godot 4.8 (não no Mobile).
	if get_parent():
		for luz in get_parent().find_children("*", "DirectionalLight3D", true, false):
			var d := luz as DirectionalLight3D
			d.shadow_enabled = q.sombra_sol
			d.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q.divisoes_sol == 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	var mundo := get_world_3d()
	if mundo and mundo.environment:
		mundo.environment.ssao_enabled = q.ssao
		mundo.environment.ssao_intensity = 1.6
		mundo.environment.ssao_radius = 0.8


# ---------- materiais ----------
func _criar_materiais(defs: Dictionary) -> Dictionary:
	var saida := {}
	for nome in defs:
		var d: Dictionary = defs[nome]
		var base: String = d.get("textura", "")
		var m := StandardMaterial3D.new()
		var arq_cor := base + String(ajustes().textura_cor)
		if ResourceLoader.exists(arq_cor):
			m.albedo_texture = load(arq_cor)
		m.albedo_color = Color.from_string(d.get("tinta", "#ffffff"), Color.WHITE)
		m.roughness = 0.9
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE / float(d.get("metros_por_repeticao", 2.0))
		if ajustes().normal and ResourceLoader.exists(base + "_normal.jpg"):
			m.normal_enabled = true
			m.normal_texture = load(base + "_normal.jpg")
			m.normal_scale = 1.0
		saida[nome] = m
	return saida


static func _vec3(a: Variant, padrao := Vector3.ZERO) -> Vector3:
	if typeof(a) != TYPE_ARRAY or a.size() < 3:
		return padrao
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


# ---------- objetos ----------
func _criar_objeto(o: Dictionary) -> bool:
	var base: String = o.get("modelo", "")
	var arq := base + ".glb"
	if ajustes().modelo_baixo and ResourceLoader.exists(base + "_baixo.glb"):
		arq = base + "_baixo.glb"
	if not ResourceLoader.exists(arq):
		push_warning("Modelo não encontrado: %s" % arq)
		return false
	var cena: PackedScene = load(arq)
	var inst := cena.instantiate() as Node3D
	inst.name = String(o.get("id", "objeto"))
	inst.position = _vec3(o.get("pos"))
	inst.rotation_degrees.y = float(o.get("giro", 0.0))
	inst.scale = Vector3.ONE * float(o.get("escala", 1.0))
	_raiz.add_child(inst)
	return true


# ---------- luzes ----------
func _criar_luz(l: Dictionary) -> void:
	if l.get("tipo", "") != "tocha":
		return
	var t := Tocha.new()
	t.name = String(l.get("id", "luz"))
	t.position = _vec3(l.get("pos"), Vector3(0, 2, 0))
	t.light_color = Color.from_string(l.get("cor", "#ffad5c"), Color.ORANGE)
	t.omni_range = float(l.get("alcance_m", 8.0))
	t.energia_base = float(l.get("energia", 2.0))
	t.shadow_enabled = ajustes().sombra_tochas
	t.pintada = _luz_pintada
	_raiz.add_child(t)
	_tochas.append(t)


## No nível baixo a CamadaVisao pinta a luz das tochas (sem vazar parede); a luz real fica apagada.
func pintar_luzes(sim: bool) -> void:
	_luz_pintada = sim
	for t in _tochas:
		if is_instance_valid(t):
			t.pintada = sim


func ids_tokens() -> Array:
	return _tokens.keys()


func token_no(id: String) -> Node3D:
	var no: Node3D = _tokens.get(id)
	return no if is_instance_valid(no) else null


# ---------- estado da partida ----------
func _ao_mudar_estado(o_que: String, id: String) -> void:
	if o_que == "porta":
		_por_folha(id, true)
	elif o_que == "token":
		_andar_token(id)


## Gira as folhas da porta conforme o estado (com animação ou na hora). Porta dupla: as duas folhas.
func _por_folha(id: String, animar: bool) -> void:
	var f: Node3D = _folhas.get(id)
	if not is_instance_valid(f) or String(f.get_meta("tipo", "")) != "porta":
		return
	var aberta := estado.porta_aberta(id) if estado else false
	for piv in f.get_children():
		if not piv.has_meta("sentido"):
			continue
		var alvo: float = float(piv.get_meta("giro_fechada")) + (ABRE_PORTA * float(piv.get_meta("sentido")) if aberta else 0.0)
		if animar and is_inside_tree():
			_trocar_tween(piv).tween_property(piv, "rotation:y", alvo, TEMPO_PORTA).set_trans(Tween.TRANS_SINE)
		else:
			piv.rotation.y = alvo


## Leva o token à casa do estado, passando pelas casas do caminho.
func _andar_token(id: String) -> void:
	var tk: TokenEmPe = _tokens.get(id)
	if not is_instance_valid(tk) or estado == null or not estado.tokens.has(id):
		return
	var e: Dictionary = estado.tokens[id]
	var tam := int(e.tamanho)
	var cam: Array = e.get("caminho", [])
	var cotas: Array = e.get("cotas", [])
	_corte_token(id)
	if cam.is_empty() or not is_inside_tree():
		tk.position = _pos_token(e.casa, tam, float(e.cota))
		return
	var tw := _trocar_tween(tk)
	for i in range(1, cam.size()):
		var y := float(cotas[i]) if i < cotas.size() else float(e.cota)
		var y_antes := float(cotas[i - 1]) if i - 1 < cotas.size() else y
		# escada: o pulo do pé ao topo leva o tempo das casas que ela atravessa
		var tempo := TEMPO_CASA * (Caminho._pulo(cam[i - 1], cam[i]) if absf(y - y_antes) > 0.01 else 1)
		tw.tween_property(tk, "position", _pos_token(cam[i], tam, y), tempo)


## Tween preso ao próprio nó (morre junto se o nó for refeito); o anterior é parado.
static func _trocar_tween(no: Node) -> Tween:
	if no.has_meta("tween"):
		var velho: Tween = no.get_meta("tween")
		if velho and velho.is_valid():
			velho.kill()
	var tw := no.create_tween()
	no.set_meta("tween", tw)
	return tw


func _pos_token(casa: Vector2i, tamanho: int, cota := 0.0) -> Vector3:
	var c := grade.centro(casa, tamanho)
	return Vector3(c.x, cota, c.y)


## Token num andar acima do corte fica escondido (junto com o andar).
func _corte_token(id: String) -> void:
	var tk: Node3D = _tokens.get(id)
	if is_instance_valid(tk) and estado and estado.tokens.has(id):
		tk.visible = float(estado.tokens[id].cota) <= corte_m + 0.01


## A cota (m) do token no estado, ou 0.
func cota_token(id: String) -> float:
	return float(estado.tokens[id].cota) if estado and estado.tokens.has(id) else 0.0


# ---------- tokens ----------
func _criar_tokens() -> void:
	for id in _tokens:
		var velho: Node = _tokens[id]
		if is_instance_valid(velho):
			velho.get_parent().remove_child(velho)
			velho.queue_free()
	_tokens.clear()
	for t in dados.get("tokens_iniciais", []):
		_criar_token(t)


func _criar_token(t: Dictionary) -> void:
	var tk := TokenEmPe.new()
	tk.name = String(t.get("nome", "Token"))
	var img := String(t.get("imagem", ""))
	tk.imagem = load(img) if img != "" and ResourceLoader.exists(img) else null
	tk.altura_m = float(t.get("altura_m", 1.8))
	var tamanho := int(t.get("tamanho", 1))
	tk.raio_base_m = grade.lado_m * tamanho * 0.4
	var casa: Array = t.get("casa", [0, 0])
	var id := String(t.get("id", tk.name))
	var onde := Vector2i(int(casa[0]), int(casa[1]))
	var cota := float(t.get("cota_m", 0))
	if estado and estado.tokens.has(id):
		onde = estado.tokens[id].casa
		cota = float(estado.tokens[id].cota)
	tk.position = _pos_token(onde, tamanho, cota)
	_raiz.add_child(tk)
	_tokens[id] = tk
	_corte_token(id)
