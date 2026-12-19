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
## Os tokens em pé no mapa (nós, andar pelo caminho, esconder acima do corte).
var tokens := TokensMapa.new(self)
var _tochas: Array = []
var _sombras := SombrasTochas.new()  ## quais tochas fazem sombra (as mais perto da câmera)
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
	_sombras.name = "SombrasTochas"
	add_child(_sombras)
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
	tokens.esquecer_casas()
	grade = Grade.de_receita(dados)
	if is_instance_valid(_raiz):
		remove_child(_raiz)
		_raiz.queue_free()
	_raiz = Node3D.new()
	_raiz.name = "Mapa"
	add_child(_raiz)
	lotes = LotesDesenho.new()
	lotes.regiao = float(ajustes().get("regiao_lotes", LotesDesenho.REGIAO))
	lotes.texturas_trocadas.connect(func(_t): _camadas_sujas = true)
	_raiz.add_child(lotes)
	folhas_lote = LotesInstancias.new()
	folhas_lote.regiao = lotes.regiao
	_raiz.add_child(folhas_lote)
	_camadas_sujas = true
	_construcoes.clear()
	_objetos.clear()
	_luzes.clear()
	_versao_partes += 1
	_folhas.clear()
	_tochas.clear()
	_sombras.tochas = _tochas
	_sombras.rever()

	var tf := Time.get_ticks_usec()
	var fases := {}
	_aplicar_qualidade()
	_mats = _criar_materiais(dados.get("materiais", {}))
	tf = _fase(fases, "materiais", tf)
	recorte.limpar()
	_cortes_sujos = true
	_escondidas = Grupos.escondidas(dados)
	for c in dados.get("construcoes", []):
		if not _escondidas.has(String(c.get("id", ""))):
			_montar_construcao(c)
	tf = _fase(fases, "casas", tf)
	var n_pecas := _refazer_lotes()
	tf = _fase(fases, "lotes", tf)
	var caixa := caixa_construcoes()
	_terreno_m = MontagemTerreno.new(_raiz, _mats, int(ajustes().get("passo_terreno", 1)))
	_terreno_m.lotes = lotes
	_terreno_m.lado_textura = 512 if String(ajustes().textura_cor).begins_with("_cor512") else 1024
	_terreno_m.montar(dados, caixa)
	_terreno_m.montar_fundacoes(dados, _escondidas)
	_montar_mascara_cavernas()
	lotes.refazer()  # as fundações entram nos lotes
	tf = _fase(fases, "terreno", tf)
	var n_obj := 0
	_modulares = Modulares.resolver(dados, grade)
	for o in dados.get("objetos", []):
		if not _escondidas.has(String(o.get("id", ""))) and _criar_objeto(o):
			n_obj += 1
	for l in dados.get("luzes", []):
		if not _escondidas.has(String(l.get("id", ""))):
			_criar_luz(l)
	tf = _fase(fases, "objetos_luzes", tf)
	espalhados = LotesEspalhados.new()
	espalhados.alcance_m = float(ajustes().get("espalhados_m", 35.0))
	espalhados.modelo_baixo = bool(ajustes().modelo_baixo)
	_raiz.add_child(espalhados)
	espalhados.montar(dados, terreno())
	tf = _fase(fases, "espalhados", tf)
	if formas_m:
		formas_m.soltar()
	formas_m = MontagemFormas.new(_raiz, _mats, assar_formas, bool(ajustes().modelo_baixo))
	formas_m.montar(dados, _escondidas)
	decals = LotesDecals.new()
	decals.lotes = lotes
	decals.alcance_m = float(ajustes().get("decals_m", 60.0))
	decals.usar_camadas(lotes.textura)
	_raiz.add_child(decals)
	decals.montar(dados, _escondidas)
	decals.montar_detalhes(dados)
	tokens.criar(_raiz)
	_fase(fases, "formas_decals_tokens", tf)
	mapa_construido.emit({
		"nivel": nivel,
		"pedacos": n_pecas,
		"objetos": n_obj,
		"centro": caixa.get_center(),
		"primeira": not _ja_montou,
		"fases_ms": fases,
	})
	_ja_montou = true


