class_name PainelEditor
extends CanvasLayer
## A interface do editor, em quatro faixas em volta do mapa:
##   BarraTopo (cima): mapa, desfazer, espaços de trabalho (Construir, Terreno, Grupos, Jogar), vista, rede.
##   BarraFerramentas (esquerda): as ferramentas do espaço atual.
##   Propriedades (direita): as seções que servem agora (casa, andar, parede, peça, telhado, terreno,
##     grupos, token), cada uma dobrável.
##   BarraStatus (rodapé): dica da ferramenta, medida, contagem, arquivo.
##   NavegadorAssets (em cima do rodapé, só no Decorar): os assets com miniatura.
## Aqui só se monta e se junta tudo; cada parte (sistemas/editor/painel/) cuida dos próprios controles.
## Entrada: cliques. Saída: chama o EditorCena e as ferramentas. Não tem regra.

@export var editor: EditorCena
@export var ferramenta: FerramentaParedes
@export var aberturas: FerramentaAberturas
@export var ferr_andar: FerramentaAndar
@export var ferr_telhado: FerramentaTelhado

## Os controles estão sendo preenchidos daqui: os sinais deles não agem.
var mudando := false
var ferr_terreno: FerramentaTerreno
## O painel de desempenho (F12 e o botão da barra de cima trocam o jeito dele); achado na cena.
var desempenho: PainelDesempenho
var casa: SecaoCasa
var andar: SecaoAndar
var telhado: SecaoTelhado
var parede: SecaoParede
var pecas: SecaoPecas
var terreno: SecaoTerreno
var grupos: SecaoGrupos
var token: SecaoToken
var objeto: SecaoObjeto
var objetos: FerramentaObjetos
var materiais: FerramentaMateriais
var espalhar: FerramentaEspalhar
var caverna: FerramentaCaverna
var secao_caverna: SecaoCaverna
var secao_espalhar: SecaoEspalhar
var secao_materiais: SecaoMateriais
var formas: FerramentaFormas
var secao_formas: SecaoFormas
var vetor: FerramentaVetor
var secao_vetor: SecaoVetor
var pintar: FerramentaPintar
var secao_pintar: SecaoPintar
var detalhes: FerramentaDetalhes
var secao_detalhes: SecaoDetalhes
var navegador: NavegadorAssets
var topo: BarraTopo
var ferramentas: BarraFerramentas
var propriedades: Propriedades
var status: BarraStatus
var escala := 0.0  ## escala da interface (0 = automática), gravada neste computador
var _contagem := ""


func _ready() -> void:
	ferr_terreno = _do_tipo(editor.ferramentas, "FerramentaTerreno") as FerramentaTerreno
	desempenho = _do_tipo(get_parent().get_children(), "PainelDesempenho") as PainelDesempenho
	objetos = _do_tipo(editor.ferramentas, "FerramentaObjetos") as FerramentaObjetos
	materiais = _do_tipo(editor.ferramentas, "FerramentaMateriais") as FerramentaMateriais
	espalhar = _do_tipo(editor.ferramentas, "FerramentaEspalhar") as FerramentaEspalhar
	caverna = _do_tipo(editor.ferramentas, "FerramentaCaverna") as FerramentaCaverna
	formas = _do_tipo(editor.ferramentas, "FerramentaFormas") as FerramentaFormas
	vetor = _do_tipo(editor.ferramentas, "FerramentaVetor") as FerramentaVetor
	pintar = _do_tipo(editor.ferramentas, "FerramentaPintar") as FerramentaPintar
	detalhes = _do_tipo(editor.ferramentas, "FerramentaDetalhes") as FerramentaDetalhes
	# a coluna da direita primeiro (os campos dela vêm antes na árvore)
	propriedades = Propriedades.new(self)
	_por(propriedades)
	casa = SecaoCasa.new(self)
	andar = SecaoAndar.new(self)
	parede = SecaoParede.new(self)
	pecas = SecaoPecas.new(self)
	telhado = SecaoTelhado.new(self)
	terreno = SecaoTerreno.new(self)
	grupos = SecaoGrupos.new(self)
	token = SecaoToken.new(self)
	objeto = SecaoObjeto.new(self)
	secao_materiais = SecaoMateriais.new(self)
	secao_espalhar = SecaoEspalhar.new(self)
	secao_caverna = SecaoCaverna.new(self)
	secao_formas = SecaoFormas.new(self)
	secao_vetor = SecaoVetor.new(self)
	secao_pintar = SecaoPintar.new(self)
	secao_detalhes = SecaoDetalhes.new(self)
	for s: SecaoPainel in [casa, andar, parede, pecas, telhado, secao_caverna, terreno, grupos, token, objeto, secao_espalhar, secao_materiais, secao_formas, secao_vetor, secao_pintar, secao_detalhes]:
		propriedades.por(s)
	topo = BarraTopo.new(self)
	_por(topo)
	ferramentas = BarraFerramentas.new(self)
	_por(ferramentas)
	navegador = NavegadorAssets.new(self)
	_por(navegador)
	status = BarraStatus.new(self)
	_por(status)

	escala = UI.escala_gravada()
	get_viewport().size_changed.connect(_reaplicar_escala)
	_reaplicar_escala()
	get_viewport().gui_release_focus.call_deferred()  # nada da interface começa com o teclado
	editor.mudou.connect(_ao_mudar_receita)
	editor.ferramenta_mudou.connect(atualizar)
	editor.modo_mudou.connect(func(_m): atualizar())
	editor.visao_mudou.connect(atualizar)
	editor.andar_mudou.connect(_ao_mudar_receita)
	editor.casa_do_mouse_mudou.connect(func(): status.atualizar(_contagem))  # o rodapé diz o andar da casa
	editor.pedir_arquivo.connect(escolher_arquivo)
	if objetos:
		objetos.selecao_mudou.connect(atualizar)
		objetos.asset_mudou.connect(atualizar)
	if materiais:
		materiais.material_mudou.connect(atualizar)
	if formas:
		formas.escolha_mudou.connect(atualizar)
	if vetor:
		vetor.curvas_mudaram.connect(atualizar)
	if pintar:
		pintar.pintura_mudou.connect(atualizar)
	if detalhes:
		detalhes.detalhes_mudaram.connect(atualizar)
	_ao_mudar_receita()


