class_name EditorCena
extends Node
## Modo de construção: liga a receita, o histórico, o construtor e o arquivo.
## Entrada: lotes de operações (das ferramentas e do painel). Saída: receita mudada, mapa refeito, arquivo gravado.
## Não sabe desenhar parede nem calcular cômodo: isso é de EdicaoParedes. Aqui só se aplica, desfaz e grava.
## Também guarda o modo (qual ferramenta age) e o estado da partida (portas abertas, tokens),
## que fica fora da receita e fora do histórico: abrir porta e andar com token não é editar o mapa.

## Ctrl+O e Ctrl+Shift+S: o painel mostra a janela de escolher arquivo ("abrir" ou "gravar_como").
signal pedir_arquivo(modo: String)
signal mudou  ## a receita mudou (o painel e a grade se atualizam)
signal gravado(caminho: String)
signal modo_mudou(modo: String)
signal ferramenta_mudou  ## dica ou medida da ferramenta mudaram (o painel se atualiza)
signal cancelar  ## Esc ou clique direito: a ferramenta ativa larga o que estava fazendo
signal visao_mudou  ## porta, token ou "ver como" mudaram (a névoa se refaz)
signal andar_mudou  ## o andar ativo (ou a altura dele) mudou: corte, grade e câmera acompanham
signal casa_do_mouse_mudou  ## a casa debaixo do mouse mudou (o destaque acompanha)

## [modo, rótulo do botão, tecla]. Cada ferramenta age nos modos que ela lista em modos().
## Modos: [id, nome, tecla, espaço de trabalho, grupo na barra de ferramentas]. Fonte única das barras da
## interface (PainelEditor) e das teclas.
const MODOS := [
	["parede", "Parede", KEY_P, "construir", "Paredes"], ["sala", "Sala", KEY_R, "construir", "Paredes"],
	["mover", "Mover", KEY_V, "construir", "Paredes"], ["apagar", "Apagar", KEY_X, "construir", "Paredes"],
	["porta", "Porta", KEY_O, "construir", "Aberturas"], ["janela", "Janela", KEY_J, "construir", "Aberturas"],
	["vao", "Vão", KEY_B, "construir", "Aberturas"],
	["pilar", "Pilar", KEY_I, "construir", "Andar"], ["vazio", "Sem piso", KEY_K, "construir", "Andar"],
	["escada", "Escada", KEY_H, "construir", "Andar"],
	["telhado", "Telhado", KEY_Y, "construir", "Telhado"],
	["caverna", "Caverna", KEY_NONE, "construir", "Caverna"],
	["terreno", "Terreno", KEY_F2, "terreno", ""],
	["grupos", "Grupos", KEY_F3, "grupos", ""],
	["objetos", "Objetos", KEY_F4, "decorar", "Decorar"], ["espalhar", "Espalhar", KEY_NONE, "decorar", "Decorar"],
	["materiais", "Materiais", KEY_NONE, "decorar", "Decorar"],
	["formas", "Formas", KEY_NONE, "modelar", "Modelar"], ["vetor", "Vetor", KEY_NONE, "modelar", "Modelar"],
	["pintar", "Pintar", KEY_NONE, "modelar", "Modelar"], ["detalhes", "Detalhes", KEY_NONE, "modelar", "Modelar"],
	["jogar", "Jogar", KEY_T, "jogar", ""],
]
## Partes da receita que mudam o que barra movimento e visão (Bloqueios) e as caixas das casas (RaioCasas).
const SECOES_QUE_BARRAM := ["construcoes", "terreno", "grupos", "grade"]  ## objetos e formas: Bloqueios.com_objetos
## Espaços de trabalho (barra de cima): [id, nome, modo em que entra da primeira vez].
const ESPACOS := [["construir", "Construir", "parede"], ["terreno", "Terreno", "terreno"],
	["grupos", "Grupos", "grupos"], ["decorar", "Decorar", "objetos"], ["modelar", "Modelar", "formas"], ["jogar", "Jogar", "jogar"]]

@export var construtor: ConstrutorMapa
## Opcional: a câmera sobe e desce junto com o andar ativo.
@export var camera: CameraMesa
## Opcional: a sala de rede. Com ela, cada mudança daqui vai para as outras cópias e as de lá chegam aqui.
@export var sala: Sala
## Arquivo da cena editada. Rodando pelo editor do Godot grava em res://; no jogo exportado, em user://.
@export_file("*.json") var arquivo := "res://mapas/editor_paredes.json"

