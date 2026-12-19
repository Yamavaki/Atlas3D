class_name CamadaVisao
extends Node3D
## Mostra a visão na tela: névoa de guerra ("ver como" um token) e, no nível baixo, a luz pintada das tochas
## (a luz real do Godot sem sombra atravessa parede; a pintada vem do polígono de luz e não vaza).
## Entrada: o construtor (receita e nível), o editor (estado, bloqueios, ver_como) se houver.
## Saída: um quadro de tela com o shader nevoa_tela e tokens escondidos fora da visão. Conta tudo com Visao/Luz/Nevoa.

const VISAO_PADRAO_M := 60.0  ## mapa aberto (pedido do Gustavo); cada token pode ter a sua (visao_m)

@export var construtor: ConstrutorMapa
@export var editor: EditorCena  ## opcional: sem editor não há "ver como", só a luz pintada

var nevoa: Nevoa
var com_nevoa := false
var com_luz := false
var com_coberto := false  ## nível baixo: sem sol debaixo de laje e telhado
var poligono_visao := PackedVector2Array()  ## o último polígono de visão (para testes e para o painel)
var olho: OlhoVisao  ## visão 3D do token (parede de fora, telhado, outros andares): cubo de distâncias
var refeitas := 0  ## quantas vezes a névoa foi refeita (medidas e testes: parado não deve refazer)

var _quadro: MeshInstance3D
var _mat: ShaderMaterial
var _tex := {}
var _sujo := true
var _luz_suja := true
var _luz_andar := NAN  ## andar (cota) da luz pintada que está na textura
var _altura_vista := NAN
## O que já foi visto em 3D (parede de fora, telhado): marcado com os pontos que o olho enxergou.
var explorado3d: Explorado3D
const AMOSTRAS_OLHO := 48  ## direções por lado do cubo (48 × 48 × 6) lidas do olho para o explorado 3D
var ms_explorar := 0.0  ## quanto custou ler o olho e marcar (medida)
var _tex3d: Texture2DArray
var _versao3d := -1
var _ler_olho_apos := -1  ## quadro depois do qual o desenho do olho está pronto para ler (-1: nada)
var _lado_lendo := 0  ## lado do cubo do olho que o próximo quadro lê (_explorar_3d)
var _explorados := {}  ## cota*10 -> explorado de cada andar (Image L8); o do andar do token fica na Nevoa
var _andar_nevoa := 0
var _bl: Bloqueios
const CAMADAS := 4  ## andar do token + até 3 outros vistos pelos vãos (texturas no shader)
## Na primeira montagem, desenha uma vez o olho e a névoa fora da tela: o Godot compila os shaders na
## abertura do mapa, e não ao escolher o primeiro token (era uma travada de ~0,3 s no PC, mais no i3).
var aquecer_shaders := true
const _CAMADA_AQUECER := 1 << 19

const ANDAR_TERRENO := -10000.0  ## chave da névoa "explorada" de quem anda no terreno (fora das casas)


func _ready() -> void:
	_quadro = MeshInstance3D.new()
	_quadro.name = "QuadroNevoa"
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	q.flip_faces = true
	_quadro.mesh = q
	_quadro.extra_cull_margin = 16384.0
	_quadro.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://sistemas/visao/nevoa_tela.gdshader")
	# depois do vidro (que fica na prioridade mínima: a névoa escurece o vidro de casa não vista) e antes das
	# prévias, do fantasma e dos destaques (ficam por cima da névoa)
	_mat.render_priority = Material.RENDER_PRIORITY_MIN + 1
	_quadro.material_override = _mat
	_quadro.visible = false
	_quadro.layers = OlhoVisao.CAMADA_TELA  # só a câmera do jogo (as do olho não desenham a névoa)
	add_child(_quadro)
	olho = OlhoVisao.new()
	olho.name = "Olho"
	add_child(olho)
	# andando, o olho novo é desenhado aos poucos: cada lado lido marca o explorado; no fim sobe a textura
	olho.lado_lido.connect(func(pontos: PackedVector3Array) -> void:
		if explorado3d:
			explorado3d.marcar(pontos))
	olho.rodada_pronta.connect(_subir_explorado3d)
	if construtor:
		construtor.mapa_construido.connect(func(i: Dictionary) -> void:
			marcar(true)
			if bool(i.get("primeira", false)) and aquecer_shaders:
				_aquecer.call_deferred(i.get("centro", Vector3.ZERO)))
	if editor:
		editor.mudou.connect(func(): marcar(true))
		editor.visao_mudou.connect(func(): marcar(false))


var _olho_em := Vector3i(1 << 30, 0, 0)  ## casa e altura (dm) de onde a visão foi feita por último