## Guarda quanto a fase levou (ms) e devolve a hora de agora (para a próxima fase).
static func _fase(fases: Dictionary, nome: String, desde: int) -> int:
	var agora := Time.get_ticks_usec()
	fases[nome] = snappedf((agora - desde) / 1000.0, 0.1)
	return agora


var _escondidas := {}  ## peças de grupos desligados (Grupos.escondidas): não se desenham
## Formas modeladas (Etapa 8B): nós e o assador (fica fora do "Mapa": o cache e a fila duram entre montagens).
var formas_m: MontagemFormas
var decals: LotesDecals  ## decals soltos (B7)
var assar_formas: AssarFormas:
	get:
		if not is_instance_valid(_assar_formas):
			_assar_formas = AssarFormas.new()
			_assar_formas.name = "AssarFormas"
			add_child(_assar_formas)
		return _assar_formas
var _assar_formas: AssarFormas


func _ids_das_formas() -> Array:
	return dados.get("formas", []).map(func(f): return String(f.get("id", "")))


## Refaz só o que um lote do Histórico mexeu. Construções: só as tocadas; o resto: tudo.
func atualizar(lote: Dictionary, _sentido := 1) -> void:
	var al := Historico.alcance(lote)
	tokens.esquecer_casas()
	if al.tudo or al.secoes.any(func(x): return not x in ["construcoes", "tokens_iniciais", "terreno", "grupos", "objetos", "materiais", "luzes", "espalhados", "formas", "decals", "detalhes"]):
		montar(dados)
		return
	if "materiais" in al.secoes:
		_atualizar_materiais()  # muda na hora; casas que trocaram de material refazem abaixo
	if "terreno" in al.secoes:
		_terreno_m.atualizar(dados, lote, caixa_construcoes())
		lotes.refazer()  # fundações refeitas perto dos blocos tocados
		espalhados.no_terreno(dados, terreno(), al.ids)
	if "espalhados" in al.secoes:
		espalhados.atualizar(dados, terreno(), al.ids)
	if "tokens_iniciais" in al.secoes:
		tokens.criar(_raiz)
	if "formas" in al.secoes or "grupos" in al.secoes:
		formas_m.atualizar(dados, _ids_das_formas() if "grupos" in al.secoes else al.ids, Grupos.escondidas(dados))
		decals.formas_mudaram(dados, _ids_das_formas() if "grupos" in al.secoes else al.ids, Grupos.escondidas(dados))
	if "decals" in al.secoes:
		decals.atualizar(dados, al.ids, Grupos.escondidas(dados))
	if "detalhes" in al.secoes:
		decals.atualizar_detalhes(dados, al.ids)
	var ids := {}
	for i in al.ids:
		ids[i] = true
	if "grupos" in al.secoes:  # grupo ligado ou desligado: só as peças que mudaram
		var novas := Grupos.escondidas(dados)
		for it in dados.get("luzes", []):
			var lid := String(it.get("id", ""))
			if novas.has(lid) != _escondidas.has(lid):
				ids[lid] = true
				if not "luzes" in al.secoes:
					al.secoes.append("luzes")
		for it in dados.get("objetos", []):
			var oid := String(it.get("id", ""))
			if novas.has(oid) != _escondidas.has(oid):
				ids[oid] = true
				if not "objetos" in al.secoes:
					al.secoes.append("objetos")
		for c in dados.get("construcoes", []):
			var cid := String(c.get("id", ""))
			if novas.has(cid) != _escondidas.has(cid):
				ids[cid] = true
		_escondidas = novas
	if "objetos" in al.secoes:
		_atualizar_objetos(ids)
	if "luzes" in al.secoes:
		_atualizar_luzes(ids)
	if not "construcoes" in al.secoes and not "grupos" in al.secoes:
		return
	if ids.is_empty():
		return
	var existentes := {}
	for c in dados.get("construcoes", []):
		var id := String(c.get("id", ""))
		if _escondidas.has(id):
			if _construcoes.has(id):
				_tirar_construcao(id)
			continue
		existentes[id] = true
		if ids.has(id) or not _construcoes.has(id):
			_tirar_construcao(id)
			_montar_construcao(c)
			_terreno_m.montar_fundacao(dados, c)
	for id in _construcoes.keys():
		if not existentes.has(id):
			_tirar_construcao(id)
	if ids.keys().any(func(id): return _e_caverna(String(id))) or not _cav_abertas.is_empty() or cavernas_m.textura != null:
		_montar_mascara_cavernas()
	_refazer_lotes()
	if decals and not dados.get("decals", []).is_empty():
		decals.montar(dados, _escondidas)  # as camadas do corte de andar podem ter trocado de número
	if decals and not dados.get("detalhes", []).is_empty():
		decals.montar_detalhes(dados)


