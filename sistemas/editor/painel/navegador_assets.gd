class_name NavegadorAssets
extends PanelContainer
## Faixa de baixo do espaço Decorar: os assets do Catalogo com miniatura, busca e categorias (como o
## navegador de conteúdo de um motor de jogo). Clique escolhe o asset para colocar (FerramentaObjetos).
## Passar o mouse mostra nome, tamanho e como barra o token. Só mostra e pede; sem regra.

const ICONE := 72

var painel: PainelEditor
var editor: EditorCena
var _lista: ItemList
var _busca: LineEdit
var _categorias := {}  ## id -> Button
var _categoria := ""
var _ids: Array[String] = []  ## ordem dos itens da lista
var _miniaturas: Miniaturas
var _chave := "-"


func _init(p: PainelEditor) -> void:
	painel = p
	editor = p.editor
	name = "NavegadorAssets"
	UI.fundo_barra(self, 4)
	UI.faixa(self, "navegador")


func montar() -> void:
	_miniaturas = Miniaturas.new()
	add_child(_miniaturas)
	_miniaturas.pronta.connect(_ao_ficar_pronta)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	add_child(v)
	var topo := HBoxContainer.new()
	v.add_child(topo)
	var grupo := ButtonGroup.new()
	for par in [["", "Todos"]] + Catalogo.CATEGORIAS:
		var b := UI.botao(String(par[1]), topo)
		b.toggle_mode = true
		b.button_group = grupo
		b.button_pressed = par[0] == ""
		var cat: String = par[0]
		b.pressed.connect(func(): _categoria = cat; _refazer())
		_categorias[cat] = b
	var vazio := Control.new()
	vazio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	topo.add_child(vazio)
	_busca = LineEdit.new()
	_busca.placeholder_text = "Buscar (nome ou etiqueta)"
	_busca.custom_minimum_size.x = 220
	_busca.clear_button_enabled = true
	_busca.text_changed.connect(func(_t): _refazer())
	_busca.text_submitted.connect(func(_t): _busca.release_focus())
	topo.add_child(_busca)
	_lista = ItemList.new()
	_lista.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lista.icon_mode = ItemList.ICON_MODE_TOP
	_lista.max_columns = 0
	_lista.same_column_width = true
	_lista.fixed_column_width = ICONE + 18
	_lista.fixed_icon_size = Vector2i(ICONE, ICONE)
	_lista.max_text_lines = 1
	_lista.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_lista.add_theme_font_size_override("font_size", UI.FONTE_PEQUENA)
	_lista.focus_mode = Control.FOCUS_NONE
	_lista.item_clicked.connect(_ao_clicar)
	v.add_child(_lista)


func _f() -> FerramentaObjetos:
	return painel.objetos


## Mostra só no modo Objetos; refaz a lista quando a busca ou a categoria mudam.
func atualizar() -> void:
	visible = editor.modo == "objetos"
	if not visible:
		return
	if _chave == "-":
		_refazer()
	var f := _f()
	var esc := f.asset_escolhido if f else ""
	var i := _ids.find(esc)
	if i >= 0:
		_lista.select(i)
	else:
		_lista.deselect_all()


func _refazer() -> void:
	_chave = "%s|%s" % [_categoria, _busca.text]
	_lista.clear()
	_ids.clear()
	for e in Catalogo.padrao().lista(_categoria, _busca.text):
		var tex := _miniaturas.pedir(String(e.id))
		var i := _lista.add_item(String(e.nome), tex)
		_lista.set_item_tooltip(i, _dica(e))
		_ids.append(String(e.id))


func _dica(e: Dictionary) -> String:
	var t: Array = e.tamanho
	var tam := Vector3(t[0], t[1], t[2]) * float(e.escala)
	var hit := Catalogo.hitbox_tipo(e)
	var como: String = {"barra": "barra o token", "sobe": "dá para subir", "passa": "passa por cima"}.get(hit, hit)
	return "%s\n%.1f × %.1f m, %.1f m de altura\n%s · %d parte(s)" % [e.nome, tam.x, tam.z, tam.y, como, (e.partes as Array).size()]


func _ao_clicar(i: int, _p: Vector2, botao: int) -> void:
	if botao != MOUSE_BUTTON_LEFT or i < 0 or i >= _ids.size() or _f() == null:
		return
	var id := _ids[i]
	_f().escolher_asset("" if _f().asset_escolhido == id else id)
	painel.atualizar()


func _ao_ficar_pronta(id: String, tex: Texture2D) -> void:
	var i := _ids.find(id)
	if i >= 0:
		_lista.set_item_icon(i, tex)
