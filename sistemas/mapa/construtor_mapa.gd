class_name ConstrutorMapa
extends Node3D
## Monta a cena a partir de uma receita (JSON, v2; a v1 da Prova 1 é convertida na leitura).
## Entrada: caminho da receita e nível de qualidade. Saída: nós 3D filhos + sinal mapa_construido.
## Não guarda regra de jogo: só traduz a receita em cena. Reconstruir é barato e não destrutivo.

signal mapa_construido(info: Dictionary)

const NIVEIS := ["baixo", "medio", "alto"]
const PEDACO_CASAS := 3  # paredes e pisos em pedaços de 3 x 3 casas (limite de luzes por malha)

@export_file("*.json") var receita: String = "res://mapas/sala_teste.json"
@export_enum("baixo", "medio", "alto") var nivel: String = "medio"

## A receita carregada (v2) e a grade dela. Outros módulos leem daqui; ninguém escreve direto.
var dados: Dictionary = {}
var grade: Grade = Grade.new()

var _raiz: Node3D
var _mats: Dictionary = {}
var _mat_padrao: StandardMaterial3D
var _construcoes: Dictionary = {}  # id -> Node3D
var _ja_montou := false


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
	for t in dados.get("tokens_iniciais", []):
		_criar_token(t)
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
	if al.tudo or al.secoes.any(func(s): return s != "construcoes"):
		montar(dados)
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
	var r := MalhaEstrutura.construir(c, _mats, PEDACO_CASAS * grade.lado_m, _material_padrao())
	_raiz.add_child(r.no)
	_construcoes[String(c.get("id", ""))] = r.no
	return r.pecas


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
func _aplicar_qualidade() -> void:
	if not is_inside_tree():
		return
	var vp := get_viewport()
	if vp:
		vp.msaa_3d = Viewport.MSAA_4X if nivel == "alto" else Viewport.MSAA_DISABLED
	# SSAO só no alto. No Godot 4.8 funciona no Compatibility (não no Mobile); nos outros níveis não custa nada.
	# sol e lua da cena: sem sombra no baixo, 2 faixas no médio, 4 no alto
	if get_parent():
		for luz in get_parent().find_children("*", "DirectionalLight3D", true, false):
			var d := luz as DirectionalLight3D
			d.shadow_enabled = nivel != "baixo"
			d.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if nivel == "alto" else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	var mundo := get_world_3d()
	if mundo and mundo.environment:
		mundo.environment.ssao_enabled = nivel == "alto"
		mundo.environment.ssao_intensity = 1.6
		mundo.environment.ssao_radius = 0.8


# ---------- materiais ----------
func _criar_materiais(defs: Dictionary) -> Dictionary:
	var saida := {}
	for nome in defs:
		var d: Dictionary = defs[nome]
		var base: String = d.get("textura", "")
		var m := StandardMaterial3D.new()
		var arq_cor := base + ("_cor512.jpg" if nivel == "baixo" else "_cor.jpg")
		if ResourceLoader.exists(arq_cor):
			m.albedo_texture = load(arq_cor)
		m.albedo_color = Color.from_string(d.get("tinta", "#ffffff"), Color.WHITE)
		m.roughness = 0.9
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE / float(d.get("metros_por_repeticao", 2.0))
		if nivel != "baixo" and ResourceLoader.exists(base + "_normal.jpg"):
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
	if nivel == "baixo" and ResourceLoader.exists(base + "_baixo.glb"):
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
	t.shadow_enabled = nivel != "baixo"
	_raiz.add_child(t)


# ---------- tokens ----------
func _criar_token(t: Dictionary) -> void:
	var tk := TokenEmPe.new()
	tk.name = String(t.get("nome", "Token"))
	var img := String(t.get("imagem", ""))
	tk.imagem = load(img) if img != "" and ResourceLoader.exists(img) else null
	tk.altura_m = float(t.get("altura_m", 1.8))
	var tamanho := int(t.get("tamanho", 1))
	tk.raio_base_m = grade.lado_m * tamanho * 0.4
	var casa: Array = t.get("casa", [0, 0])
	var c := grade.centro(Vector2i(int(casa[0]), int(casa[1])), tamanho)
	tk.position = Vector3(c.x, 0.0, c.y)
	_raiz.add_child(tk)