## Onde o token está agora: andando, a casa por onde o boneco passa (a visão vai mudando no caminho); parado,
## a do estado. {casa, cota, tamanho}.
func _token_agora(id: String) -> Dictionary:
	var e: Dictionary = editor.estado.tokens[id]
	var no := construtor.token_no(id)
	if no == null or not is_instance_valid(no):
		return e
	var tam := int(e.tamanho)
	var p := no.position
	var casa := construtor.grade.casa_de(Vector2(p.x, p.z) - Vector2.ONE * construtor.grade.lado_m * (tam - 1) * 0.5)
	if casa == e.casa and absf(p.y - float(e.cota)) < 0.01:
		return e
	return {"casa": casa, "cota": p.y, "tamanho": tam}


## Pede para refazer no próximo quadro (luz = true quando as paredes ou as luzes podem ter mudado).
func marcar(luz := false) -> void:
	_sujo = true
	_luz_suja = _luz_suja or luz


func _process(_d: float) -> void:
	if editor and not is_equal_approx(editor.altura_ativa(), _altura_vista):
		_altura_vista = editor.altura_ativa()
		_sujo = true
	# visão acompanha o token enquanto ele anda: refaz a cada casa (não a cada quadro)
	if com_nevoa and editor and editor.estado and editor.estado.tokens.has(editor.ver_como):
		var tk := _token_agora(editor.ver_como)
		if Vector3i(tk.casa.x, tk.casa.y, roundi(float(tk.cota) * 10.0)) != _olho_em:
			_sujo = true
			_andou = _olho_em.x != 1 << 30  # andou uma casa (não é a primeira vista)
	if _ler_olho_apos >= 0 and Engine.get_frames_drawn() > _ler_olho_apos:
		_explorar_3d()
	if _tarefa >= 0 and WorkerThreadPool.is_task_completed(_tarefa):
		_receber_visao()
	if _tarefa_luz >= 0 and WorkerThreadPool.is_task_completed(_tarefa_luz):
		_receber_luz()
	if _sujo:
		refazer(_andou)
		_andou = false
	_acertar_foco()


## Recorte das paredes (como no The Sims): a parede virada para a câmera, com cômodo atrás, fica um toco
## inteira. Só corta o que tapa o cômodo do foco: o token seguido (jogador ou token escolhido) ou, para o
## mestre, o cômodo debaixo do mouse. A tecla C (EditorCena.recorte) liga e desliga. Quem decide é o
## ConstrutorMapa/RecorteParedes; aqui só se passa para onde a câmera olha e onde está o foco.
func _acertar_foco() -> void:
	if construtor == null:
		return
	var cam := get_viewport().get_camera_3d()
	var ligado := editor != null and editor.recorte and cam != null
	var olhar := Vector2(0, -1)
	if cam != null and editor != null:
		_foco = foco(cam)  # também diz ao editor a casa debaixo do mouse (corte do mestre no Jogar)
	if ligado:
		var f := -cam.global_basis.z
		olhar = Vector2(f.x, f.z)
		# o chão que uma parede tapa depende da inclinação da câmera: altura / tan(inclinação)
		var horiz := olhar.length()
		construtor.recorte.alcance = clampf(RecorteParedes.ALTURA_TAPA * horiz / maxf(-f.y, 0.05) + 1.0, 2.0, 12.0)
	construtor.recortar(olhar, ligado, _foco)


var _foco := RecorteParedes.SEM_FOCO
const SEM_FOCO_LONGE := Vector3(1e9, 0, 1e9)  ## foco fora de qualquer cômodo: nada corta
const RAIO_TOKEN_TELA := 90.0  ## px: mouse tão perto de um token no telhado conta como em cima dele


## O mouse está perto (na tela) de um token que está em cima de um telhado?
func _mouse_perto_de_token_no_telhado(cam: Camera3D, tela: Vector2) -> bool:
	if editor.estado == null or construtor == null:
		return false
	var bl := editor.bloqueios()
	if bl == null or bl.telhados.is_empty():
		return false
	for id in editor.estado.tokens:
		var tk: Dictionary = editor.estado.tokens[id]
		var c := construtor.grade.centro(tk.casa, int(tk.get("tamanho", 1)))
		if not bl.no_telhado(c, float(tk.cota)):
			continue
		var p := Vector3(c.x, float(tk.cota) + 0.9, c.y)
		if cam.is_position_behind(p):
			continue
		if cam.unproject_position(p).distance_to(tela) < RAIO_TOKEN_TELA:
			return true
	return false