## Jeito da grade na tela (GradeVisivel): "chao" (desenhada no chão, segue relevo e andares), "mouse"
## (plano guia na altura do chão sob o mouse) ou "fixa" (plano guia na altura grade_altura do mundo).
var grade_guia := "chao"
var grade_altura := 0.0
## Casas marcadas no chão (mouse, destino, área): a GradeVisivel pinta no próprio chão.
var marcas := MarcasGrade.new()
var historico: Historico
## Caminho do andar em que se desenha. Trocar de andar corta a vista (andares de cima somem).
var andar: Array = []:
	set(v):
		if v == andar:
			return
		andar = v
		vendo_telhado = false
		_atualizar_andar()
## O telhado é o último "andar" da casa: Subir no andar mais alto vai para ele (PageUp). A casa aparece
## inteira, com o telhado, e a altura ativa (grade, câmera) fica no topo das paredes. O andar de desenho
## continua sendo o mais alto (é nele que a ala nova se apoia).
var vendo_telhado := false
var sujo := false  ## há mudança ainda não gravada
var caminho_atual := ""
var modo := "parede"
var ferramentas: Array = []  ## as ferramentas se registram aqui (FerramentaBase._ready)
var estado: EstadoMesa  ## a partida: portas abertas e onde cada token está
var vista_manual := false  ## no Jogar, PageUp/PageDown escolheu o andar visto (o corte deixa de seguir o token)
var ver_como := ""  ## "" = mestre (vê tudo); id de token = vê só o que esse token vê
var recorte := true  ## C: a parede na frente do foco (token ou centro da câmera) fica baixa
## U: o mestre vê as casas inteiras, com todos os andares e o telhado (sem o corte do andar ativo).
## Vendo como um token, quem manda é o corte dele.
var ver_tudo := false:
	set(v):
		ver_tudo = v
		_atualizar_corte()

var _bloqueios: Bloqueios
var _de_fora := false  ## aplicando algo que veio da rede: não mandar de volta
var _altura := 0.0  ## altura (m, no mundo) do piso do andar ativo
## "Nova casa": o próximo desenho (Parede/Sala) começa uma casa nova mesmo encostado em outra (geminadas).
var nova_casa := false
## "Travar na casa": todo desenho vai para a casa ativa, sem a regra automática (muro, anexo colado).
var travar_casa := false


func _ready() -> void:
	abrir.call_deferred()
	var destaque := DestaqueCasas.new()
	destaque.name = "DestaqueCasas"
	destaque.editor = self
	add_child(destaque)
	# ferramentas criadas aqui (a cena do editor pode ter sido regravada pelo Godot de cada máquina)
	for par in [[FerramentaObjetos.new(), "Objetos"], [FerramentaEspalhar.new(), "Espalhar"], [FerramentaMateriais.new(), "Materiais"], [FerramentaFormas.new(), "Formas"], [FerramentaVetor.new(), "Vetor"], [FerramentaPintar.new(), "Pintar"], [FerramentaDetalhes.new(), "Detalhes"], [FerramentaCaverna.new(), "Caverna"]]:
		var f: FerramentaBase = par[0]
		f.name = par[1]
		f.editor = self
		f.camera = camera
		add_child(f)
	if sala:
		sala.recebeu.connect(_ao_receber)
		sala.entrou.connect(_mandar_tudo)


var dados: Dictionary:
	get:
		return historico.dados if historico else {}


var grade: Grade:
	get:
		return Grade.de_receita(dados)


## Abre o arquivo (ou começa uma cena nova) e zera o histórico.
func abrir() -> void:
	caminho_atual = _caminho_leitura()
	var d: Dictionary = {}
	if FileAccess.file_exists(caminho_atual):
		var r := Receita.ler(caminho_atual)
		for e in r.erros:
			push_error("Receita %s: %s" % [caminho_atual, e])
		if r.erros.is_empty():
			d = r.dados
	if d.is_empty():
		d = receita_nova()
	_comecar(d)
	sujo = false
	mudou.emit()
	if sala and sala.papel == "mestre":
		_mandar_tudo(0)


## Abre outro mapa: ele passa a ser o arquivo da cena (Ctrl+S grava nele).
func abrir_arquivo(caminho: String) -> void:
	arquivo = caminho
	abrir()


## Grava com outro nome e continua editando o arquivo novo.
func gravar_como(caminho: String) -> void:
	arquivo = caminho if caminho.ends_with(".json") else caminho + ".json"
	gravar()


func _comecar(d: Dictionary) -> void:
	historico = Historico.new(d)
	historico.mudou.connect(_ao_mudar)
	andar = EdicaoParedes.andar_ativo(d)
	estado = EstadoMesa.da_receita(d)
	estado.mudou.connect(_ao_mudar_estado)
	_bloqueios = null
	_raio_casas = null
	ver_como = ""
	if construtor:
		construtor.estado = estado
		construtor.montar(d)
	_atualizar_andar()