func _por(c: Control) -> void:
	c.theme = UI.tema()
	add_child(c)
	c.call("montar")


## O primeiro nó da lista com o script de class_name "classe" (null se não há).
static func _do_tipo(lista: Array, classe: String) -> Node:
	for n in lista:
		if is_instance_valid(n) and n.get_script() and (n.get_script() as Script).get_global_name() == classe:
			return n
	return null


# ------------------------------------------------------------------ arquivo
## Janela de escolher arquivo. Rodando pelo Godot mostra o projeto (res://mapas); no jogo exportado, user://.
func escolher_arquivo(modo: String) -> void:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE if modo == "abrir" else FileDialog.FILE_MODE_SAVE_FILE
	fd.access = FileDialog.ACCESS_RESOURCES if OS.has_feature("editor") else FileDialog.ACCESS_USERDATA
	fd.filters = PackedStringArray(["*.json ; Mapas da Mesa 3D"])
	fd.title = "Abrir mapa" if modo == "abrir" else "Salvar mapa como"
	fd.current_dir = editor.arquivo.get_base_dir() if OS.has_feature("editor") else "user://mapas"
	fd.current_file = editor.arquivo.get_file() if modo != "abrir" else ""
	fd.size = Vector2i(760, 480)
	fd.theme = UI.tema()
	fd.file_selected.connect(func(c): _arquivo_escolhido(modo, c); fd.queue_free())
	fd.canceled.connect(fd.queue_free)
	add_child(fd)
	fd.popup_centered()


func _arquivo_escolhido(modo: String, caminho: String) -> void:
	if modo == "abrir":
		editor.abrir_arquivo(caminho)
	else:
		editor.gravar_como(caminho)


# ------------------------------------------------------------------ escala e desempenho
func mudar_escala(nova: float) -> void:
	if mudando:
		return
	escala = nova
	UI.gravar_escala(nova)
	_reaplicar_escala()


func _reaplicar_escala() -> void:
	UI.aplicar_escala(get_tree().root, escala)


## Jeito do painel de desempenho: 0 escondido, 1 resumo, 2 completo.
func jeito_desempenho() -> int:
	return desempenho.jeito if desempenho else 0


func trocar_desempenho() -> void:
	if desempenho:
		desempenho.trocar_jeito()
	atualizar()


# ------------------------------------------------------------------ atualizar
## Contar paredes e cômodos custa: só quando a receita muda, não a cada movimento do mouse.
func _ao_mudar_receita() -> void:
	if editor == null or editor.historico == null:
		return
	var n_paredes := 0
	var n_comodos := 0
	var n_aberturas := 0
	if not editor.andar.is_empty():
		var a = Receita.resolver(editor.dados, editor.andar)
		if typeof(a) == TYPE_DICTIONARY:
			n_paredes = a.get("trechos", []).size()
			n_comodos = Planta.faces_do_andar(a).size()
			n_aberturas = a.get("aberturas", []).size()
	_contagem = "%d paredes · %d cômodos · %d aberturas" % [n_paredes, n_comodos, n_aberturas]
	atualizar()


## Mostra o estado do editor em todas as partes.
func atualizar() -> void:
	if editor == null or editor.historico == null or status == null:
		return
	mudando = true
	topo.atualizar()
	ferramentas.atualizar()
	navegador.atualizar()
	propriedades.atualizar()
	mudando = false
	status.atualizar(_contagem)