## Onde está o foco do recorte (x, altura do piso, z): o token seguido ou o chão do andar ativo debaixo
## do mouse. Com o mouse em cima do painel, fica o último foco.
func foco(cam: Camera3D) -> Vector3:
	if editor.ver_como != "" and not editor.vista_manual and editor.estado and editor.estado.tokens.has(editor.ver_como):
		var tk: Dictionary = editor.estado.tokens[editor.ver_como]
		var c := construtor.grade.centro(tk.casa, int(tk.get("tamanho", 1)))
		return Vector3(c.x, float(tk.cota), c.y)
	if get_viewport().gui_get_hovered_control() != null:
		return _foco
	var tela := editor.mouse_tela
	if _mouse_perto_de_token_no_telhado(cam, tela):
		# mouse em cima de um token que está no telhado: a casa fica inteira (o token não some)
		editor.mouse_no_chao(Vector2(1e9, 1e9))
		return SEM_FOCO_LONGE
	var y := editor.altura_ativa()
	var p = RaioTela.no_plano(cam, tela, y)
	if p == null:
		return _foco
	# a casa é a que o raio do mouse acerta primeiro (parede de cima, telhado), não a do plano do chão: com o
	# mouse no andar de cima de um sobrado o plano cai atrás dele (rua ou outra casa)
	editor.mouse_na_casa(_casa_no_raio(cam, tela))
	if editor.casa_do_mouse() == "":
		# o mouse não toca casa nenhuma (rua, terreno): nada corta. Sem isto o plano do chão caía dentro de
		# uma casa com fundação alta e cortava as paredes de baixo com o resto da casa inteira por cima
		return SEM_FOCO_LONGE
	# a casa debaixo do mouse pode ter outra base (ou outro andar à vista): o mouse de novo, no piso dela
	var y2 := construtor.andar_de_cima_visivel(editor.casa_do_mouse()) if editor.casa_do_mouse() != "" else NAN
	if not is_nan(y2) and absf(y2 - y) > 0.05:
		var p2 = RaioTela.no_plano(cam, tela, y2)
		if p2 != null:
			return Vector3(p2.x, y2, p2.z)
	return Vector3(p.x, y, p.z)


var _raio_de := []  ## [tela, câmera, RaioCasas, casa]: mouse e câmera parados não refazem a conta


## A casa que o raio do mouse acerta ("" = nenhuma); só conta de novo se o mouse, a câmera ou a receita mudaram.
func _casa_no_raio(cam: Camera3D, tela: Vector2) -> String:
	var rc: RaioCasas = editor.raio_casas()
	if _raio_de.size() == 4 and _raio_de[0] == tela and _raio_de[1] == cam.global_transform and _raio_de[2] == rc:
		return _raio_de[3]
	var acerto: Dictionary = rc.casa(cam.project_ray_origin(tela), cam.project_ray_normal(tela))
	_raio_de = [tela, cam.global_transform, rc, String(acerto.get("id", ""))]
	return _raio_de[3]