# ------------------------------------------------------------------ cavernas
var cavernas_m := MascaraCavernas.new()  ## onde o terreno some sobre as cavernas
var _cav_abertas := {}  ## id da caverna -> true (capa cortada: o foco está dentro)


func _e_caverna(id: String) -> bool:
	var no: Node3D = _construcoes.get(id)
	return is_instance_valid(no) and no.has_meta("caverna")


func _montar_mascara_cavernas() -> void:
	if _terreno_m == null:
		return
	cavernas_m.montar(dados, _terreno_m.terreno if _terreno_m.terreno else Terreno.de(dados), _escondidas)
	cavernas_m.abrir(_cav_abertas)
	cavernas_m.aplicar(material_terreno())


## A capa de rocha da caverna foi cortada (foco dentro): o terreno em cima dela some; voltou: aparece.
func _ver_caverna_aberta(no: Node3D) -> void:
	var aberta := false
	for filho in no.get_children():
		if filho.name.begins_with("Telhado_caverna") and bool(filho.get_meta("cortado", false)):
			aberta = true
	var cid := String(no.name)
	if aberta == _cav_abertas.has(cid):
		return
	if aberta:
		_cav_abertas[cid] = true
	else:
		_cav_abertas.erase(cid)
	if cavernas_m.abrir(_cav_abertas):
		cavernas_m.aplicar(material_terreno())


# ------------------------------------------------------------------ terreno
var _terreno_m: MontagemTerreno  ## pedaços do terreno, água e fundações


## Material do terreno (a grade do editor desenha nele), ou null sem terreno.
## Materiais do mapa (nome -> material), como estão agora.
func materiais_mapa() -> Dictionary:
	return _mats


func material_terreno() -> ShaderMaterial:
	return _terreno_m.material if _terreno_m else null


## Terreno da receita (cópia de leitura; para altura de token, objeto, etc.).
func terreno() -> Terreno:
	return _terreno_m.terreno if _terreno_m and _terreno_m.terreno else Terreno.de(dados)


## Caixa (AABB) dos nós de todas as construções, no mundo.
func caixa_construcoes() -> AABB:
	var caixa := AABB()
	var tem := false
	for c in dados.get("construcoes", []):
		var xf := Construcoes.xf3d(c)
		for a in c.get("andares", []):
			for nn in a.get("nos", []):
				var p: Vector3 = xf * Vector3(float(nn.p[0]), float(a.get("cota_m", 0)), float(nn.p[1]))
				caixa = caixa.expand(p) if tem else AABB(p, Vector3.ZERO)
				tem = true
	return caixa


## Monta a construção; as malhas paradas dela vão para os lotes (o refazer junta por região e material).
func _montar_construcao(c: Dictionary) -> int:
	var r := MalhaEstrutura.construir(c, _mats, pedaco_m, _material_padrao(), int(ajustes().get("faixas_telhado", Telhado.FAIXAS)), recorte, int(ajustes().get("passos_curva", Arco.PASSOS_QUARTO)))
	lotes.registrar(String(c.get("id", "")), r.no)
	if EdicaoCavernas.e_caverna(c):
		r.no.set_meta("caverna", true)
	_raiz.add_child(r.no)
	_construcoes[String(c.get("id", ""))] = r.no
	_versao_partes += 1
	for id in r.folhas:
		_folhas[id] = r.folhas[id]
		_por_folha(id, false)
	folhas_lote.registrar(String(c.get("id", "")), r.folhas)
	_aplicar_corte(r.no)
	_cortes_sujos = true
	return r.pecas


