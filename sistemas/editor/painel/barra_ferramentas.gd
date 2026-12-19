class_name BarraFerramentas
extends PanelContainer
## Coluna da esquerda: as ferramentas do espaço de trabalho atual, em grupos com título, cada uma com a
## tecla ao lado. Construir/Grupos/Jogar: os modos do EditorCena.MODOS; Terreno: os pincéis da
## FerramentaTerreno. Embaixo, as teclas do que está escolhido. Só refaz os botões quando o espaço muda.
## Entrada: cliques. Saída: EditorCena.trocar_modo / FerramentaTerreno.ferramenta. Sem regra.

## Pincéis do terreno por grupo (ids da FerramentaTerreno.FERRAMENTAS).
const GRUPOS_TERRENO := [["Relevo", ["subir", "descer", "alisar", "nivelar"]], ["Pintura", ["pintar", "apagar"]],
	["Água", ["lago", "rio", "tirar_agua"]]]
## Teclas de cada espaço (embaixo dos botões).
const TECLAS := {
	"construir": "Shift: 15°\nAlt: sem grade\nPageUp/Down: andar\nU: ver tudo · C: recorte\nEsc: cancela",
	"terreno": "[ ]: tamanho do pincel\nCtrl+Z: desfaz a pincelada",
	"grupos": "Clique: grupo de fora\nAlt+clique: a peça\nShift: soma à escolha\nArrastar: move\n[ ]: gira 15° (Shift 90°)\nCtrl+G agrupa\nCtrl+Shift+G desfaz\nCtrl+D duplica\nDelete apaga",
	"decorar": "Navegador: escolhe o asset\nClique: coloca / escolhe\nShift: soma à escolha\nArrastar: move\nAlt: sem grade · Ctrl: meia\n[ ]: gira 15° (Shift 90°)\nAlt+roda: tamanho\nCtrl+D duplica\nDelete apaga\nEsc: para de colocar\n\nEspalhar:\nArrastar espalha · Ctrl apaga\n[ ]: tamanho do pincel\n\nMateriais:\nClique pinta · arrastar\nShift: a casa toda\nAlt+clique: pega",
	"modelar": "Clique: escolhe a forma\nTab: entra nas peças\nG/R/F: mover, girar, escalar\nShift: sem passo\nCtrl+D duplica · Ctrl+G agrupa\nH: esconde a peça\nDelete apaga · Esc solta\n\nVetor:\nClique: ponto · arrastar: alças\nClique no 1º ponto: fecha\nEnter: termina aberta\nAlt: canto / sem encaixe\n\nPintar:\nArrastar: pinta · Ctrl: apaga\n1-4: camada · [ ]: pincel\n\nDetalhes:\nClique: cola · Ctrl: tira\n[ ]: tamanho",
	"jogar": "Clique: escolhe e anda\nN: novo token\nL: tocha\nF: a vista segue o token\nDelete: tira o token\nEsc: solta\nShift+clique: leva direto",
}

var painel: PainelEditor
var editor: EditorCena
var _coluna: VBoxContainer
var _espaco := "-"
var _botoes := {}  ## modo (ou pincel do terreno) -> Button
var _teclas: Label


func _init(p: PainelEditor) -> void:
	painel = p
	editor = p.editor
	name = "BarraFerramentas"
	UI.fundo_barra(self, 6)
	UI.faixa(self, "esquerda")


func montar() -> void:
	var rolagem := ScrollContainer.new()
	rolagem.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(rolagem)
	_coluna = VBoxContainer.new()
	_coluna.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_coluna.add_theme_constant_override("separation", 3)
	rolagem.add_child(_coluna)


## Refaz os botões (só quando o espaço muda) e marca o escolhido.
func atualizar() -> void:
	var e := editor.espaco()
	if e != _espaco:
		_espaco = e
		_refazer_botoes()
	var ativo := editor.modo
	if e == "terreno" and painel.ferr_terreno:
		ativo = painel.ferr_terreno.ferramenta
	for k in _botoes:
		(_botoes[k] as Button).set_pressed_no_signal(k == ativo)


func _refazer_botoes() -> void:
	for f in _coluna.get_children():
		_coluna.remove_child(f)
		f.queue_free()
	_botoes.clear()
	var grupo := ButtonGroup.new()
	if _espaco == "terreno":
		for g in GRUPOS_TERRENO:
			UI.titulo(_coluna, String(g[0]))
			for id in g[1]:
				var nome := _nome_pincel(String(id))
				_botao(nome, "", "Pincel: " + nome.to_lower(), grupo, String(id), func(): _usar_pincel(String(id)))
	else:
		var titulo_antes := "-"
		for m in EditorCena.MODOS:
			if m[3] != _espaco:
				continue
			if String(m[4]) != titulo_antes:
				titulo_antes = String(m[4])
				if titulo_antes != "":
					UI.titulo(_coluna, titulo_antes)
			var modo: String = m[0]
			var tecla := OS.get_keycode_string(m[2])
			_botao(String(m[1]), tecla, "%s (%s)" % [m[1], tecla] if tecla != "" else String(m[1]), grupo, modo, func(): editor.trocar_modo(modo))
	var sep := HSeparator.new()
	_coluna.add_child(sep)
	_teclas = Label.new()
	_teclas.text = String(TECLAS.get(_espaco, ""))
	_teclas.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_teclas.custom_minimum_size.x = UI.LARGURA_FERRAMENTAS - 16
	_teclas.add_theme_font_size_override("font_size", UI.FONTE_PEQUENA)
	_teclas.add_theme_color_override("font_color", UI.APAGADO)
	_coluna.add_child(_teclas)


## Botão da ferramenta: nome à esquerda, tecla apagada à direita.
func _botao(nome: String, tecla: String, dica: String, grupo: ButtonGroup, chave: String, faz: Callable) -> void:
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = grupo
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.flat = true  # sem fundo (menos desenhos); a escolhida fica com a letra dourada
	b.add_theme_color_override("font_pressed_color", UI.TITULO)
	b.add_theme_color_override("font_hover_pressed_color", UI.TITULO)
	b.text = nome
	b.tooltip_text = dica
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(faz)
	if tecla != "":
		var t := Label.new()
		t.text = tecla
		t.add_theme_font_size_override("font_size", UI.FONTE_PEQUENA)
		t.add_theme_color_override("font_color", UI.APAGADO)
		t.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
		t.offset_left = -30
		t.offset_right = -6
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(t)
	_coluna.add_child(b)
	_botoes[chave] = b


func _usar_pincel(id: String) -> void:
	var ft := painel.ferr_terreno
	if ft == null:
		return
	editor.trocar_modo("terreno")
	ft.ferramenta = id
	ft.cancelar()
	editor.ferramenta_mudou.emit()


static func _nome_pincel(id: String) -> String:
	for par in FerramentaTerreno.FERRAMENTAS:
		if par[0] == id:
			return String(par[1])
	return id