## Refaz névoa e luz agora (os testes chamam direto).
## andando = true: o token andou uma casa; o olho e as contas vão aos poucos / em outro núcleo (sem travar
## o quadro). false (escolheu o token, mudou a receita, testes): tudo pronto na hora.
func refazer(andando := false) -> void:
	_sujo = false
	if not andando:
		# o que estava sendo contado em outro núcleo ficou velho: esta vista vale
		_descartar = _tarefa >= 0
		_proxima = []
	refeitas += 1
	if construtor == null or construtor.dados.is_empty():
		return
	var dados := construtor.dados
	var bl: Bloqueios = editor.bloqueios() if editor and editor.historico else Bloqueios.da_receita(dados)
	_acertar_grade(dados)
	com_luz = construtor.ajustes().luz_pintada and not dados.get("luzes", []).is_empty()
	construtor.pintar_luzes(com_luz)
	var quem := editor.ver_como if editor else ""
	com_nevoa = quem != "" and editor.estado and editor.estado.tokens.has(quem)
	# a luz pintada é de um andar só (o que se vê): a tocha de cima não acende o andar de baixo
	var visto := bl.andar_de(editor.altura_ativa() if editor else 0.0)
	if com_nevoa:
		var tq := _token_agora(quem)
		var cq := construtor.grade.centro(tq.casa, int(tq.tamanho))
		# no terreno a cota muda a cada passo: a luz pintada é a "de fora" (uma só), não a de cada altura
		visto = ANDAR_TERRENO if bl.no_terreno(cq, float(tq.cota)) else bl.andar_do_token(cq, float(tq.cota))
	if not is_equal_approx(visto, _luz_andar):
		_luz_andar = visto
		_luz_suja = true
	com_coberto = construtor.ajustes().luz_pintada
	if _luz_suja:
		_luz_suja = false
		if com_coberto or com_luz:
			_pedir_luz(bl, dados, visto, com_coberto, com_luz)
		if visto == ANDAR_TERRENO:
			_mat.set_shader_parameter("luz_y", Vector2(-1.0e4, 1.0e4))
		else:
			# só ilumina (e só tira o sol) entre o piso deste andar e a laje do de cima
			var teto := visto + _pe_direito(dados, visto) - 0.05  # o telhado (acima) não escurece
			for n in bl.niveis():
				if float(n) > visto + 0.5:
					teto = minf(teto, float(n) - 0.2)
			_mat.set_shader_parameter("luz_y", Vector2(visto - 0.25, teto))
	if com_nevoa:
		var tk := _token_agora(quem)
		_olho_em = Vector3i(tk.casa.x, tk.casa.y, roundi(float(tk.cota) * 10.0))
		var g := construtor.grade
		var centro := g.centro(tk.casa, int(tk.tamanho))
		# num degrau da escada: o andar mais perto; em cima do telhado: o andar embaixo, sem parede em volta
		var andar := bl.andar_do_token(centro, float(tk.cota))
		var no_telhado := bl.no_telhado(centro, float(tk.cota))
		# no terreno (fora de casa, mapa com relevo): o olho anda com o chão; tapa o que passa da altura dele
		# (parede de casa, telhado) e o morro (Visao._morro). A névoa de fora é uma camada só, a do terreno.
		var no_terreno := bl.no_terreno(centro, float(tk.cota))
		var p := {"centro": centro, "alcance": _visao_m(quem), "andar": andar, "cota": float(tk.cota),
			"no_telhado": no_telhado, "no_terreno": no_terreno, "nevoa": nevoa}
		olho.resolucao = int(construtor.ajustes().get("resolucao_olho", 256))
		olho.ler_pontos = AMOSTRAS_OLHO if explorado3d else 0
		var de := Vector3(centro.x, float(tk.cota) + Visao.OLHO, centro.y)
		if andando and olho.olho != Vector3.INF:
			# andando: o olho novo vai sendo desenhado e as contas da névoa vão para outro núcleo; o
			# resto (texturas, tokens) acontece quando a conta chega (_receber_visao)
			olho.olhar_andando(de, p.alcance)
			_pedir_visao(bl, p)
			return
		olho.olhar(de, p.alcance)
		olho.ligar_no(_mat)
		_ler_olho_apos = Engine.get_frames_drawn()
		_lado_lendo = 0
		if em_outro_nucleo:
			# a conta vai para outro núcleo (numa cidade custa dezenas de ms) e a névoa troca quando ela
			# chegar, um ou dois quadros depois (ao escolher o token, a vista anterior fica até lá)
			_pedir_visao(bl, p)
			return
		_aplicar_visao(p, calcular_visao(bl, p))
	else:
		poligono_visao = PackedVector2Array()
		nevoa.camadas = []
		_mat.set_shader_parameter("camadas", 1)
	_bl = bl
	_fim_refazer()


var _andou := false
## Contas da visão em outro núcleo quando já há uma vista (false: tudo na hora; as fotos e alguns testes)
var em_outro_nucleo := true
var _tarefa := -1  ## WorkerThreadPool: contas da visão andando (-1 = nenhuma)
var _tarefa_p := {}
var _tarefa_r := {}
var _proxima: Array = []  ## [bl, p] pedido enquanto a tarefa roda (vale o último)
var _descartar := false  ## a tarefa que roda ficou velha (a vista foi refeita na hora depois)


## Andando: as contas (polígono, outros andares) rodam em outro núcleo; o quadro segue liso.
func _pedir_visao(bl: Bloqueios, p: Dictionary) -> void:
	_bl = bl
	if _tarefa >= 0:
		_proxima = [bl, p]
		return
	_tarefa_p = p
	_tarefa_r = {}
	_descartar = false
	_tarefa = WorkerThreadPool.add_task(func(): _tarefa_r = calcular_visao(bl, p), false, "Visão do token")


func _receber_visao() -> void:
	WorkerThreadPool.wait_for_task_completion(_tarefa)
	_tarefa = -1
	if com_nevoa and not _descartar and not _tarefa_r.is_empty():
		_aplicar_visao(_tarefa_p, _tarefa_r)
		_fim_refazer()
	if not _proxima.is_empty():
		var q := _proxima
		_proxima = []
		_pedir_visao(q[0], q[1])


func _exit_tree() -> void:
	if _tarefa >= 0:
		WorkerThreadPool.wait_for_task_completion(_tarefa)
		_tarefa = -1
	if _tarefa_luz >= 0:
		WorkerThreadPool.wait_for_task_completion(_tarefa_luz)
		_tarefa_luz = -1


# ------------------------------------------------------------------ luz pintada (nível baixo)
var _tarefa_luz := -1  ## WorkerThreadPool: luz pintada e "coberto" do andar visto (-1 = nenhuma)
var _luz_r := {}
var _luz_de_novo: Array = []  ## pedido feito enquanto a tarefa rodava (vale o último)


