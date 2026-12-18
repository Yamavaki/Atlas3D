class_name SecaoGrupos
extends SecaoPainel
## Modo Grupos (F3): a árvore de grupos e peças soltas (como as camadas do Photoshop), o grupo escolhido
## (nome, visível, travar), arrastar na árvore para mudar de grupo e as ações (agrupar, desagrupar, duplicar, girar, apagar). Só aparece nesse modo.
## Sem regra: pede tudo à FerramentaGrupos, que pede ao Grupos (nucleo/estruturas).

const ALTURA_LISTA := 420

var _arvore: Tree
var _nome: LineEdit
var _travar: CheckBox
var _visivel: CheckBox
var _linha_grupo: HBoxContainer
var _linha_marcas: Control
var _chave := "-"  ## o que a árvore mostra (refaz só quando muda)
var _ferr: FerramentaGrupos


func titulo() -> String:
	return "Grupos"


func serve() -> bool:
	return editor.modo == "grupos"


func montar() -> void:
	var la := UI.fileira(self)
	UI.botao("Agrupar", la, "Junta o que está escolhido num grupo novo (Ctrl+G)").pressed.connect(func(): if _f(): _f().agrupar())
	UI.botao("Desagrupar", la, "Desfaz o grupo; as peças ficam onde estão (Ctrl+Shift+G)").pressed.connect(func(): if _f(): _f().desagrupar())
	UI.botao("Duplicar", la, "Cópia ao lado, com os grupos de dentro (Ctrl+D)").pressed.connect(func(): if _f(): _f().duplicar())
	var lb := UI.fileira(self)
	UI.botao("⟲ 15°", lb, "Gira em volta do meio ([; Shift+[ = 90°)").pressed.connect(func(): if _f(): _f().mover(Vector3.ZERO, -FerramentaGrupos.GIRO))
	UI.botao("⟳ 15°", lb, "Gira em volta do meio (]; Shift+] = 90°)").pressed.connect(func(): if _f(): _f().mover(Vector3.ZERO, FerramentaGrupos.GIRO))
	UI.botao("Apagar", lb, "Apaga o grupo com tudo dentro (Delete; Ctrl+Z desfaz)").pressed.connect(func(): if _f(): _f().apagar())

	_arvore = Tree.new()
	_arvore.hide_root = true
	_arvore.select_mode = Tree.SELECT_MULTI
	_arvore.custom_minimum_size = Vector2(0, ALTURA_LISTA)
	_arvore.focus_mode = Control.FOCUS_CLICK
	_arvore.multi_selected.connect(func(_it, _c, _s): _ao_escolher_na_lista.call_deferred())
	_arvore.tooltip_text = "Arraste um item para dentro de um grupo (ou para o vazio, para soltar)"
	_arvore.set_drag_forwarding(_arrastar_de, _pode_soltar, _soltar)
	add_child(_arvore)

	_linha_grupo = UI.linha(self, "Grupo")
	_nome = LineEdit.new()
	_nome.custom_minimum_size.x = 160
	_nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nome.placeholder_text = "nome"
	_nome.tooltip_text = "Nome do grupo (Enter grava)"
	_nome.text_submitted.connect(func(t): _mudar({"nome": t.strip_edges()}); _nome.release_focus())
	_linha_grupo.add_child(_nome)
	_linha_marcas = UI.fileira(self)
	_visivel = UI.marca(_linha_marcas, "Visível", "Desligado: o grupo some do mapa e não barra nada no jogo (como uma camada desligada)")
	_visivel.toggled.connect(_ao_ligar)
	_travar = UI.marca(_linha_marcas, "Travar", "Grupo travado não se escolhe pelo mapa nem se mexe (só pela lista)")
	_travar.toggled.connect(func(x): _mudar({"travado": x}))


func atualizar() -> void:
	if not serve() or _f() == null:
		return
	var chave := str(Grupos.lista(editor.dados).hash(), "/", _pecas_soltas().hash(), "/", _f().selecao.hash())
	if chave != _chave:
		_chave = chave
		_montar_arvore()
	var g := _grupo_escolhido()
	_linha_grupo.visible = not g.is_empty()
	_linha_marcas.visible = not g.is_empty()
	if not g.is_empty():
		if not _nome.has_focus():
			_nome.text = String(g.get("nome", ""))
		_travar.set_pressed_no_signal(bool(g.get("travado", false)))
		_visivel.set_pressed_no_signal(g.get("visivel", true) != false)


# ------------------------------------------------------------------ lista
func _montar_arvore() -> void:
	_arvore.clear()
	var raiz := _arvore.create_item()
	for g in Grupos.lista(editor.dados):
		if String(g.get("pai", "")) == "" or Grupos.de(editor.dados, String(g.pai)).is_empty():
			_item(raiz, String(g.id), {})
	for id in _pecas_soltas():
		_item(raiz, id, {})


