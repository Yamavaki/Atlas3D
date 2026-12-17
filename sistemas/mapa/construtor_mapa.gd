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


func _ready() -> void:
	construir.call_deferred()  # espera os outros nós ligarem o sinal


func trocar_nivel(novo: String) -> void:
	if novo in NIVEIS and novo != nivel:
		nivel = novo
		construir()


## Lê a receita do arquivo e monta tudo.
func construir() -> void:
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

	_aplicar_qualidade()
	var mats := _criar_materiais(dados.get("materiais", {}))
	var pedaco_m := PEDACO_CASAS * grade.lado_m
	var n_pecas := 0
	var caixa := AABB()
	var tem_caixa := false
	for c in dados.get("construcoes", []):
		var r := MalhaEstrutura.construir(c, mats, pedaco_m)
		_raiz.add_child(r.no)
		n_pecas += r.pecas
		for a in c.get("andares", []):
			for nn in a.get("nos", []):
				var p: Vector3 = r.no.transform * Vector3(float(nn.p[0]), 0, float(nn.p[1]))
				if tem_caixa:
					caixa = caixa.expand(p)
				else:
					caixa = AABB(p, Vector3.ZERO)
					tem_caixa = true
	var n_obj := 0
	for o in dados.get("objetos", []):
		if _criar_objeto(o):
			n_obj += 1
	for l in dados.get("luzes", []):
		_criar_luz(l)
	for t in dados.get("tokens_iniciais", []):
		_criar_token(t)
	mapa_construido.emit({
		"nivel": nivel,
		"pedacos": n_pecas,
		"objetos": n_obj,
		"centro": caixa.get_center() if tem_caixa else Vector3.ZERO,
	})


# ---------- qualidade ----------
func _aplicar_qualidade() -> void:
	if not is_inside_tree():
		return
	var vp := get_viewport()
	if vp:
		vp.msaa_3d = Viewport.MSAA_4X if nivel == "alto" else Viewport.MSAA_DISABLED
	# SSAO só no alto. No Godot 4.8 funciona no Compatibility (não no Mobile); nos outros níveis não custa nada.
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