## A luz pintada e o "coberto" de um andar: numa cidade com 30 tochas no terreno custavam ~180 ms na
## linha principal; vão para outro núcleo e as texturas trocam quando a conta chega.
func _pedir_luz(bl: Bloqueios, dados: Dictionary, visto: float, cob: bool, luz: bool) -> void:
	if not em_outro_nucleo:
		_aplicar_luz(calcular_luz(bl, dados, visto, cob, luz, nevoa))
		return
	if _tarefa_luz >= 0:
		_luz_de_novo = [bl, dados, visto, cob, luz]
		return
	var nv := nevoa
	_luz_r = {}
	_tarefa_luz = WorkerThreadPool.add_task(func(): _luz_r = calcular_luz(bl, dados, visto, cob, luz, nv), false, "Luz pintada")


func _receber_luz() -> void:
	WorkerThreadPool.wait_for_task_completion(_tarefa_luz)
	_tarefa_luz = -1
	if not _luz_de_novo.is_empty():
		var q := _luz_de_novo
		_luz_de_novo = []
		_pedir_luz(q[0], q[1], q[2], q[3], q[4])
		return  # a conta que chegou ficou velha
	_aplicar_luz(_luz_r)


## Contas da luz pintada (só dados; roda em outro núcleo): uma névoa irmã (mesma grade) com luz e coberto.
static func calcular_luz(bl: Bloqueios, dados: Dictionary, visto: float, cob: bool, luz: bool, nv: Nevoa) -> Dictionary:
	var irma := nv.irma()
	if cob:
		irma.pintar_coberto(_cobertos(dados, visto))
	if luz:
		var luzes := Luz.da_receita(dados).filter(func(l): return _luz_do_andar(bl, l, visto))
		irma.pintar_luz(luzes, Luz.poligonos(bl, luzes))
	return {"nevoa": nv, "irma": irma, "cob": cob, "luz": luz}


func _aplicar_luz(r: Dictionary) -> void:
	if r.is_empty():
		return
	if r.nevoa != nevoa:
		_luz_suja = true  # a grade da névoa foi refeita enquanto contava: conta de novo
		_sujo = true
		return
	var irma: Nevoa = r.irma
	if r.cob:
		nevoa.coberto = irma.coberto
		_subir("coberto", nevoa.imagem_coberto())
	if r.luz:
		nevoa.luz = irma.luz
		_subir("luz", nevoa.imagem_luz())


## Contas da visão de um lugar (só dados, sem tocar na cena: roda em outro núcleo). p: {centro, alcance,
## andar, cota, no_telhado, no_terreno}. Devolve {poligono, niveis, outros, vistos}.
static func calcular_visao(bl: Bloqueios, p: Dictionary) -> Dictionary:
	var centro: Vector2 = p.centro
	var alcance: float = p.alcance
	var andar: float = p.andar
	# em cima do telhado ou no terreno: só o que é mais alto que o olho tapa (prédio vizinho, morro)
	var olho_y: float = p.cota + Visao.OLHO if p.no_telhado or p.no_terreno else NAN
	var poli := Visao.poligono(bl, centro, alcance, Bloqueios.VISAO, andar, olho_y)
	var nv: Nevoa = p.get("nevoa")
	# as faixas de texels da névoa também saem daqui (só leem a grade): a linha principal só pinta
	var r := {"poligono": poli, "niveis": bl.niveis(), "outros": [], "vistos": {}, "nevoa": nv,
		"faixas": nv.faixas(poli) if nv else [], "faixas_outros": {}}
	if p.no_terreno:
		return r
	# só andares com piso ao alcance da vista e, dentro de uma casa, só os andares dela: o que se vê das
	# outras casas (parede, telhado, janela de cima) o olho 3D já mostra; contar os andares delas custava
	# até 900 ms por passo com a visão de 60 m
	var dono := bl.construcao_em(centro, andar)
	var perto := bl.niveis_perto(Rect2(centro - Vector2.ONE * alcance, Vector2.ONE * alcance * 2.0), dono)
	var outros: Array = perto.filter(func(n): return absf(float(n) - andar) > 0.05)
	outros.sort_custom(func(a, b): return absf(float(a) - andar) < absf(float(b) - andar))
	outros = outros.slice(0, CAMADAS - 1)
	var pe_do_olho: float = p.cota if p.no_telhado else andar
	r.outros = outros
	r.vistos = Visao.entre_andares(bl, centro, pe_do_olho, alcance, poli, outros)
	if nv:
		for L in r.vistos:
			var todas: Array = []
			for pv in r.vistos[L]:
				todas.append_array(nv.faixas(pv))
			r.faixas_outros[L] = todas
	return r