## Junta de novo as regiões que mudaram e leva a textura das camadas aos materiais. Devolve os desenhos.
func _refazer_lotes() -> int:
	var n := lotes.refazer()
	if _camadas_sujas:
		_camadas_sujas = false
		var todos: Array = _mats.values()
		todos.append(_material_padrao())
		for m in todos:
			MaterialMesa.camadas(m, lotes.textura)
		if decals:
			decals.usar_camadas(lotes.textura)
	return n


var lotes: LotesDesenho  ## desenho juntado por região e material (as malhas paradas das construções)
var espalhados: LotesEspalhados  ## grama, flores e pedras do pincel de espalhar (MultiMesh por bloco)
var folhas_lote: LotesInstancias  ## folhas, vidros, objetos e chamas: uma MultiMesh por região, malha e material
var _camadas_sujas := true


func _reaplicar_cortes() -> void:
	for id in _construcoes:
		_aplicar_corte(_construcoes[id])
	tokens.reaplicar_cortes()


## Altura do corte de uma construção (a dela, senão o corte geral).
func corte_de(id_construcao: String) -> float:
	return float(cortes.get(id_construcao, corte_m))


const FOLGA_CORTE := 0.08  ## m (ver _aplicar_corte)


func _aplicar_corte(no: Node3D) -> void:
	if not is_instance_valid(no):
		return
	# folga: a altura do token vem dos Bloqueios, que guardam os andares de 10 em 10 cm (casa com base 2,13 m:
	# o andar dela é "2,1"); sem a folga o próprio andar do token ficava cortado e a casa sumia
	var corte := corte_de(String(no.name)) + FOLGA_CORTE
	for filho in no.get_children():
		var andar := filho as Node3D
		if andar and andar.name.begins_with("Andar_"):
			_cortar_parte(andar, no.position.y + andar.position.y > corte)
		elif andar and andar.name.begins_with("Telhado_"):
			# o telhado some quando o corte fica abaixo do beiral dele (olhando o último andar ou de dentro)
			_cortar_parte(andar, no.position.y + float(andar.get_meta("cota", 0.0)) > corte)
	if no.has_meta("caverna"):
		_ver_caverna_aberta(no)
	lotes.subir()  # só a textura das camadas: as regiões não mudam com o corte
	folhas_lote.sujar_construcao(String(no.name))


## Andar ou telhado cortado: a camada dele nos lotes some (fica só a sombra), e o que ficou no nó (folhas,
## vidro, teto) também.
func _cortar_parte(parte: Node3D, cortado: bool) -> void:
	if bool(parte.get_meta("cortado", false)) != cortado:
		_versao_partes += 1
	parte.set_meta("cortado", cortado)
	lotes.cortar(int(parte.get_meta("camada", 0)), cortado)
	for g in parte.find_children("*", "GeometryInstance3D", true, false):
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
	lotes.tirar(id)
	folhas_lote.tirar(id)
	if _terreno_m:
		_terreno_m.tirar_fundacao(id)
	if _construcoes.has(id):
		var no: Node = _construcoes[id]
		if is_instance_valid(no):
			no.get_parent().remove_child(no)
			no.queue_free()
		_construcoes.erase(id)
		_versao_partes += 1


