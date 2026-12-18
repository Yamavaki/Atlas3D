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
var _mat_padrao: ShaderMaterial
var _construcoes: Dictionary = {}  # id -> Node3D
var _folhas: Dictionary = {}  # id da abertura -> Node3D (com um pivô por folha)
var _tokens: Dictionary = {}  # id do token -> TokenEmPe
var _tochas: Array = []
var _luz_pintada := false
var _ja_montou := false

## Corte de visão: altura (m, no mundo) do andar que se vê. Andares acima dela somem da tela, com as
## portas e janelas deles, mas continuam fazendo sombra (o sol não entra pelo andar de cima cortado).
## INF = tudo aparece. Vale para as construções sem corte próprio em "cortes". Não refaz malha nenhuma.
var corte_m := INF:
	set(v):
		if is_equal_approx(v, corte_m):
			return
		corte_m = v
		_reaplicar_cortes()

## Corte por construção: {id da construção: altura (m)}. Só a casa onde o token (ou o mestre) está
## é cortada; de fora, as outras aparecem inteiras, com todos os andares.
var cortes := {}:
	set(v):
		if v == cortes:
			return
		cortes = v
		_reaplicar_cortes()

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
	recorte.limpar()
	_cortes_sujos = true
	var n_pecas := 0
	for c in dados.get("construcoes", []):
		n_pecas += _montar_construcao(c)
	_montar_terreno()
	_montar_fundacoes()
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
	if al.tudo or al.secoes.any(func(x): return x != "construcoes" and x != "tokens_iniciais" and x != "terreno"):
		montar(dados)
		return
	if "terreno" in al.secoes:
		_atualizar_terreno(lote)
		_fundacoes_perto(lote)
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
			_montar_fundacao(c)
	for id in _construcoes.keys():
		if not existentes.has(id):
			_tirar_construcao(id)


# ------------------------------------------------------------------ terreno
var _terreno_no: Node3D
var _terreno: Terreno
var _area_terreno := Rect2()
var _mat_terreno: ShaderMaterial
var _pedacos_terreno := {}  ## Vector2i -> MeshInstance3D


## Área do terreno: a da receita (ou dos blocos) somada às casas, com folga. Rect2() = sem terreno.
func _area_do_terreno(t: Terreno) -> Rect2:
	if typeof(dados.get("terreno")) != TYPE_DICTIONARY:
		return Rect2()
	var r := t.area()
	var cx := caixa_construcoes()
	if cx.size != Vector3.ZERO:
		var casas := Rect2(Vector2(cx.position.x, cx.position.z), Vector2(cx.size.x, cx.size.z)).grow(16.0)
		r = casas if r.size == Vector2.ZERO else r.merge(casas)
	return r


func _montar_terreno() -> void:
	if is_instance_valid(_terreno_no):
		_terreno_no.queue_free()
	_terreno_no = null
	_pedacos_terreno.clear()
	_terreno = Terreno.de(dados)
	_area_terreno = _area_do_terreno(_terreno)
	if _area_terreno.size == Vector2.ZERO:
		return
	_terreno_no = Node3D.new()
	_terreno_no.name = "Terreno"
	_raiz.add_child(_terreno_no)
	_mat_terreno = _material_terreno(_terreno)
	for kp in MalhaTerreno.pedacos_da_area(_terreno, _area_terreno):
		_montar_pedaco_terreno(kp)
	_montar_agua()


func _montar_pedaco_terreno(kp: Vector2i) -> void:
	if _pedacos_terreno.has(kp) and is_instance_valid(_pedacos_terreno[kp]):
		var velho: Node = _pedacos_terreno[kp]
		velho.get_parent().remove_child(velho)  # sai já da árvore: o novo fica com o mesmo nome
		velho.queue_free()
	_pedacos_terreno.erase(kp)
	var malha := MalhaTerreno.pedaco(_terreno, kp, _area_terreno, int(ajustes().get("passo_terreno", 1)))
	if malha == null:
		return
	var mi := MeshInstance3D.new()
	mi.name = "TP_%d_%d" % [kp.x, kp.y]
	mi.mesh = malha
	mi.material_override = _mat_terreno
	_terreno_no.add_child(mi)
	_pedacos_terreno[kp] = mi