## Cena vazia com os materiais da sala de teste (as texturas aparecem se estiverem no PC).
static func receita_nova() -> Dictionary:
	var d := Receita.nova("Construção nova", 1.5)
	var exemplo := Receita.ler("res://mapas/sala_teste.json")
	if exemplo.erros.is_empty():
		d.materiais = exemplo.dados.get("materiais", {}).duplicate(true)
	return d


## Aplica o resultado de uma edição ({ops, nome, andar}). Devolve true se algo mudou.
func aplicar(r: Dictionary) -> bool:
	if historico == null or r.is_empty() or r.get("ops", []).is_empty():
		return false
	# casa nova ganha grupo; peça apagada sai do grupo (no mesmo passo do Ctrl+Z)
	var ops: Array = r.ops + Grupos.acompanhar(dados, r.ops)
	var lote := historico.exec(ops, String(r.get("nome", "")), String(r.get("junta", "")))
	if lote.is_empty():
		return false
	if not r.get("andar", []).is_empty():
		andar = r.andar
	return true


## Começa do zero: tira construções, tokens, luzes e objetos (a grade e os materiais ficam).
## É um passo só do histórico: Ctrl+Z devolve tudo. O arquivo só muda quando gravar.
func limpar() -> bool:
	if historico == null:
		return false
	var ops: Array = []
	for lista in ["construcoes", "tokens_iniciais", "luzes", "objetos"]:
		var itens: Array = dados.get(lista, [])
		for i in range(itens.size() - 1, -1, -1):
			ops.append(Operacoes.apaga(dados, [lista], String(itens[i].get("id", ""))))
	if not aplicar({"ops": ops, "nome": "Limpar o mapa"}):
		return false
	andar = []
	ver_como = ""
	cancelar.emit()
	return true


func desfazer() -> void:
	if historico:
		historico.desfazer()


func refazer() -> void:
	if historico:
		historico.refazer()


# ------------------------------------------------------------------ andares
## Altura (m, no mundo) do piso do andar ativo: a grade, o mouse e o corte usam esta.
func altura_ativa() -> float:
	return _altura


## Vai para o andar de cima (1) ou de baixo (-1). Devolve false se não houver.
func trocar_andar(passo: int) -> bool:
	if historico == null or andar.is_empty():
		return false
	if modo == "jogar" and trocar_andar_da_casa(passo):
		return true
	# no Jogar o token escolhido continua escolhido (pedido do Gustavo): PageUp para ver o andar de cima e
	# clicar lá. A vista fica no andar escolhido até o token andar de novo.
	vista_manual = modo == "jogar"
	if vendo_telhado:
		if passo > 0:
			return false
		if modo != "jogar":
			cancelar.emit()  # descer do telhado: volta ao andar mais alto
		vendo_telhado = false
		_atualizar_andar()
		mudou.emit()
		return true
	var v := EdicaoAndares.vizinho(dados, andar, passo)
	if v.is_empty():
		if passo <= 0:
			return false
		ir_para_telhado()
		return true
	if modo != "jogar":
		cancelar.emit()
	andar = v
	mudou.emit()
	return true


## Sobe para o telhado da construção ativa (o andar mais alto fica como andar de desenho). Nos modos
## de construção, passa para o modo Telhado.
func ir_para_telhado() -> void:
	if historico == null or andar.size() < 4:
		return
	if modo != "jogar":
		cancelar.emit()
	var lista := EdicaoAndares.andares(dados, andar)
	if not lista.is_empty():
		andar = andar.slice(0, 3) + [String(lista[-1].id)]
	vendo_telhado = true
	_atualizar_andar()
	if modo != "jogar":
		trocar_modo("telhado")
	mudou.emit()


## Andar novo em cima do mais alto, com as paredes de fora copiadas (copiar = false: vazio).
func novo_andar(copiar := true) -> bool:
	if historico == null or andar.is_empty():
		return false
	cancelar.emit()
	return aplicar(EdicaoAndares.novo(dados, andar, copiar))


func apagar_andar() -> bool:
	if historico == null or andar.is_empty():
		return false
	cancelar.emit()
	return aplicar(EdicaoAndares.apagar(dados, andar))


## Arma o telhado automático de uma casa só: vai para o modo Telhado e o próximo clique escolhe a casa.
func armar_telhado_da_casa() -> void:
	if historico == null or andar.is_empty():
		return
	trocar_modo("telhado")
	var f := get_parent().find_children("*", "FerramentaTelhado", true, false)
	if not f.is_empty():
		(f[0] as FerramentaTelhado).armado = "automatico"


## Telhado automático de todas as casas do mapa (cada uma ganha o seu), num passo só do histórico.
func telhado_em_todas() -> bool:
	if historico == null:
		return false
	cancelar.emit()
	var ops: Array = []
	for c in dados.get("construcoes", []):
		var lista: Array = c.get("andares", [])
		if lista.is_empty():
			continue
		var r := EdicaoTelhado.automatico(dados, ["construcoes", String(c.id), "andares", String(lista[0].id)])
		ops.append_array(r.get("ops", []))
	var ok := aplicar({"ops": ops, "nome": "Telhado automático em todas"})
	if ok:
		ver_tudo = true
	return ok