## Material de quem não tem material definido na receita: cinza neutro.
## Os materiais de tudo que pode ser chão (terreno, pisos, degraus, telhados): a grade é desenhada neles.
func materiais_do_chao() -> Array[ShaderMaterial]:
	var saida: Array[ShaderMaterial] = [_material_padrao()]
	for m in _mats.values():
		if m is ShaderMaterial and not saida.has(m):
			saida.append(m)
	var mt := material_terreno()
	if mt:
		saida.append(mt)
	return saida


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
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = float(q.get("escala_3d", 1.0))
	# sol e lua da cena. SSAO funciona no Compatibility do Godot 4.8 (não no Mobile).
	if get_parent():
		for luz in get_parent().find_children("*", "DirectionalLight3D", true, false):
			var d := luz as DirectionalLight3D
			d.layers = OlhoVisao.CAMADA_LUZES  # as câmeras do olho não acendem o sol nem fazem a sombra dele
			d.shadow_enabled = q.sombra_sol
			d.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q.divisoes_sol == 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	# tochas com sombra: só as mais perto, e o atlas tem vaga para todas (ver SombrasTochas)
	_sombras.maximo = int(q.get("tochas_com_sombra", 0)) if bool(q.sombra_tochas) and not _luz_pintada else 0
	_sombras.alcance_m = float(q.get("sombra_luz_longe_m", 25.0))
	if vp:
		SombrasTochas.preparar_atlas(vp, int(q.get("atlas_sombras", 2048)), maxi(_sombras.maximo, 1))
	_sombras.rever()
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
	"pedra": {"textura": "res://assets/proprios/texturas/pedras", "metros_por_repeticao": 2.0, "tinta": "#a39b8f"},  # formas (sob o sol, mais claro ficava branco)
	"rocha": {"textura": "res://assets/proprios/texturas/rocha", "metros_por_repeticao": 3.0, "tinta": "#8f867c"},  # cavernas
}