func _montar_agua() -> void:
	var velha := _terreno_no.get_node_or_null("Agua")
	if velha:
		velha.free()
	var malha := MalhaTerreno.agua(_terreno)
	if malha == null:
		return
	var mi := MeshInstance3D.new()
	mi.name = "Agua"
	mi.mesh = malha
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.16, 0.30, 0.34, 0.78)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.08
	m.metallic = 0.25
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	_terreno_no.add_child(mi)


## Material único do terreno (todas as malhas): cores das camadas nos uniforms; mudar a cor não refaz malha.
func _material_terreno(t: Terreno) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://mundo/terreno/terreno.gdshader")
	var ruido := NoiseTexture2D.new()
	ruido.width = 256
	ruido.height = 256
	ruido.seamless = true
	ruido.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.02
	ruido.noise = fn
	m.set_shader_parameter("ruido", ruido)
	_cores_terreno(m, t)
	return m


func _cores_terreno(m: ShaderMaterial, t: Terreno) -> void:
	var c1 := PackedVector3Array()
	var c2 := PackedVector3Array()
	var n := mini(t.camadas.size(), Terreno.MAX_CAMADAS)
	for k in Terreno.MAX_CAMADAS:
		var par: Array = MalhaTerreno.cores_da_camada(t.camadas[k]) if k < n else [Color.WHITE, Color.WHITE]
		var a: Color = (par[0] as Color).srgb_to_linear()  # o shader recebe cor linear (como o ALBEDO)
		var b: Color = (par[1] as Color).srgb_to_linear()
		c1.append(Vector3(a.r, a.g, a.b))
		c2.append(Vector3(b.r, b.g, b.b))
	m.set_shader_parameter("n_camadas", n)
	m.set_shader_parameter("cores", c1)
	m.set_shader_parameter("cores2", c2)


## Refaz só o que mudou: os pedaços dos blocos tocados (e vizinhos, que leem a borda), a água, as cores.
func _atualizar_terreno(lote: Dictionary) -> void:
	var novo := Terreno.de(dados)
	var area := _area_do_terreno(novo)
	if not is_instance_valid(_terreno_no) or area != _area_terreno:
		_montar_terreno()
		return
	_terreno = novo
	var refazer := {}
	var agua := false
	var cores := false
	var todos := false  ## ordem, visibilidade ou camada apagada: as máscaras de cada vértice mudam
	for o in lote.get("ops", []):
		var cam: Array = o.get("alvo", o.get("lista", []))
		if cam.size() < 2 or String(cam[0]) != "terreno":
			continue
		match String(cam[1]):
			"blocos":
				var id := String(cam[2]) if cam.size() > 2 else String(o.get("item", {}).get("id", ""))
				var k: Variant = Terreno.chave_do_id(id)
				if k == null:
					continue
				for dj in range(-1, 2):
					for di in range(-1, 2):
						refazer[MalhaTerreno.pedaco_do_bloco(k + Vector2i(di, dj))] = true
			"aguas":
				agua = true
			"camadas":
				cores = true
				var so_cor: bool = String(o.get("op", "")) == "muda" and cam.size() > 2 and o.get("para", {}).keys().all(func(x): return x in ["cor", "cor2", "nome", "material"])
				if not so_cor:
					todos = true
			_:
				_montar_terreno()
				return
	if cores:
		_cores_terreno(_mat_terreno, _terreno)
	if todos:
		for kp in _pedacos_terreno.keys():
			refazer[kp] = true
	for kp in refazer:
		if MalhaTerreno.pedacos_da_area(_terreno, _area_terreno).has(kp):
			_montar_pedaco_terreno(kp)
	if agua:
		_montar_agua()


# ------------------------------------------------------------------ fundações (casa acima do chão)
var _fundacoes := {}  ## id da construção -> MeshInstance3D
var _mat_fundacao: StandardMaterial3D


func _montar_fundacoes() -> void:
	for id in _fundacoes.keys():
		_tirar_fundacao(id)
	for c in dados.get("construcoes", []):
		_montar_fundacao(c)