## Divide a construção ativa em uma casa por grupo de paredes ligadas do térreo (mapa antigo).
func separar_casas() -> bool:
	if historico == null or andar.size() < 4:
		return false
	cancelar.emit()
	return aplicar(Construcoes.separar(dados, String(andar[1])))


## Casa debaixo do mouse ("" = nenhuma).
func casa_do_mouse() -> String:
	return _casa_do_mouse


## [[id, nome], ...] de todas as casas, na ordem da receita.
func lista_de_casas() -> Array:
	var saida: Array = []
	for c in dados.get("construcoes", []):
		saida.append([String(c.get("id", "")), String(c.get("nome", ""))])
	return saida


func renomear_casa(nome: String) -> bool:
	nome = nome.strip_edges()
	if historico == null or andar.size() < 2 or nome == "" or nome == nome_da_casa():
		return false
	return aplicar({"ops": [Operacoes.muda(dados, andar.slice(0, 2), {"nome": nome})], "nome": "Renomear casa"})


## Junta a casa id_outra na casa ativa (um passo do histórico).
func juntar_casa(id_outra: String) -> bool:
	if historico == null or andar.size() < 2:
		return false
	cancelar.emit()
	return aplicar(Construcoes.juntar(dados, String(andar[1]), id_outra))


## Casa ativa no terreno: base (m), giro (graus), posição (x, z). Um passo do histórico.
func mudar_lugar_casa(campos: Dictionary) -> bool:
	if historico == null or andar.size() < 2:
		return false
	return aplicar(Construcoes.mudar_lugar(dados, String(andar[1]), campos))


## Põe a casa ativa em cima do terreno (piso no ponto mais alto do chão embaixo dela).
func assentar_casa() -> bool:
	if historico == null or andar.size() < 2:
		return false
	return aplicar(Construcoes.assentar(dados, String(andar[1])))


## Aplana o terreno embaixo da casa ativa (um pouco abaixo do piso, com rampa em volta).
func aplanar_embaixo_da_casa() -> bool:
	if historico == null or andar.size() < 2:
		return false
	return aplicar(Construcoes.aplanar_embaixo(dados, String(andar[1])))


## Nome da casa ativa ("" sem casa).
func nome_da_casa() -> String:
	if andar.size() < 2:
		return ""
	var c = Receita.resolver(dados, andar.slice(0, 2))
	return String(c.get("nome", "")) if typeof(c) == TYPE_DICTIONARY else ""


## Passa a editar a casa id_c, no andar dela mais perto da altura ativa (no "andar" do telhado, o telhado dela).
func ir_para_casa(id_c: String) -> bool:
	if historico == null or id_c == "" or (andar.size() >= 2 and String(andar[1]) == id_c):
		return false
	var c = Receita.resolver(dados, ["construcoes", id_c])
	if typeof(c) != TYPE_DICTIONARY or c.get("andares", []).is_empty():
		return false
	var telhado := vendo_telhado
	var melhor: Dictionary = {}
	var dmin := INF
	for a in c.get("andares", []):
		var d := absf(Construcoes.cota_mundo(c, a) - _altura)
		if d < dmin - 1e-4:
			dmin = d
			melhor = a
	if telhado:
		andar = ["construcoes", id_c, "andares", String(melhor.id)]
		ir_para_telhado()
	else:
		andar = ["construcoes", id_c, "andares", String(melhor.id)]
		mudou.emit()
	return true


## Clique (fora do painel) nos modos de construção, menos Parede e Sala (essas acham a casa pelo desenho):
## a casa debaixo do mouse vira a ativa antes da ferramenta agir.
func _trocar_casa_pelo_clique(tela: Vector2) -> void:
	# pintar material não troca a casa editada: o corte dela esconderia o telhado que se quer pintar
	if modo in ["jogar", "parede", "sala", "terreno", "materiais", "formas", "espalhar", "vetor", "pintar", "detalhes"] or historico == null:
		return
	if get_viewport().gui_get_hovered_control() != null:
		return
	var p = RaioTela.no_plano_2d(get_viewport().get_camera_3d(), tela, _altura)
	if p != null:
		ir_para_casa(EdicaoAndares.construcao_em(dados, p))


## Telhado automático da casa ativa (troca o que houver nela); mostra a casa inteira.
func telhado_automatico(opc := {}) -> bool:
	if historico == null or andar.is_empty():
		return false
	cancelar.emit()
	var ok := aplicar(EdicaoTelhado.automatico(dados, andar, opc))
	if ok:
		ver_tudo = true
	return ok