## Vidro (telhado de vidro, lanternim, estufa): transparente e liso, sem sombra (a luz passa).
static func _vidro(tinta: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(tinta.r, tinta.g, tinta.b, 0.32)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.render_priority = Material.RENDER_PRIORITY_MIN  # antes do quadro da névoa (CamadaVisao): fica sob ela
	m.roughness = 0.08
	m.metallic_specular = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _criar_materiais(receita_defs: Dictionary) -> Dictionary:
	var saida := {}
	for nome in _defs_materiais(receita_defs):
		_por_material(saida, nome, _defs_materiais(receita_defs)[nome])
	return saida


## Os materiais da receita mais os padrão que ela não tem.
static func _defs_materiais(receita_defs: Dictionary) -> Dictionary:
	var defs := receita_defs.duplicate()
	for nome in MATERIAIS_PADRAO:
		if not defs.has(nome):
			defs[nome] = MATERIAIS_PADRAO[nome]
	return defs


## Cria (ou acerta) o material "nome" e a variação @uv (panos de telhado: telhas paralelas ao beiral).
## Já existindo, só os uniforms mudam (e a textura, se trocou): nada de malha é refeito.
func _por_material(saida: Dictionary, nome: String, d: Dictionary) -> void:
	var tinta := Color.from_string(d.get("tinta", "#ffffff"), Color.WHITE)
	if bool(d.get("vidro", false)):
		saida[nome] = _vidro(tinta)
		saida[nome + "@uv"] = saida[nome]
		return
	var base: String = d.get("textura", "")
	for k in [nome, nome + "@uv"]:
		var m: Material = saida.get(k)
		if not MaterialMesa.e_da_mesa(m):
			var tex := _texturas(base)
			m = MaterialMesa.novo(tex[0], tinta, float(d.get("metros_por_repeticao", 2.0)), tex[1], 0.9, k.ends_with("@uv"))
			m.set_meta("textura", base)
			saida[k] = m
		elif String(m.get_meta("textura", "")) != base:
			var tex := _texturas(base)
			(m as ShaderMaterial).set_shader_parameter("textura_cor", tex[0])
			(m as ShaderMaterial).set_shader_parameter("textura_normal", tex[1])
			(m as ShaderMaterial).set_shader_parameter("com_normal", tex[1] != null)
			m.set_meta("textura", base)
		MaterialMesa.aplicar(m, d)


## [cor, normal] da textura "base" (sem extensão), no tamanho do nível; null se não há.
func _texturas(base: String) -> Array:
	if base == "":
		return [null, null]
	var sufixo := String(ajustes().textura_cor).get_basename()  # "_cor512" ou "_cor"
	var cor := _textura_em(base + sufixo)
	if cor == null:
		cor = _textura_em(base + "_cor")
	var normal: Texture2D = _textura_em(base + "_normal") if ajustes().normal else null
	return [cor, normal]


## Textura "arquivo" (sem extensão) em .jpg ou .png; null se não há.
static func _textura_em(arquivo: String) -> Texture2D:
	for ext in [".jpg", ".png"]:
		if ResourceLoader.exists(arquivo + ext):
			return load(arquivo + ext)
	return null


## Materiais mudaram na receita: acerta os que existem na hora e cria os novos.
func _atualizar_materiais() -> void:
	var defs := _defs_materiais(dados.get("materiais", {}))
	for nome in defs:
		_por_material(_mats, nome, defs[nome])
	if formas_m:
		formas_m.revestir()


## Recorte das paredes (como no The Sims, ver RecorteParedes): a parede virada para a câmera com cômodo
## atrás fica um toco, inteira. olhar = direção horizontal em que a câmera olha (x, z do mundo).
## Corta só o andar mais alto que aparece de cada construção, e só se o telhado dela não aparece (de fora,
## com o telhado, a casa fica inteira). foco = (x, altura do piso, z) do token ou do mouse: só a parede que
## tapa o cômodo dele corta (RecorteParedes.SEM_FOCO: todas). Muda só a textura dos cortes: não refaz malha.
func recortar(olhar: Vector2, ligado: bool, foco := RecorteParedes.SEM_FOCO) -> void:
	var pode := {}
	if ligado:
		if _pode_versao != _versao_partes:
			_pode_versao = _versao_partes
			_pode = {}  # outro objeto: o RecorteParedes guarda o anterior para comparar
			for id in _construcoes:
				var topo := andar_de_cima_visivel(id)
				if not is_nan(topo):
					_pode[id] = topo
		pode = _pode
	foco_ligado = ligado
	if recorte.decidir(olhar, pode, ligado, foco) or _cortes_sujos:
		_cortes_sujos = false
		_subir_cortes()


## Cota (mundo) do andar mais alto que aparece na construção id; NAN se o telhado aparece (nada corta) ou
## não há andar à vista.
func andar_de_cima_visivel(id: String) -> float:
	var no: Node3D = _construcoes.get(id)
	if not is_instance_valid(no):
		return NAN
	var topo := -INF
	for filho in no.get_children():
		if filho.name.begins_with("Andar_") and not bool(filho.get_meta("cortado", false)):
			topo = maxf(topo, no.position.y + (filho as Node3D).position.y)
		elif filho.name.begins_with("Telhado_") and not bool(filho.get_meta("cortado", false)):
			return NAN
	return topo if topo > -INF else NAN


var recorte := RecorteParedes.new()
var _versao_partes := 0  ## sobe quando um andar/telhado é cortado ou volta, ou as construções mudam
var _pode := {}  ## {id: andar de cima visível} da _pode_versao (o recortar roda a cada quadro)
var _pode_versao := -1
var foco_ligado := false  ## o recorte das paredes está ligado (para testes e painel)
var _cortes_sujos := true


## Leva a textura dos cortes aos materiais e baixa as folhas de porta das paredes cortadas.
func _subir_cortes() -> void:
	var todos: Array = _mats.values()
	todos.append(_material_padrao())
	for m in todos:
		MaterialMesa.cortes(m, recorte.textura)
	folhas_lote.sujar_tudo()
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
var _objetos := {}  ## id do objeto -> Node3D (a peça de origem; o lote desenha)


## Nó do objeto (para o editor: seleção, prévia ao arrastar), ou null.
func objeto_no(id: String) -> Node3D:
	var no: Node3D = _objetos.get(id)
	return no if is_instance_valid(no) else null


func _criar_objeto(o: Dictionary) -> bool:
	var id := String(o.get("id", "objeto"))
	var asset: String = Catalogo.asset_de(o)
	var md: Dictionary = _modulares.get(id, {})
	if not md.is_empty():
		asset = String(md.asset)  # a peça que os vizinhos pedem (ponta, canto...)
	var mod := BibliotecaAssets.modelo(asset, bool(ajustes().modelo_baixo))
	if mod.is_empty():
		push_warning("Asset não encontrado: %s" % asset)
		return false
	var inst := Node3D.new()
	inst.name = id
	aplicar_lugar(inst, o)
	if not md.is_empty():
		inst.rotation_degrees.y = float(md.giro)
	var custom := PaletaCores.padrao().custom_de(o.get("cores"))
	for p in mod.pecas:
		var mi := MeshInstance3D.new()
		mi.mesh = p.malha
		mi.transform = p.xf
		mi.set_meta("custom", custom)
		inst.add_child(mi)
	_raiz.add_child(inst)
	_camadas_de_objeto(inst)
	folhas_lote.registrar_no(id, inst)
	_objetos[id] = inst
	return true


## Posição, giro e escala do objeto da receita no nó (escala do catálogo x a do objeto).
static func aplicar_lugar(no: Node3D, o: Dictionary) -> void:
	var e: Dictionary = Catalogo.padrao().de(Catalogo.asset_de(o))
	no.position = _vec3(o.get("pos"))
	no.rotation_degrees = Vector3(0, float(o.get("giro", 0.0)), 0)
	no.scale = Catalogo.escala_de(o) * float(e.get("escala", 1.0))


func _tirar_objeto(id: String) -> void:
	folhas_lote.tirar(id)
	var no: Node3D = _objetos.get(id)
	if is_instance_valid(no):
		no.queue_free()
	_objetos.erase(id)


## Refaz só os objetos tocados (o resto do mapa fica): mudou lugar, cor ou asset, entrou ou saiu. Peça
## modular mexida pode mudar o jeito das vizinhas: essas entram também.
func _atualizar_objetos(ids: Dictionary) -> void:
	if not _modulares.is_empty() or ids.keys().any(func(i): return _e_modular(String(i))):
		var novos := Modulares.resolver(dados, grade)
		for i in novos:
			if not _modulares.has(i) or _modulares[i].asset != novos[i].asset or _modulares[i].giro != novos[i].giro:
				ids[i] = true
		for i in _modulares:
			if not novos.has(i):
				ids[i] = true
		_modulares = novos
	var existem := {}
	for o in dados.get("objetos", []):
		var id := String(o.get("id", ""))
		existem[id] = true
		if not ids.has(id) and _objetos.has(id):
			continue
		_tirar_objeto(id)
		if not _escondidas.has(id):
			_criar_objeto(o)
	for id in _objetos.keys():
		if not existem.has(id):
			_tirar_objeto(id)


var _modulares := {}  ## id do objeto modular -> {asset (peça), giro} (Modulares.resolver)


func _e_modular(id: String) -> bool:
	for o in dados.get("objetos", []):
		if String(o.get("id", "")) == id:
			return Modulares.e_modular(o)
	return false


## Objeto e chama de tocha não tapam a visão do token (as câmeras do olho não os desenham).
static func _camadas_de_objeto(no: Node3D) -> void:
	var lista: Array = no.find_children("*", "VisualInstance3D", true, false)
	lista.append(no)
	for v in lista:
		if v is VisualInstance3D and not v is Light3D:
			(v as VisualInstance3D).layers = OlhoVisao.CAMADA_OBJETOS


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
	t.shadow_enabled = false  # quem liga é o SombrasTochas (só as mais perto da câmera)
	var longe := float(ajustes().get("luz_longe_m", 0.0))
	if longe > 0.0:  # de perto igual; de longe a tocha some aos poucos (cidade inteira na tela)
		t.distance_fade_enabled = true
		t.distance_fade_begin = longe
		t.distance_fade_length = longe * 0.25
		t.distance_fade_shadow = longe
	t.pintada = _luz_pintada
	_raiz.add_child(t)
	_tochas.append(t)
	_camadas_de_objeto(t)
	folhas_lote.registrar_no(t.name, t)
	_luzes[String(t.name)] = t


var _luzes := {}  ## id da luz -> Tocha


func _tirar_luz(id: String) -> void:
	folhas_lote.tirar(id)
	var t: Node3D = _luzes.get(id)
	if is_instance_valid(t):
		_tochas.erase(t)
		t.queue_free()
	_luzes.erase(id)


## Refaz só as luzes tocadas (pôr uma tocha numa cidade refazia o mapa inteiro: ~1 s).
func _atualizar_luzes(ids: Dictionary) -> void:
	var existem := {}
	for l in dados.get("luzes", []):
		var id := String(l.get("id", ""))
		existem[id] = true
		if not ids.has(id) and _luzes.has(id):
			continue
		_tirar_luz(id)
		if not _escondidas.has(id):
			_criar_luz(l)
	for id in _luzes.keys():
		if not existem.has(id):
			_tirar_luz(id)
	_sombras.rever()


## No nível baixo a CamadaVisao pinta a luz das tochas (sem vazar parede); a luz real fica apagada.
func pintar_luzes(sim: bool) -> void:
	_luz_pintada = sim
	for t in _tochas:
		if is_instance_valid(t):
			t.pintada = sim


# ---------- tokens (TokensMapa) ----------
func ids_tokens() -> Array:
	return tokens.ids()


func token_no(id: String) -> Node3D:
	return tokens.no(id)


func token_no_corte(id: String) -> bool:
	return tokens.no_corte(id)


func cota_token(id: String) -> float:
	return tokens.cota(id)


func token_na_tela(cam: Camera3D, tela: Vector2, raio := 28.0) -> String:
	return tokens.na_tela(cam, tela, raio)


# ---------- estado da partida ----------
func _ao_mudar_estado(o_que: String, id: String) -> void:
	if o_que == "porta":
		_por_folha(id, true)
	elif o_que == "token":
		tokens.andar(id)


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
			folhas_lote.sujar(id, int(TEMPO_PORTA * 1000.0) + 100)
		else:
			piv.rotation.y = alvo
			if folhas_lote:
				folhas_lote.sujar(id)


## As folhas da porta id como caixas no mundo, onde estão agora (fechada, aberta ou girando): [[Transform3D
## do meio, tamanho]]. Quem acha a porta sob o mouse olha a folha de verdade (porta aberta: o vão fica livre).
func folhas_da_porta(id: String) -> Array:
	var saida: Array = []
	var f = _folhas.get(id)
	if not is_instance_valid(f):
		return saida
	for piv in (f as Node3D).get_children():
		var mi := (piv as Node3D).get_node_or_null("Malha") as MeshInstance3D
		if mi and mi.mesh is BoxMesh:
			saida.append([mi.global_transform, (mi.mesh as BoxMesh).size])
	return saida


## A parede da porta id está cortada pelo recorte agora (a folha some ou vira toco: não se vê a porta)?
func porta_cortada(id: String) -> bool:
	var f = _folhas.get(id)
	if not is_instance_valid(f):
		return false
	var i := int((f as Node3D).get_meta("parede", 0))
	return i > 0 and recorte.altura(i) < RecorteParedes.SEM_CORTE


## Distância até a primeira folha da porta id que o raio o + d·t acerta (INF se nenhuma). folga engorda a
## folha (fina demais para o mouse acertar de lado).
func folha_no_raio(id: String, o: Vector3, d: Vector3, folga := 0.08) -> float:
	var melhor := INF
	for fc in folhas_da_porta(id):
		var xf: Transform3D = fc[0]
		var tam: Vector3 = fc[1] + Vector3(folga, folga, folga) * 2.0
		var inv := xf.affine_inverse()
		var hit = AABB(-tam * 0.5, tam).intersects_ray(inv * o, inv.basis * d)
		if hit != null:
			melhor = minf(melhor, (xf * (hit as Vector3)).distance_to(o))
	return melhor


## Tween preso ao próprio nó (morre junto se o nó for refeito); o anterior é parado.
static func _trocar_tween(no: Node) -> Tween:
	if no.has_meta("tween"):
		var velho: Tween = no.get_meta("tween")
		if velho and velho.is_valid():
			velho.kill()
	var tw := no.create_tween()
	no.set_meta("tween", tw)
	return tw