func _item(pai: TreeItem, id: String, visto: Dictionary) -> void:
	if visto.has(id):
		return
	visto[id] = true
	var it := _arvore.create_item(pai)
	it.set_metadata(0, id)
	var g := Grupos.de(editor.dados, id)
	if g.is_empty():
		it.set_text(0, _rotulo_peca(id))
	else:
		var marcas := ("🔒 " if bool(g.get("travado", false)) else "") + ("(oculto) " if g.get("visivel", true) == false else "")
		it.set_text(0, marcas + String(g.get("nome", id)))
		it.collapsed = not _tem_escolhido_dentro(id)
		for m in g.get("membros", []):
			if Grupos.lista_da_peca(editor.dados, String(m)) != "":
				_item(it, String(m), visto)
	if id in _f().selecao:
		it.select(0)


func _rotulo_peca(id: String) -> String:
	var onde := Grupos.lista_da_peca(editor.dados, id)
	var item = Receita.resolver(editor.dados, [onde, id])
	var nome := String(item.get("nome", "")) if typeof(item) == TYPE_DICTIONARY else ""
	var tipo: String = {"construcoes": "casa", "objetos": "objeto", "luzes": "luz"}.get(onde, "")
	return "%s (%s)" % [nome if nome != "" else id, tipo]


## Peças da raiz que não estão em grupo nenhum.
func _pecas_soltas() -> Array:
	var saida: Array = []
	for lista in Grupos.LISTAS:
		for it in editor.dados.get(lista, []):
			var id := String(it.get("id", ""))
			if id != "" and Grupos.pai_de(editor.dados, id) == "":
				saida.append(id)
	return saida


func _tem_escolhido_dentro(gid: String) -> bool:
	for id in _f().selecao:
		if String(id) != gid and Grupos.dentro_de(editor.dados, String(id), gid):
			return true
	return false


func _ao_escolher_na_lista() -> void:
	if mudando() or _f() == null:
		return
	var ids: Array = []
	var it := _arvore.get_next_selected(null)
	while it:
		ids.append(String(it.get_metadata(0)))
		it = _arvore.get_next_selected(it)
	_f().escolher(ids)


# ------------------------------------------------------------------ arrastar na árvore
func _arrastar_de(pos: Vector2) -> Variant:
	var it := _arvore.get_item_at_position(pos)
	if it == null:
		return null
	var l := Label.new()
	l.text = it.get_text(0)
	_arvore.set_drag_preview(l)
	_arvore.drop_mode_flags = Tree.DROP_MODE_ON_ITEM | Tree.DROP_MODE_INBETWEEN
	return {"membro": String(it.get_metadata(0))}


func _pode_soltar(_pos: Vector2, dado: Variant) -> bool:
	return typeof(dado) == TYPE_DICTIONARY and dado.has("membro")


## Soltar em cima de um grupo: entra nele. Entre itens: vai para o grupo daquele lugar. No vazio: solto.
func _soltar(pos: Vector2, dado: Variant) -> void:
	var destino := destino_em(pos)
	_arvore.drop_mode_flags = Tree.DROP_MODE_DISABLED
	editor.aplicar(Grupos.por_em(editor.dados, String(dado.membro), destino))


## O grupo onde fica o que for solto em pos (na árvore): "" = solto na raiz.
func destino_em(pos: Vector2) -> String:
	var it := _arvore.get_item_at_position(pos)
	if it == null:
		return ""
	var alvo := String(it.get_metadata(0))
	if _arvore.get_drop_section_at_position(pos) == 0 and not Grupos.de(editor.dados, alvo).is_empty():
		return alvo
	return Grupos.pai_de(editor.dados, alvo)


# ------------------------------------------------------------------ grupo escolhido
func _grupo_escolhido() -> Dictionary:
	if _f().selecao.size() != 1:
		return {}
	return Grupos.de(editor.dados, String(_f().selecao[0]))


## Ligado tira o campo (receita limpa); desligado grava "visivel": false.
func _ao_ligar(ligado: bool) -> void:
	var v: Variant = null
	if not ligado:
		v = false
	_mudar({"visivel": v})


func _mudar(campos: Dictionary) -> void:
	if mudando() or _f() == null:
		return
	var g := _grupo_escolhido()
	if not g.is_empty():
		editor.aplicar(Grupos.mudar(editor.dados, String(g.id), campos))


## A ferramenta do modo (achada nas ferramentas do editor na primeira vez).
func _f() -> FerramentaGrupos:
	if _ferr == null:
		for f in editor.ferramentas:
			if f is FerramentaGrupos:
				_ferr = f
				_ferr.selecao_mudou.connect(painel.atualizar)
	return _ferr