## Põe na névoa o que calcular_visao achou (texturas, outros andares).
func _aplicar_visao(p: Dictionary, r: Dictionary) -> void:
	poligono_visao = r.poligono
	_trocar_andar_nevoa(ANDAR_TERRENO if p.no_terreno else float(p.andar))
	var mesma: bool = r.get("nevoa") == nevoa  # a grade da névoa pode ter sido refeita enquanto contava
	if mesma:
		nevoa.ver_faixas(r.faixas)
	else:
		nevoa.ver([poligono_visao])
	_subir("visivel", nevoa.imagem_visivel())
	_subir("explorado", nevoa.imagem_explorado())
	if p.no_terreno:
		nevoa.camadas = []
		_mat.set_shader_parameter("faixa0", Vector2(-1.0e5, 1.0e5))
		_mat.set_shader_parameter("camadas", 1)
	else:
		_outros_andares(r.niveis, float(p.andar), r.outros, r.vistos, r.faixas_outros if mesma else {})


func _fim_refazer() -> void:
	_esconder_tokens(editor.ver_como if editor else "")
	_mat.set_shader_parameter("com_nevoa", com_nevoa)
	_mat.set_shader_parameter("visao3d", com_nevoa)
	_mat.set_shader_parameter("com_exp3d", com_nevoa and _tex3d != null)
	_mat.set_shader_parameter("com_luz", com_luz)
	_mat.set_shader_parameter("com_coberto", com_coberto)
	_mat.set_shader_parameter("origem", nevoa.origem)
	_mat.set_shader_parameter("tamanho", Vector2(nevoa.largura, nevoa.altura) * nevoa.passo)
	_quadro.visible = com_nevoa or com_luz or com_coberto


## Maior pé-direito dos andares que estão na altura "cota" (mundo); 3 m se não há nenhum.
static func _pe_direito(dados: Dictionary, cota: float) -> float:
	var pe := 0.0
	for c in dados.get("construcoes", []):
		for a in c.get("andares", []):
			if absf(Construcoes.cota_mundo(c, a) - cota) < 0.5:
				pe = maxf(pe, float(a.get("pe_direito_m", 3.0)))
	return pe if pe > 0.0 else 3.0


## Cômodos do andar "visto" (mundo) que ficam debaixo de alguma coisa: andar de cima ou telhado.
## Pátio descoberto e casa sem telhado nem andar em cima ficam de fora (o sol entra).
static func _cobertos(dados: Dictionary, visto: float) -> Array:
	var saida: Array = []
	for c in dados.get("construcoes", []):
		var xf := Construcoes.xf(c)
		var andares: Array = c.get("andares", [])
		var tem_telhado: bool = not c.get("telhados", []).is_empty()
		var terreo := INF  # visto do terreno (fora): vale o andar de baixo de cada casa
		for a in andares:
			terreo = minf(terreo, Construcoes.cota_mundo(c, a))
		for a in andares:
			var cota := Construcoes.cota_mundo(c, a)
			if absf(cota - (terreo if visto == ANDAR_TERRENO else visto)) > 0.5:
				continue
			var em_cima: bool = andares.any(func(b): return float(b.get("cota_m", 0)) > float(a.get("cota_m", 0)) + 0.5)
			if not em_cima and not tem_telhado:
				continue
			for q in Planta.do_andar(a).comodos:
				if not q.descoberto:
					saida.append(xf * PackedVector2Array(q.contorno))
	return saida


## A tocha l acende o andar "visto"? No terreno (ANDAR_TERRENO): as que estão perto do chão (fora de casa
## ou no térreo), não as dos andares de cima.
static func _luz_do_andar(bl: Bloqueios, l: Dictionary, visto: float) -> bool:
	if visto != ANDAR_TERRENO:
		return absf(float(l.cota) - visto) < 0.5
	var chao := bl.chao_em(l.p)
	return is_nan(chao) or float(l.y) - chao < 3.0


## A névoa cobre construções, tokens e luzes; se a área mudar de tamanho, a grade é refeita.
func _acertar_grade(dados: Dictionary) -> void:
	var cx := construtor.caixa_construcoes()
	var caixa := Rect2(Vector2(cx.position.x, cx.position.z), Vector2(cx.size.x, cx.size.z))
	var g := construtor.grade
	for t in dados.get("tokens_iniciais", []):
		var c: Array = t.get("casa", [0, 0])
		caixa = caixa.expand(g.centro(Vector2i(int(c[0]), int(c[1]))))
	for l in dados.get("luzes", []):
		var p: Array = l.get("pos", [0, 0, 0])
		caixa = caixa.expand(Vector2(float(p[0]), float(p[2])))
	var folga := maxf(VISAO_PADRAO_M * 0.5, 8.0)
	var nova := caixa.grow(folga)
	if not (nevoa and Rect2(nevoa.origem, Vector2(nevoa.largura, nevoa.altura) * nevoa.passo).encloses(nova.grow(-folga * 0.5))):
		nevoa = Nevoa.cobrindo(caixa, 0.25, folga)
		_explorados.clear()
		_tex.clear()
		_luz_suja = true
		explorado3d = null
	_acertar_explorado3d(dados, cx)