## Saia de pedra embaixo da casa, onde o chão desce (só com terreno na receita).
func _montar_fundacao(c: Dictionary) -> void:
	var id := String(c.get("id", ""))
	_tirar_fundacao(id)
	if typeof(dados.get("terreno")) != TYPE_DICTIONARY:
		return
	var malha := Fundacao.malha(c, terreno())
	if malha == null:
		return
	if _mat_fundacao == null:
		_mat_fundacao = Fundacao.material()
	var mi := MeshInstance3D.new()
	mi.name = "Fundacao_" + id
	mi.mesh = malha
	mi.material_override = _mats.get("fundacao", _mat_fundacao)
	_raiz.add_child(mi)
	_fundacoes[id] = mi


func _tirar_fundacao(id: String) -> void:
	if _fundacoes.has(id):
		var no: Node = _fundacoes[id]
		if is_instance_valid(no):
			no.get_parent().remove_child(no)
			no.queue_free()
		_fundacoes.erase(id)


## Depois de mexer no chão: refaz a fundação das casas perto dos blocos tocados.
func _fundacoes_perto(lote: Dictionary) -> void:
	var t := terreno()
	var lado_bloco := t.lado * Terreno.BLOCO
	var areas: Array = []
	var tudo := false
	for o in lote.get("ops", []):
		var cam: Array = o.get("alvo", o.get("lista", []))
		if cam.is_empty():
			if String(o.get("op", "")) == "muda" and o.get("para", {}).has("terreno"):
				tudo = true
			continue
		if String(cam[0]) != "terreno":
			continue
		if cam.size() < 2:
			tudo = true
			continue
		if String(cam[1]) != "blocos":
			continue
		var bid := String(cam[2]) if cam.size() > 2 else String(o.get("item", {}).get("id", ""))
		var k: Variant = Terreno.chave_do_id(bid)
		if k == null:
			tudo = true
			continue
		var kk: Vector2i = k
		areas.append(Rect2(Vector2(kk) * lado_bloco, Vector2(lado_bloco, lado_bloco)).grow(t.lado))
	if areas.is_empty() and not tudo:
		return
	for c in dados.get("construcoes", []):
		var cx := Construcoes.caixa(c, 0.5)
		if tudo or areas.any(func(r): return r.intersects(cx)):
			_montar_fundacao(c)


## Material do terreno (a grade do editor desenha nele), ou null sem terreno.
func material_terreno() -> ShaderMaterial:
	return _mat_terreno if is_instance_valid(_terreno_no) else null


## Terreno da receita (cópia de leitura; para altura de token, objeto, etc.).
func terreno() -> Terreno:
	return _terreno if _terreno else Terreno.de(dados)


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
	var r := MalhaEstrutura.construir(c, _mats, pedaco_m, _material_padrao(), int(ajustes().get("faixas_telhado", Telhado.FAIXAS)), recorte, int(ajustes().get("passos_curva", Arco.PASSOS_QUARTO)))
	_raiz.add_child(r.no)
	_construcoes[String(c.get("id", ""))] = r.no
	_aplicar_corte(r.no)
	_cortes_sujos = true
	for id in r.folhas:
		_folhas[id] = r.folhas[id]
		_por_folha(id, false)
	return r.pecas


func _reaplicar_cortes() -> void:
	for id in _construcoes:
		_aplicar_corte(_construcoes[id])
	for id in _tokens:
		_corte_token(id)


## Altura do corte de uma construção (a dela, senão o corte geral).
func corte_de(id_construcao: String) -> float:
	return float(cortes.get(id_construcao, corte_m))


func _aplicar_corte(no: Node3D) -> void:
	if not is_instance_valid(no):
		return
	var corte := corte_de(String(no.name))
	for filho in no.get_children():
		var andar := filho as Node3D
		if andar and andar.name.begins_with("Andar_"):
			var cortado := no.position.y + andar.position.y > corte + 0.01
			andar.set_meta("cortado", cortado)
			for g in andar.find_children("*", "GeometryInstance3D", true, false):
				_so_sombra(g as GeometryInstance3D, cortado)
		elif andar and andar.name.begins_with("Telhado_"):
			# o telhado some quando o corte fica abaixo do beiral dele (olhando o último andar ou de dentro)
			var cortado := no.position.y + float(andar.get_meta("cota", 0.0)) > corte + 0.01
			andar.set_meta("cortado", cortado)
			for g in andar.find_children("*", "GeometryInstance3D", true, false):
				_so_sombra(g as GeometryInstance3D, cortado)


