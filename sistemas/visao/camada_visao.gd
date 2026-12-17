class_name CamadaVisao
extends Node3D
## Mostra a visão na tela: névoa de guerra ("ver como" um token) e, no nível baixo, a luz pintada das tochas
## (a luz real do Godot sem sombra atravessa parede; a pintada vem do polígono de luz e não vaza).
## Entrada: o construtor (receita e nível), o editor (estado, bloqueios, ver_como) se houver.
## Saída: um quadro de tela com o shader nevoa_tela e tokens escondidos fora da visão. Conta tudo com Visao/Luz/Nevoa.

const VISAO_PADRAO_M := 24.0

@export var construtor: ConstrutorMapa
@export var editor: EditorCena  ## opcional: sem editor não há "ver como", só a luz pintada

var nevoa: Nevoa
var com_nevoa := false
var com_luz := false
var poligono_visao := PackedVector2Array()  ## o último polígono de visão (para testes e para o painel)

var _quadro: MeshInstance3D
var _mat: ShaderMaterial
var _tex := {}
var _sujo := true
var _luz_suja := true
var _luz_andar := NAN  ## andar (cota) da luz pintada que está na textura
var _altura_vista := NAN
var _explorados := {}  ## cota*10 -> explorado guardado de cada andar
var _andar_nevoa := 0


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
	_mat.render_priority = Material.RENDER_PRIORITY_MIN  # antes dos outros transparentes: prévias e vidros ficam por cima
	_quadro.material_override = _mat
	_quadro.visible = false
	add_child(_quadro)
	if construtor:
		construtor.mapa_construido.connect(func(_i): marcar(true))
	if editor:
		editor.mudou.connect(func(): marcar(true))
		editor.visao_mudou.connect(func(): marcar(false))


## Pede para refazer no próximo quadro (luz = true quando as paredes ou as luzes podem ter mudado).
func marcar(luz := false) -> void:
	_sujo = true
	_luz_suja = _luz_suja or luz


func _process(_d: float) -> void:
	if editor and not is_equal_approx(editor.altura_ativa(), _altura_vista):
		_altura_vista = editor.altura_ativa()
		_sujo = true
	if _sujo:
		refazer()
	_acertar_foco()


## Recorte das paredes (como no The Sims): a parede virada para a câmera, com cômodo atrás, fica um toco
## inteira, para o mestre e para quem joga. Segue a direção da câmera; a tecla C (EditorCena.recorte) liga
## e desliga. Quem decide é o ConstrutorMapa/RecorteParedes; aqui só se passa para onde a câmera olha.
func _acertar_foco() -> void:
	if construtor == null:
		return
	var cam := get_viewport().get_camera_3d()
	var ligado := editor != null and editor.recorte and cam != null
	var olhar := Vector2(0, -1)
	if ligado:
		var f := -cam.global_basis.z
		olhar = Vector2(f.x, f.z)
	construtor.recortar(olhar, ligado)


## Refaz névoa e luz agora (os testes chamam direto).
func refazer() -> void:
	_sujo = false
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
	var visto := editor.altura_ativa() if editor else 0.0
	if com_nevoa:
		visto = float(editor.estado.tokens[quem].cota)
	visto = bl.andar_de(visto)
	if not is_equal_approx(visto, _luz_andar):
		_luz_andar = visto
		_luz_suja = true
	var com_coberto: bool = construtor.ajustes().luz_pintada
	if _luz_suja:
		_luz_suja = false
		if com_coberto:
			nevoa.pintar_coberto(_cobertos(dados, visto))
			_subir("coberto", nevoa.imagem_coberto())
		if com_luz:
			var luzes := Luz.da_receita(dados).filter(func(l): return absf(float(l.cota) - visto) < 0.5)
			nevoa.pintar_luz(luzes, Luz.poligonos(bl, luzes))
			_subir("luz", nevoa.imagem_luz())
		# só ilumina (e só tira o sol) entre o piso deste andar e a laje do de cima
		var teto := visto + _pe_direito(dados, visto) - 0.05  # o telhado (acima) não escurece
		for n in bl.niveis():
			if float(n) > visto + 0.5:
				teto = minf(teto, float(n) - 0.2)
		_mat.set_shader_parameter("luz_y", Vector2(visto - 0.25, teto))
	if com_nevoa:
		var tk: Dictionary = editor.estado.tokens[quem]
		var g := construtor.grade
		var centro := g.centro(tk.casa, int(tk.tamanho))
		var andar := bl.andar_de(float(tk.cota))  # num degrau da escada: o andar mais perto
		poligono_visao = Visao.poligono(bl, centro, _visao_m(quem), Bloqueios.VISAO, andar)
		_trocar_andar_nevoa(andar)
		nevoa.ver([poligono_visao])
		_subir("visivel", nevoa.imagem_visivel())
		_subir("explorado", nevoa.imagem_explorado())
	else:
		poligono_visao = PackedVector2Array()
	_esconder_tokens(quem)
	_mat.set_shader_parameter("com_nevoa", com_nevoa)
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
			if absf(float(c.get("pos", [0, 0, 0])[1]) + float(a.get("cota_m", 0)) - cota) < 0.5:
				pe = maxf(pe, float(a.get("pe_direito_m", 3.0)))
	return pe if pe > 0.0 else 3.0