func tirar_telhado() -> bool:
	if historico == null or andar.is_empty():
		return false
	cancelar.emit()
	return aplicar(EdicaoTelhado.apagar(dados, andar))


## Pé-direito do andar ativo (os andares de cima sobem ou descem junto).
func mudar_pe_direito(x: float) -> bool:
	if historico == null or andar.is_empty() or x <= 0.5:
		return false
	return aplicar(EdicaoAndares.mudar(dados, andar, {"pe_direito_m": snappedf(x, 0.01)}))


## Vai para o andar (da construção ativa, ou de outra) que está na altura "cota". Devolve true se achou.
func ir_para_cota(cota: float) -> bool:
	if historico == null:
		return false
	var achou: Array = []
	for ci in dados.get("construcoes", []).size():
		var c: Dictionary = dados.construcoes[ci]
		var y0 := Construcoes.base(c)
		for a in c.get("andares", []):
			if absf(y0 + float(a.get("cota_m", 0)) - cota) < 0.5:
				var cam: Array = ["construcoes", String(c.id), "andares", String(a.id)]
				if andar.size() >= 2 and String(andar[1]) == String(c.id):
					achou = cam
					break
				if achou.is_empty():
					achou = cam
	if achou.is_empty() or achou == andar:
		return not achou.is_empty()
	andar = achou
	mudou.emit()
	return true


## O corte vale só para uma casa: no Jogar, a casa onde está o token que se vê (fora de casa: nenhuma,
## todas aparecem inteiras); no resto, a casa que se edita, no andar ativo.
func _atualizar_corte() -> void:
	if construtor == null:
		return
	var novos := {}
	if historico != null:
		if modo == "jogar" and ver_como != "" and estado and estado.tokens.has(ver_como) and not vista_manual:
			var tk: Dictionary = estado.tokens[ver_como]
			var p := grade.centro(tk.casa, int(tk.tamanho))
			var cid := EdicaoAndares.construcao_em(dados, p)
			# em cima do telhado: a casa aparece inteira (com o telhado)
			if cid != "" and not bloqueios().no_telhado(p, float(tk.cota)):
				novos[cid] = float(tk.cota)
		elif modo == "jogar" and not ver_tudo:
			# mestre no Jogar (ou PageUp/PageDown com token): cada casa no andar dela (andar_visto), como no
			# BG3: a do token (vista escolhida à mão) e a debaixo do mouse; as outras aparecem inteiras
			for cid in [casa_do_token_seguido(), _casa_do_mouse]:
				if cid != "" and not novos.has(cid):
					var y := cota_vista(cid)
					if is_finite(y):
						novos[cid] = y
		elif andar.size() >= 4 and not ver_tudo:  # no "andar" do telhado o corte fica no topo: ele aparece
			novos[String(andar[1])] = _altura
	construtor.corte_m = INF
	construtor.cortes = novos


## No Jogar, o andar que se vê em cada casa: {id da casa: índice do andar (0 = o mais baixo)}; o índice
## igual ao número de andares = casa inteira (com telhado). Casa sem escolha: o térreo. Cada casa tem o seu
## (casas em alturas diferentes não dependem de um andar do mundo). Não vai na receita.
var andar_visto := {}


## Cotas (mundo) dos andares da casa cid, de baixo para cima.
func cotas_da_casa(cid: String) -> Array:
	var cotas: Array = []
	for c in dados.get("construcoes", []):
		if String(c.get("id", "")) == cid:
			for a in c.get("andares", []):
				cotas.append(Construcoes.cota_mundo(c, a))
			break
	cotas.sort()
	return cotas


## Cota (mundo) do andar que se vê na casa cid no Jogar; INF = a casa inteira (nada corta).
func cota_vista(cid: String) -> float:
	var cotas := cotas_da_casa(cid)
	if cotas.is_empty():
		return INF
	var i := int(andar_visto.get(cid, 0))
	return INF if i >= cotas.size() else float(cotas[clampi(i, 0, cotas.size() - 1)])


## A casa onde está o token seguido ("" = nenhum ou fora de casa).
func casa_do_token_seguido() -> String:
	if ver_como == "" or estado == null or not estado.tokens.has(ver_como):
		return ""
	var tk: Dictionary = estado.tokens[ver_como]
	return EdicaoAndares.construcao_em(dados, grade.centro(tk.casa, int(tk.tamanho)))