## Cortado: some da tela, mas quem fazia sombra continua fazendo (só sombra). Volta como era.
static func _so_sombra(g: GeometryInstance3D, cortado: bool) -> void:
	if not g.has_meta("sombra"):
		g.set_meta("sombra", g.cast_shadow)
	var antes := g.get_meta("sombra") as GeometryInstance3D.ShadowCastingSetting
	if not cortado:
		g.cast_shadow = antes
		g.visible = true
	elif antes == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		g.visible = false
	else:
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		g.visible = true


## Andares que aparecem com o corte atual (para os testes e o painel): nomes dos nós.
func andares_visiveis() -> Array:
	var saida: Array = []
	for id in _construcoes:
		var no: Node3D = _construcoes[id]
		if is_instance_valid(no):
			for filho in no.get_children():
				if filho.name.begins_with("Andar_") and not bool(filho.get_meta("cortado", false)):
					saida.append("%s/%s" % [id, filho.name])
	return saida


func _tirar_construcao(id: String) -> void:
	recorte.tirar(id)
	_tirar_fundacao(id)
	if _construcoes.has(id):
		var no: Node = _construcoes[id]
		if is_instance_valid(no):
			no.get_parent().remove_child(no)
			no.queue_free()
		_construcoes.erase(id)


## Material de quem não tem material definido na receita: cinza neutro.
func _material_padrao() -> ShaderMaterial:
	if _mat_padrao == null:
		_mat_padrao = MaterialMesa.novo(null, Color(0.72, 0.7, 0.66), 2.0, null, 0.95)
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
## Materiais que a receita pode não ter e a malha usa: o telhado sai com telha se a textura existir.
const MATERIAIS_PADRAO := {
	"telhado": {"textura": "res://assets/terceiros/texturas/telhado_telhas", "metros_por_repeticao": 2.0, "tinta": "#e6d8cc"},
	"vidro": {"vidro": true, "tinta": "#9fc3d1"},
	"madeira": {"tinta": "#6b452a"},  # caixilho do lanternim, borda do furo no telhado
}