## O explorado 3D cobre a área da névoa e, na altura, dos andares (com folga para telhado e torre) e dos
## tokens. Se não couber mais, é refeito (e esquece o que tinha).
func _acertar_explorado3d(dados: Dictionary, cx: AABB) -> void:
	var y0 := cx.position.y
	var y1 := cx.end.y
	if editor and editor.estado:
		for id in editor.estado.tokens:
			var c := float(editor.estado.tokens[id].get("cota", 0.0))
			y0 = minf(y0, c)
			y1 = maxf(y1, c)
	if dados.get("terreno") is Dictionary:
		y0 = minf(y0, -2.0)
	var caixa := AABB(Vector3(nevoa.origem.x, y0 - 8.0, nevoa.origem.y), Vector3(nevoa.largura * nevoa.passo, y1 - y0 + 30.0, nevoa.altura * nevoa.passo))
	var precisa := AABB(Vector3(nevoa.origem.x, y0 - 2.0, nevoa.origem.y), Vector3(nevoa.largura * nevoa.passo, y1 - y0 + 12.0, nevoa.altura * nevoa.passo))
	if explorado3d == null or not explorado3d.cobre(precisa):
		explorado3d = Explorado3D.cobrindo(caixa)
		_tex3d = null
		_versao3d = -1


## Depois do olhar: lê o que o olho enxergou e marca no explorado 3D, um lado do cubo por quadro (seis
## quadros; ler tudo de uma vez travava o andar). A textura sobe no fim, se mudou.
func _explorar_3d() -> void:
	if explorado3d == null:
		_ler_olho_apos = -1
		return
	var t0 := Time.get_ticks_usec()
	explorado3d.marcar(olho.pontos_do_lado(_lado_lendo, AMOSTRAS_OLHO))
	ms_explorar = (Time.get_ticks_usec() - t0) / 1000.0
	_lado_lendo += 1
	if _lado_lendo < 6:
		return
	_lado_lendo = 0
	_ler_olho_apos = -1
	_subir_explorado3d()


## Sobe o explorado 3D: na primeira vez a textura inteira; depois só as camadas de altura que mudaram.
func _subir_explorado3d() -> void:
	if explorado3d == null or explorado3d.versao == _versao3d:
		return
	_versao3d = explorado3d.versao
	if _tex3d and _tex3d.get_width() == explorado3d.nx and _tex3d.get_height() == explorado3d.nz and _tex3d.get_layers() == explorado3d.ny:
		for j in explorado3d.sujas:
			_tex3d.update_layer(explorado3d.imagem_camada(int(j)), int(j))
		explorado3d.sujas.clear()
	else:
		_tex3d = Texture2DArray.new()
		_tex3d.create_from_images(explorado3d.imagens())
		_mat.set_shader_parameter("tex_explorado3d", _tex3d)
		_mat.set_shader_parameter("org3", explorado3d.origem)
		_mat.set_shader_parameter("tam3", explorado3d.tamanho())
		_mat.set_shader_parameter("camadas3", float(explorado3d.ny))
	_mat.set_shader_parameter("com_exp3d", com_nevoa)


## Cada andar guarda o seu explorado: subir a escada mostra o andar de cima ainda escondido,
## e descer de novo devolve o que já tinha sido visto embaixo (ou pelo vão, de cima).
func _trocar_andar_nevoa(cota: float) -> void:
	var k := roundi(cota * 10.0)
	if k == _andar_nevoa:
		return
	_explorados[_andar_nevoa] = Image.create_from_data(nevoa.largura, nevoa.altura, false, Image.FORMAT_L8, nevoa.explorado)
	var guardado: Image = _explorados.get(k)
	if guardado and guardado.get_width() == nevoa.largura and guardado.get_height() == nevoa.altura:
		nevoa.explorado = guardado.get_data()
	else:
		nevoa.explorado.fill(0)
	_explorados.erase(k)
	_andar_nevoa = k


## Os outros andares que o token vê pelos vãos (escada, mezanino, janela para fora): até 3 camadas, as mais
## perto do andar dele. O shader escolhe a camada pela altura de cada pixel (faixa de cada andar).
func _outros_andares(niv: Array, andar: float, outros: Array, vistos: Dictionary, faixas := {}) -> void:
	var antigas := {}
	for c in nevoa.camadas:
		antigas[roundi(float(c.cota) * 10.0)] = c
	nevoa.camadas = []
	_mat.set_shader_parameter("faixa0", _faixa(niv, andar))
	for i in range(1, CAMADAS):
		if i - 1 >= outros.size():
			continue
		var L := float(outros[i - 1])
		var k := roundi(L * 10.0)
		var c: Dictionary = antigas.get(k, {})
		if c.is_empty() or (c.vis as Image).get_width() != nevoa.largura or (c.vis as Image).get_height() != nevoa.altura:
			var ex: Image = _explorados.get(k)
			if ex == null or ex.get_width() != nevoa.largura or ex.get_height() != nevoa.altura:
				ex = nevoa.imagem_vazia()
			c = {"cota": L, "vis": nevoa.imagem_vazia(), "exp": ex}
		if faixas.has(L):
			nevoa.ver_camada_faixas(c.vis, c.exp, faixas[L])
		else:
			nevoa.ver_camada(c.vis, c.exp, vistos.get(L, []))
		_explorados[k] = c.exp
		nevoa.camadas.append(c)
		_subir("visivel%d" % i, c.vis)
		_subir("explorado%d" % i, c.exp)
		_mat.set_shader_parameter("faixa%d" % i, _faixa(niv, L))
	_mat.set_shader_parameter("camadas", 1 + nevoa.camadas.size())