## PageUp/PageDown no Jogar: sobe ou desce o andar visto da casa do token seguido ou, sem ele, da casa
## debaixo do mouse. Acima do último andar a casa fica inteira (telhado). false = nenhuma casa à vista.
func trocar_andar_da_casa(passo: int) -> bool:
	var cid := casa_do_token_seguido()
	if cid == "":
		cid = _casa_do_mouse
	if cid == "":
		return false
	var n := cotas_da_casa(cid).size()
	var atual := int(andar_visto.get(cid, 0))
	if cid == casa_do_token_seguido() and not vista_manual:
		atual = _indice_da_cota(cid, float(estado.tokens[ver_como].cota))  # começa do andar do token
	andar_visto[cid] = clampi(atual + passo, 0, n)
	vista_manual = cid == casa_do_token_seguido()
	# a grade, o plano do mouse e a câmera vão para o andar visto dessa casa
	var y := cota_vista(cid)
	_altura = y if is_finite(y) else float(cotas_da_casa(cid).back()) + 3.0
	if camera:
		camera.mudar_altura(_altura)
	_atualizar_corte()
	andar_mudou.emit()
	return true


func _indice_da_cota(cid: String, cota: float) -> int:
	var cotas := cotas_da_casa(cid)
	var i := 0
	for k in cotas.size():
		if float(cotas[k]) <= cota + 0.15:  # no meio da escada: o andar de baixo (o que se vê)
			i = k
	return i


## "Casa: andar 2 de 3" da casa do token seguido ou debaixo do mouse ("" = nenhuma).
func andar_visto_texto() -> String:
	var cid := casa_do_token_seguido() if vista_manual else ""
	if cid == "":
		cid = _casa_do_mouse
	if cid == "":
		return ""
	var n := cotas_da_casa(cid).size()
	var i := int(andar_visto.get(cid, 0))
	return "%s: %s" % [nome_de(cid), "inteira" if i >= n else "andar %d de %d" % [i + 1, n]]


func nome_de(cid: String) -> String:
	for c in dados.get("construcoes", []):
		if String(c.get("id", "")) == cid:
			return String(c.get("nome", cid))
	return cid


var _casa_do_mouse := ""
## Onde o mouse está na tela (pelo último movimento recebido). Viewport.get_mouse_position() lê o cursor do
## sistema, que não acompanha o mouse simulado (testes, godot-ai) e pode errar com o jogo embutido no editor.
var mouse_tela := Vector2(-1e6, -1e6)
var _casa_mouse_antes := Vector2i(1 << 30, 0)
var sujo_mouse := true  ## a receita mudou: refazer a casa debaixo do mouse


## (CamadaVisao, a cada quadro) Onde o mouse do mestre está no chão do andar que se vê (mundo, x e z;
## INF = em cima do painel: fica como estava). No Jogar, a casa debaixo dele é a que se corta.
func mouse_no_chao(p: Vector2) -> void:
	if historico == null or not is_finite(p.x):
		return
	var casa := grade.casa_de(p)
	if casa == _casa_mouse_antes and not sujo_mouse:
		return  # mesma casa da grade: nada muda (construcao_em percorre as plantas)
	_casa_mouse_antes = casa
	sujo_mouse = false
	mouse_na_casa(EdicaoAndares.construcao_em(dados, p))


## A casa debaixo do mouse ("" = nenhuma), achada por quem olha o raio do mouse (CamadaVisao.foco).
func mouse_na_casa(cid: String) -> void:
	if cid != _casa_do_mouse:
		_casa_do_mouse = cid
		casa_do_mouse_mudou.emit()
		if modo == "jogar":
			_atualizar_corte()


var _raio_casas: RaioCasas
## Que casa o raio do mouse acerta (refeito quando a receita muda).
func raio_casas() -> RaioCasas:
	if _raio_casas == null:
		_raio_casas = RaioCasas.de(dados, bloqueios() if historico else null)
	return _raio_casas


func _atualizar_andar() -> void:
	var h := 0.0
	if historico != null and andar.size() >= 4:
		var c = Receita.resolver(dados, andar.slice(0, 2))
		var a = Receita.resolver(dados, andar)
		if typeof(c) == TYPE_DICTIONARY and typeof(a) == TYPE_DICTIONARY:
			h = Construcoes.cota_mundo(c, a)
			if vendo_telhado:
				h += float(a.get("pe_direito_m", 3.0))  # o "andar" do telhado: no topo das paredes
	_altura = h
	_atualizar_corte()
	if camera:
		camera.mudar_altura(h)
	andar_mudou.emit()


func mudar_grade(lado_m: float) -> void:
	if historico == null or lado_m <= 0.0 or is_equal_approx(grade.lado_m, lado_m):
		return
	aplicar({"ops": [Operacoes.muda(dados, ["grade"], {"lado_m": snappedf(lado_m, 0.001)})], "nome": "Mudar grade"})


func gravar() -> void:
	var c := _caminho_escrita()
	DirAccess.make_dir_recursive_absolute(c.get_base_dir())
	var err := Receita.gravar(c, dados)
	if err != OK:
		push_error("Não deu para gravar %s (erro %d)" % [c, err])
		return
	caminho_atual = c
	sujo = false
	gravado.emit(c)
	mudou.emit()