## Cômodos do andar "visto" (mundo) que ficam debaixo de alguma coisa: andar de cima ou telhado.
## Pátio descoberto e casa sem telhado nem andar em cima ficam de fora (o sol entra).
static func _cobertos(dados: Dictionary, visto: float) -> Array:
	var saida: Array = []
	for c in dados.get("construcoes", []):
		var pos: Array = c.get("pos", [0, 0, 0])
		var xf := Transform2D(-deg_to_rad(float(c.get("giro", 0))), Vector2(float(pos[0]), float(pos[2])))
		var andares: Array = c.get("andares", [])
		var tem_telhado: bool = not c.get("telhados", []).is_empty()
		for a in andares:
			var cota := float(pos[1]) + float(a.get("cota_m", 0))
			if absf(cota - visto) > 0.5:
				continue
			var em_cima: bool = andares.any(func(b): return float(b.get("cota_m", 0)) > float(a.get("cota_m", 0)) + 0.5)
			if not em_cima and not tem_telhado:
				continue
			for q in Planta.do_andar(a).comodos:
				if not q.descoberto:
					saida.append(xf * PackedVector2Array(q.contorno))
	return saida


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
	if nevoa and Rect2(nevoa.origem, Vector2(nevoa.largura, nevoa.altura) * nevoa.passo).encloses(nova.grow(-folga * 0.5)):
		return  # ainda cabe: mantém o explorado
	nevoa = Nevoa.cobrindo(caixa, 0.25, folga)
	_explorados.clear()
	_tex.clear()
	_luz_suja = true


## Cada andar guarda o seu explorado: subir a escada mostra o andar de cima ainda escondido,
## e descer de novo devolve o que já tinha sido visto embaixo.
func _trocar_andar_nevoa(cota: float) -> void:
	var k := roundi(cota * 10.0)
	if k == _andar_nevoa:
		return
	_explorados[_andar_nevoa] = nevoa.explorado.duplicate()
	var guardado: PackedByteArray = _explorados.get(k, PackedByteArray())
	if guardado.size() == nevoa.explorado.size():
		nevoa.explorado = guardado
	else:
		nevoa.explorado.fill(0)
	_andar_nevoa = k


func _visao_m(id: String) -> float:
	for t in construtor.dados.get("tokens_iniciais", []):
		if String(t.get("id", "")) == id:
			return float(t.get("visao_m", VISAO_PADRAO_M))
	return VISAO_PADRAO_M


## Vendo como um token: os outros só aparecem se estiverem na visão dele.
func _esconder_tokens(quem: String) -> void:
	var g := construtor.grade
	for id in construtor.ids_tokens():
		var no: Node3D = construtor.token_no(id)
		if no == null:
			continue
		var no_corte := construtor.token_no_corte(id)  # andar de cima cortado: some
		if not com_nevoa or id == quem or not editor.estado.tokens.has(id):
			no.visible = no_corte
		else:
			var tk: Dictionary = editor.estado.tokens[id]
			var mesmo_andar := absf(float(tk.cota) - float(editor.estado.tokens[quem].cota)) < 0.5
			no.visible = no_corte and mesmo_andar and nevoa.visivel_em(g.centro(tk.casa, int(tk.tamanho)))


func _subir(nome: String, img: Image) -> void:
	var t: ImageTexture = _tex.get(nome)
	if t and t.get_width() == img.get_width() and t.get_height() == img.get_height():
		t.update(img)
	else:
		t = ImageTexture.create_from_image(img)
		_tex[nome] = t
		_mat.set_shader_parameter("tex_" + nome, t)