## Vidro (telhado de vidro, lanternim, estufa): transparente e liso, sem sombra (a luz passa).
static func _vidro(tinta: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(tinta.r, tinta.g, tinta.b, 0.32)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.08
	m.metallic_specular = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _criar_materiais(receita_defs: Dictionary) -> Dictionary:
	var saida := {}
	var defs := receita_defs.duplicate()
	for nome in MATERIAIS_PADRAO:
		if not defs.has(nome):
			defs[nome] = MATERIAIS_PADRAO[nome]
	for nome in defs:
		var d: Dictionary = defs[nome]
		var base: String = d.get("textura", "")
		var arq_cor := base + String(ajustes().textura_cor)
		var cor: Texture2D = load(arq_cor) if base != "" and ResourceLoader.exists(arq_cor) else null
		var normal: Texture2D = null
		if ajustes().normal and base != "" and ResourceLoader.exists(base + "_normal.jpg"):
			normal = load(base + "_normal.jpg")
		var tinta := Color.from_string(d.get("tinta", "#ffffff"), Color.WHITE)
		if bool(d.get("vidro", false)):
			saida[nome] = _vidro(tinta)
			saida[nome + "@uv"] = saida[nome]
			continue
		saida[nome] = MaterialMesa.novo(cor, tinta, float(d.get("metros_por_repeticao", 2.0)), normal)
		# o mesmo material com a textura pela UV da malha (panos de telhado: telhas paralelas ao beiral)
		saida[nome + "@uv"] = MaterialMesa.novo(cor, tinta, float(d.get("metros_por_repeticao", 2.0)), normal, 0.9, true)
	return saida


## Recorte das paredes (como no The Sims, ver RecorteParedes): a parede virada para a câmera com cômodo
## atrás fica um toco, inteira. olhar = direção horizontal em que a câmera olha (x, z do mundo).
## Corta só o andar mais alto que aparece de cada construção, e só se o telhado dela não aparece (de fora,
## com o telhado, a casa fica inteira). foco = (x, altura do piso, z) do token ou do mouse: só a parede que
## tapa o cômodo dele corta (RecorteParedes.SEM_FOCO: todas). Muda só a textura dos cortes: não refaz malha.
func recortar(olhar: Vector2, ligado: bool, foco := RecorteParedes.SEM_FOCO) -> void:
	var pode := {}
	if ligado:
		for id in _construcoes:
			var no: Node3D = _construcoes[id]
			if not is_instance_valid(no):
				continue
			var topo := -INF
			var com_telhado := false
			for filho in no.get_children():
				if filho.name.begins_with("Andar_") and not bool(filho.get_meta("cortado", false)):
					topo = maxf(topo, no.position.y + (filho as Node3D).position.y)
				elif filho.name.begins_with("Telhado_") and not bool(filho.get_meta("cortado", false)):
					com_telhado = true
			if topo > -INF and not com_telhado:
				pode[id] = topo
	foco_ligado = ligado
	if recorte.decidir(olhar, pode, ligado, foco) or _cortes_sujos:
		_cortes_sujos = false
		_subir_cortes()


var recorte := RecorteParedes.new()
var foco_ligado := false  ## o recorte das paredes está ligado (para testes e painel)
var _cortes_sujos := true


## Leva a textura dos cortes aos materiais e baixa as folhas de porta das paredes cortadas.
func _subir_cortes() -> void:
	var todos: Array = _mats.values()
	todos.append(_material_padrao())
	for m in todos:
		MaterialMesa.cortes(m, recorte.textura)
	for id in _folhas:
		var v: Variant = _folhas[id]
		if not is_instance_valid(v):
			continue  # a peça foi refeita e a folha velha já foi liberada
		var f := v as Node3D
		var i := int(f.get_meta("parede", 0))
		var corte := recorte.altura(i) if i > 0 else RecorteParedes.SEM_CORTE
		var base := f.global_position.y
		var alt := float(f.get_meta("altura", 2.0))
		if corte >= RecorteParedes.SEM_CORTE or base + alt <= corte:
			f.scale = Vector3.ONE
			f.visible = true
		elif base >= corte - 0.05:
			f.visible = false  # janela inteira acima do toco
		else:
			f.visible = true
			f.scale = Vector3(1, (corte - base) / alt, 1)  # porta: fica da altura do toco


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


## Token num andar acima do corte da casa em que ele está fica escondido (junto com o andar).
func _corte_token(id: String) -> void:
	var tk: Node3D = _tokens.get(id)
	if is_instance_valid(tk) and estado and estado.tokens.has(id):
		tk.visible = token_no_corte(id)


## O token está abaixo do corte (da casa onde ele está; fora de casa, do corte geral)?
func token_no_corte(id: String) -> bool:
	if estado == null or not estado.tokens.has(id):
		return true
	var e: Dictionary = estado.tokens[id]
	var casa := EdicaoAndares.construcao_em(dados, grade.centro(e.casa, int(e.tamanho)))
	var corte := corte_de(casa) if casa != "" else corte_m
	var cota := float(e.cota)
	if cota <= corte + 0.01:
		return true
	# num degrau da escada (entre dois andares): aparece para quem olha o andar de baixo da escada (e o
	# de cima). Em cima do telhado (acima do último andar) ou num andar cortado: escondido.
	if casa == "":
		return typeof(dados.get("terreno")) == TYPE_DICTIONARY  # no relevo, fora de casa: sempre aparece
	for c in dados.get("construcoes", []):
		if String(c.get("id", "")) == casa:
			var y := float(c.get("pos", [0, 0, 0])[1])
			var abaixo := -INF  # o andar logo abaixo do token
			var acima := INF    # o andar logo acima
			for a in c.get("andares", []):
				var ya := y + float(a.get("cota_m", 0))
				if absf(ya - cota) < 0.05:
					return false
				if ya < cota:
					abaixo = maxf(abaixo, ya)
				else:
					acima = minf(acima, ya)
			return acima < INF and abaixo <= corte + 0.01
	return false


## A cota (m) do token no estado, ou 0.
func cota_token(id: String) -> float:
	return float(estado.tokens[id].cota) if estado and estado.tokens.has(id) else 0.0


# ---------- tokens ----------
## O token visível mais perto do mouse na tela (o boneco inteiro, da base à cabeça), até raio px; "" se nenhum.
## Acha também token fora do andar que se vê (por exemplo, sobrou num andar apagado).
func token_na_tela(cam: Camera3D, tela: Vector2, raio := 28.0) -> String:
	var melhor := ""
	var dist := raio
	for id in _tokens:
		var tk: Node3D = _tokens[id]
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