## O que barra movimento, visão e luz agora (paredes + portas fechadas). Refeito só quando algo muda.
func bloqueios() -> Bloqueios:
	if _bloqueios == null and historico != null:
		_bloqueios = Bloqueios.da_receita(dados, estado.portas if estado else {})
	return _bloqueios


## Porta abriu ou fechou: troca só ela nos Bloqueios (e na grade de superfícies), sem montar tudo de novo.
func _trocar_porta(id: String) -> void:
	if _bloqueios == null:
		return
	for f in ferramentas:
		if is_instance_valid(f):
			f.esperar_contas()
	var novo := _bloqueios.com_porta(id, estado.porta_aberta(id))
	if novo == null:
		_bloqueios = null
		_raio_casas = null
		return
	Caminho.trocar_bloqueios(_bloqueios, novo, novo.get_meta("caixa_mudou"))
	_bloqueios = novo


## Objetos mudaram: troca só as bordas dos que barram (armário, estante) nos Bloqueios e na grade de
## superfícies (na cidade, remontar tudo levava ~160 ms por objeto movido).
func _trocar_objetos() -> void:
	if _bloqueios == null:
		return
	for f in ferramentas:
		if is_instance_valid(f):
			f.esperar_contas()
	var novo: Bloqueios = _bloqueios.com_objetos(dados)
	var caixa: Rect2 = novo.get_meta("caixa_mudou")
	if caixa.has_area():  # nada barrava antes nem agora (tapete, cadeira): fica o que estava
		Caminho.trocar_bloqueios(_bloqueios, novo, caixa)
		_bloqueios = novo


func trocar_modo(novo: String) -> void:
	if novo == modo or not MODOS.any(func(m): return m[0] == novo):
		return
	cancelar.emit()
	modo = novo
	_modo_do_espaco[espaco_de(novo)] = novo
	_atualizar_corte()
	modo_mudou.emit(modo)
	ferramenta_mudou.emit()


var _modo_do_espaco := {}  ## espaço -> último modo usado nele (voltar ao espaço volta à ferramenta)


## O espaço de trabalho do modo ("construir", "terreno", "grupos", "jogar").
static func espaco_de(m: String) -> String:
	for par in MODOS:
		if par[0] == m:
			return String(par[3])
	return ""


func espaco() -> String:
	return espaco_de(modo)


## Vai para o espaço de trabalho, na última ferramenta usada nele.
func trocar_espaco(e: String) -> void:
	for par in ESPACOS:
		if par[0] == e:
			trocar_modo(String(_modo_do_espaco.get(e, par[2])))


## A tecla do modo, escrita ("P", "F2"); "" se não tem.
static func tecla_do_modo(m: String) -> String:
	for par in MODOS:
		if par[0] == m:
			return OS.get_keycode_string(par[2])
	return ""


func ferramenta_ativa() -> FerramentaBase:
	for f in ferramentas:
		if is_instance_valid(f) and f.ativa():
			return f
	return null


func dica() -> String:
	var f := ferramenta_ativa()
	return f.dica() if f else ""


func medida() -> String:
	var f := ferramenta_ativa()
	return f.medida if f else ""


func _ao_mudar(lote: Dictionary, sentido: int) -> void:
	if sala and not _de_fora and sentido != 0:
		sala.enviar({"t": "lote", "ops": lote.ops, "nome": lote.get("nome", ""), "sentido": sentido})
	estado.sincronizar(dados)  # porta ou token novo entra no estado; o que sumiu sai
	if ver_como != "" and not estado.tokens.has(ver_como):
		ver_como = ""
	# o que barra (paredes, terreno, grupos escondidos) só muda com essas partes da receita: pôr tocha,
	# objeto, token ou mudar material não refaz os bloqueios (na cidade de 33 casas eram ~160 ms)
	var al := Historico.alcance(lote)
	if al.tudo or (al.secoes.any(func(x): return x in SECOES_QUE_BARRAM) and not EdicaoMateriais.so_aparencia(lote.ops)):
		_bloqueios = null
		_raio_casas = null
	elif "objetos" in al.secoes or "formas" in al.secoes:
		_trocar_objetos()
	sujo_mouse = true
	if construtor:
		construtor.atualizar(lote, sentido)
	if andar.is_empty() or Receita.resolver(dados, andar) == null:
		andar = EdicaoParedes.andar_ativo(dados)
	_atualizar_andar()  # a cota do andar pode ter mudado (pé-direito de baixo)
	sujo = true
	mudou.emit()


