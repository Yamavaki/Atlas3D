class_name NavegadorAssets
extends PanelContainer
## Faixa de baixo do espaço Decorar: os assets do Catalogo com miniatura, busca e categorias (como o
## navegador de conteúdo de um motor de jogo). Clique escolhe o asset para colocar (FerramentaObjetos); no
## modo Espalhar, clique põe ou tira o asset do pincel (FerramentaEspalhar), vários de uma vez.
## Passar o mouse mostra nome, tamanho e como barra o token. "Importar…" traz modelos .glb/.gltf de qualquer
## pasta (ImportarAsset); clique direito num importado oferece tirar do catálogo. Só mostra e pede; sem regra.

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
var _aviso: Label
var _menu: PopupMenu
var _menu_id := ""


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
	UI.botao("Importar…", topo, "Traz modelos .glb ou .gltf de qualquer pasta para o catálogo (ficam neste computador)").pressed.connect(_abrir_importar)
	_aviso = Label.new()
	_aviso.add_theme_font_size_override("font_size", UI.FONTE_PEQUENA)
	_aviso.custom_minimum_size.x = 0
	_aviso.max_lines_visible = 1
	_aviso.mouse_filter = Control.MOUSE_FILTER_PASS
	topo.add_child(_aviso)
	_menu = PopupMenu.new()
	_menu.add_item("Tirar do catálogo (importado)", 0)
	_menu.id_pressed.connect(func(_i): _apagar_importado())
	add_child(_menu)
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


## Mostra só nos modos Objetos e Espalhar; refaz a lista quando a busca ou a categoria mudam.
func atualizar() -> void:
	visible = editor.modo in ["objetos", "espalhar"]
	if not visible:
		return
	if _chave == "-":
		_refazer()
	_lista.select_mode = ItemList.SELECT_MULTI if editor.modo == "espalhar" else ItemList.SELECT_SINGLE
	_lista.deselect_all()
	for id in _escolhidos():
		var i := _ids.find(id)
		if i >= 0:
			_lista.select(i, false)


## Os assets marcados: o que se coloca (Objetos) ou os do pincel (Espalhar).
func _escolhidos() -> Array:
	if editor.modo == "espalhar":
		return painel.espalhar.assets.map(func(a): return String(a.id)) if painel.espalhar else []
	var f := _f()
	return [f.asset_escolhido] if f and f.asset_escolhido != "" else []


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
	if i < 0 or i >= _ids.size():
		return
	if botao == MOUSE_BUTTON_RIGHT and "importado" in Catalogo.padrao().de(_ids[i]).tags:
		_menu_id = _ids[i]
		_menu.position = Vector2i(get_viewport().get_mouse_position())
		_menu.popup()
		return
	if botao != MOUSE_BUTTON_LEFT:
		return
	var id := _ids[i]
	if editor.modo == "espalhar":
		if painel.espalhar:
			painel.espalhar.alternar_asset(id)
		painel.atualizar()
		return
	if _f() == null:
		return
	_f().escolher_asset("" if _f().asset_escolhido == id else id)
	painel.atualizar()


func _ao_ficar_pronta(id: String, tex: Texture2D) -> void:
	var i := _ids.find(id)
	if i >= 0:
		_lista.set_item_icon(i, tex)


# ------------------------------------------------------------------ importar
func _abrir_importar() -> void:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.filters = PackedStringArray(["*.glb, *.gltf ; Modelos 3D"])
	fd.title = "Importar modelos"
	fd.size = Vector2i(760, 480)
	fd.theme = UI.tema()
	fd.files_selected.connect(func(lista): importar(Array(lista)); fd.queue_free())
	fd.canceled.connect(fd.queue_free)
	add_child(fd)
	fd.popup_centered()


## Importa os arquivos para a categoria aberta (Todos = Diversos) e escolhe o último para colocar.
func importar(arquivos: Array) -> Array:
	var feitos: Array = []
	var avisos: Array = []
	for a in arquivos:
		var r := ImportarAsset.importar(String(a), {"categoria": _categoria if _categoria != "" else "diversos"})
		if r.has("erro"):
			avisos.append(String(r.erro))
		else:
			feitos.append(String(r.id))
			avisos.append_array(r.avisos)
	_miniaturas_novas(feitos)
	_chave = "-"
	_aviso.text = ("%d importado(s)" % feitos.size()) + (" · %s" % avisos[0] if not avisos.is_empty() else "")
	_aviso.tooltip_text = "\n".join(avisos)
	if not feitos.is_empty() and _f() and editor.modo == "objetos":
		_f().escolher_asset(String(feitos[-1]))
	painel.atualizar()
	return feitos


func _miniaturas_novas(ids: Array) -> void:
	for id in ids:
		_miniaturas.esquecer(String(id))


func _apagar_importado() -> void:
	if _menu_id != "" and ImportarAsset.apagar(_menu_id):
		_aviso.text = "Tirado do catálogo: %s" % _menu_id
		_chave = "-"
		painel.atualizar()
	_menu_id = ""
