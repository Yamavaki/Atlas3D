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
var _explorados := {}  ## cota*10 -> explorado guardado de cada andar
var _andar_nevoa := 0
var _foco_visto := Vector3.INF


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
	if _sujo:
		refazer()
	_acertar_foco()


## Recorte do foco: a parede entre a câmera e o foco fica baixa (um toco) numa área grande em volta dele.
## Foco = os pés do token que se vê (segue o nó, anda junto na animação); sem token (o mestre montando o
## mapa), o centro da câmera no andar ativo. A tecla C (EditorCena.recorte) liga e desliga.
func _acertar_foco() -> void:
	if construtor == null:
		return
	var p := Vector3.INF
	if editor and editor.recorte:
		var no: Node3D = null
		if editor.modo == "jogar" and editor.ver_como != "":
			no = construtor.token_no(editor.ver_como)
		if no and no.is_visible_in_tree():
			p = no.global_position
		elif editor.camera:
			p = editor.camera.global_position
			p.y = editor.altura_ativa()
	if p != Vector3.INF:
		if not construtor.foco_ligado or not p.is_equal_approx(_foco_visto):
			construtor.focar(p, true)
			_foco_visto = p
	elif construtor.foco_ligado:
		construtor.focar(Vector3.ZERO, false)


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
	if _luz_suja:
		_luz_suja = false
		if com_luz:
			var luzes := Luz.da_receita(dados)
			nevoa.pintar_luz(luzes, Luz.poligonos(bl, luzes))
			_subir("luz", nevoa.imagem_luz())
	var quem := editor.ver_como if editor else ""
	com_nevoa = quem != "" and editor.estado and editor.estado.tokens.has(quem)
	if com_nevoa:
		var tk: Dictionary = editor.estado.tokens[quem]
		var g := construtor.grade
		var centro := g.centro(tk.casa, int(tk.tamanho))
		poligono_visao = Visao.poligono(bl, centro, _visao_m(quem), Bloqueios.VISAO, float(tk.cota))
		_trocar_andar_nevoa(float(tk.cota))
		nevoa.ver([poligono_visao])
		_subir("visivel", nevoa.imagem_visivel())
		_subir("explorado", nevoa.imagem_explorado())
	else:
		poligono_visao = PackedVector2Array()
	_esconder_tokens(quem)
	_mat.set_shader_parameter("com_nevoa", com_nevoa)
	_mat.set_shader_parameter("com_luz", com_luz)
	_mat.set_shader_parameter("origem", nevoa.origem)
	_mat.set_shader_parameter("tamanho", Vector2(nevoa.largura, nevoa.altura) * nevoa.passo)
	_quadro.visible = com_nevoa or com_luz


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