func _ao_mudar_estado(o_que: String, id: String) -> void:
	if o_que == "porta":
		_trocar_porta(id)
	elif o_que == "token" and id == ver_como:
		vista_manual = false  # o token andou: a vista volta a segui-lo
		_atualizar_corte()  # entrou ou saiu de casa, subiu ou desceu
	if sala and not _de_fora:
		if o_que == "porta":
			sala.enviar({"t": "porta", "id": id, "aberta": estado.porta_aberta(id)})
		elif o_que == "token" and estado.tokens.has(id):
			var tk: Dictionary = estado.tokens[id]
			sala.enviar({"t": "token", "id": id, "casa": tk.casa, "caminho": tk.get("caminho", []), "cota": tk.cota, "cotas": tk.get("cotas", [])})
	visao_mudou.emit()


# ------------------------------------------------------------------ rede
## (mestre) Manda a receita e o estado inteiros para quem chegou (para = 0: todos).
func _mandar_tudo(para: int) -> void:
	if sala == null or historico == null:
		return
	var toks := {}
	for id in estado.tokens:
		toks[id] = {"casa": estado.tokens[id].casa, "cota": estado.tokens[id].cota}
	sala.enviar({"t": "tudo", "dados": dados, "portas": estado.portas, "tokens": toks}, para)


func _ao_receber(msg: Dictionary, _de: int) -> void:
	if historico == null:
		return
	_de_fora = true
	match String(msg.get("t", "")):
		"tudo":
			_comecar(msg.get("dados", {}).duplicate(true))
			for id in msg.get("portas", {}):
				estado.abrir_porta(String(id), bool(msg.portas[id]))
			for id in msg.get("tokens", {}):
				estado.por_token(String(id), msg.tokens[id].casa, [], float(msg.tokens[id].get("cota", NAN)))
			sujo = false
			mudou.emit()
		"lote":
			historico.externo({"ops": msg.get("ops", []), "nome": msg.get("nome", "")}, int(msg.get("sentido", 1)))
		"porta":
			estado.abrir_porta(String(msg.get("id", "")), bool(msg.get("aberta", false)))
		"token":
			estado.por_token(String(msg.get("id", "")), msg.get("casa", Vector2i.ZERO), msg.get("caminho", []), float(msg.get("cota", NAN)), msg.get("cotas", []))
	_de_fora = false


## "" volta para a visão do mestre; um id de token mostra só o que ele vê (névoa).
func ver_como_token(id: String) -> void:
	if id != "" and (estado == null or not estado.tokens.has(id)):
		id = ""
	if id != ver_como:
		ver_como = id
		vista_manual = false  # outro token escolhido: a vista volta a segui-lo
		_atualizar_corte()
		visao_mudou.emit()
		ferramenta_mudou.emit()


func _caminho_leitura() -> String:
	var u := _caminho_usuario()
	if not OS.has_feature("editor") and FileAccess.file_exists(u):
		return u
	return arquivo


func _caminho_escrita() -> String:
	return arquivo if OS.has_feature("editor") else _caminho_usuario()


func _caminho_usuario() -> String:
	return "user://mapas/" + arquivo.get_file()


## Ctrl+Z/Y/S/O vêm antes da interface: valem mesmo com um campo de número em foco.
func _input(e: InputEvent) -> void:
	var mm := e as InputEventMouseMotion
	if mm:
		mouse_tela = mm.position
		return
	var mb := e as InputEventMouseButton
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		_trocar_casa_pelo_clique(mb.position)
		return
	var k := e as InputEventKey
	if k == null or not k.pressed or k.echo or not (k.ctrl_pressed or k.meta_pressed):
		return
	match k.physical_keycode:
		KEY_Z:
			if k.shift_pressed:
				refazer()
			else:
				desfazer()
		KEY_Y:
			refazer()
		KEY_S:
			if k.shift_pressed:
				pedir_arquivo.emit("gravar_como")
			else:
				gravar()
		KEY_O:
			pedir_arquivo.emit("abrir")
		_:
			return
	get_viewport().set_input_as_handled()


## Letras escolhem o modo; Esc cancela. Só quando nenhum campo de texto está com o teclado.
func _unhandled_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k == null or not k.pressed or k.echo or k.ctrl_pressed or k.meta_pressed or k.alt_pressed:
		return
	if k.physical_keycode == KEY_C:
		recorte = not recorte
		ferramenta_mudou.emit()
		get_viewport().set_input_as_handled()
		return
	if k.physical_keycode == KEY_U:
		ver_tudo = not ver_tudo
		ferramenta_mudou.emit()
		get_viewport().set_input_as_handled()
		return
	if k.physical_keycode == KEY_ESCAPE:
		cancelar.emit()
		ferramenta_mudou.emit()
		get_viewport().set_input_as_handled()
		return
	if k.physical_keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
		trocar_andar(1 if k.physical_keycode == KEY_PAGEUP else -1)
		get_viewport().set_input_as_handled()
		return
	for m in MODOS:
		if k.physical_keycode == m[2]:
			trocar_modo(m[0])
			get_viewport().set_input_as_handled()
			return