## Alturas (mundo) dos pixels que contam como do andar L: do piso dele até pouco antes do piso de cima.
static func _faixa(niv: Array, L: float) -> Vector2:
	var i := niv.find(L)
	if i < 0:
		for j in niv.size():
			if absf(float(niv[j]) - L) < 0.05:
				i = j
	var lo := -1.0e5 if i <= 0 else L - 0.1
	var hi := 1.0e5 if i < 0 or i >= niv.size() - 1 else float(niv[i + 1]) - 0.1
	return Vector2(lo, hi)


func _visao_m(id: String) -> float:
	for t in construtor.dados.get("tokens_iniciais", []):
		if String(t.get("id", "")) == id:
			return float(t.get("visao_m", VISAO_PADRAO_M))
	return VISAO_PADRAO_M


## Vendo como um token: os outros só aparecem se estiverem na visão dele.
func _esconder_tokens(quem: String) -> void:
	var g := construtor.grade
	var meu := NAN  # o andar de quem vê (uma vez só)
	if com_nevoa and editor.estado.tokens.has(quem):
		var tq: Dictionary = editor.estado.tokens[quem]
		meu = _andar_da_nevoa(g.centro(tq.casa, int(tq.tamanho)), float(tq.cota))
	for id in construtor.ids_tokens():
		var no: Node3D = construtor.token_no(id)
		if no == null:
			continue
		var no_corte := construtor.token_no_corte(id)  # andar de cima cortado: some
		if not com_nevoa or id == quem or not editor.estado.tokens.has(id) or is_nan(meu):
			no.visible = no_corte
		else:
			var tk: Dictionary = editor.estado.tokens[id]
			var p := g.centro(tk.casa, int(tk.tamanho))
			var dele := _andar_da_nevoa(p, float(tk.cota))
			var visto := nevoa.visivel_em(p) if absf(dele - meu) < 0.05 else nevoa.visivel_na_camada(dele, p)
			no.visible = no_corte and visto


## A camada da névoa de quem está em p (cota): no terreno é uma só (ANDAR_TERRENO), por mais que o chão
## suba e desça; dentro de casa, o andar. Sem isto um token a 0,3 m não via outro a 0,5 m no mesmo campo.
func _andar_da_nevoa(p: Vector2, cota: float) -> float:
	if _bl == null:
		return cota
	return ANDAR_TERRENO if _bl.no_terreno(p, cota) else _bl.andar_do_token(p, cota)


func _subir(nome: String, img: Image) -> void:
	var t: ImageTexture = _tex.get(nome)
	if t and t.get_width() == img.get_width() and t.get_height() == img.get_height():
		t.update(img)
	else:
		t = ImageTexture.create_from_image(img)
		_tex[nome] = t
		_mat.set_shader_parameter("tex_" + nome, t)


## Pré-aquecer: os 6 lados do olho (profundidade, materiais do mapa sem luz) e um quadro da névoa numa
## tela de 8 x 8 que ninguém vê. Some no quadro seguinte; a visão de verdade refaz o olho quando precisa.
func _aquecer(centro: Vector3) -> void:
	if not is_inside_tree() or olho == null:
		return
	olho.olhar(centro + Vector3.UP * 1.6, 12.0)
	var vp := SubViewport.new()
	vp.size = Vector2i(8, 8)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var cam := Camera3D.new()
	cam.cull_mask = _CAMADA_AQUECER
	cam.position = centro + Vector3(0, 20, 0)
	cam.rotation_degrees = Vector3(-90, 0, 0)
	vp.add_child(cam)
	var q := MeshInstance3D.new()
	q.mesh = _quadro.mesh
	q.material_override = _mat
	q.extra_cull_margin = 16384.0
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.layers = _CAMADA_AQUECER
	vp.add_child(q)
	add_child(vp)
	cam.current = true
	# Sai depois do quadro que desenha (sem await: a camada pode sumir antes, como nos testes).
	get_tree().create_timer(0.05).timeout.connect(vp.queue_free)
