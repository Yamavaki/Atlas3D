class_name SecaoFormas
extends SecaoPainel
## Modo Formas (espaço Modelar): criar primitivas, a lista de peças da forma (ordem, operação, esconder),
## os números da peça escolhida (tamanho, raio, lados, lugar, giro) e o material. Sem regra: pede tudo
## à FerramentaFormas, que pede ao EdicaoFormas (núcleo).

const TIPOS_NOVOS := [["Caixa", "caixa"], ["Cilindro", "cilindro"], ["Esfera", "esfera"], ["Cone", "cone"], ["Prisma", "prisma"]]
const OPS := [["Somar", "somar"], ["Subtrair", "subtrair"], ["Cruzar", "cruzar"]]
const GIZMO := [["Mover (G)", "mover"], ["Girar (R)", "girar"], ["Escalar (F)", "escalar"]]
const BARRAS := [["Auto", "auto"], ["Sobe (chão)", "sobe"], ["Barra", "barra"], ["Nada", "nada"]]
## Campos numéricos por parâmetro: [chave, rótulo, mín, máx, passo, sufixo, tipos que usam].
const CAMPOS := [
	["raio", "Raio", 0.05, 50.0, 0.05, " m", ["cilindro", "esfera", "cone", "prisma"]],
	["raio_topo", "Raio em cima (-1 = igual)", -1.0, 50.0, 0.05, " m", ["cilindro"]],
	["altura", "Altura", 0.05, 100.0, 0.05, " m", ["cilindro", "cone", "prisma"]],
	["lados", "Lados", 3, 128, 1, "", ["cilindro", "esfera", "cone", "prisma", "torno"]],
	["aneis", "Anéis", 3, 64, 1, "", ["esfera"]],
	["profundidade", "Espessura", 0.05, 50.0, 0.05, " m", ["extrusao"]],
	["angulo", "Ângulo", 1.0, 360.0, 5.0, "°", ["torno"]],
]

var _novos := {}  ## tipo -> Button
var _op_nova: OptionButton
var _gizmo := {}  ## modo -> Button
var _nome_forma: LineEdit
var _barra: OptionButton
var _aviso: Label
var _lista: ItemList
var _ids_lista: Array = []
var _caixa_peca: VBoxContainer
var _titulo_peca: Label
var _op: OptionButton
var _material: OptionButton
var _materiais: Array = []
var _tam: Array = []  ## 3 SpinBox
var _linha_tam: Control
var _campos := {}  ## chave -> {linha, spin}
var _pos: Array = []
var _giro: Array = []
var _acoes_peca: Control
var _editar_curva: Button
var _editar_caminho: Button


func titulo() -> String:
	return "Formas"


func serve() -> bool:
	return editor.modo == "formas" and _f() != null


func _f() -> FerramentaFormas:
	return painel.formas


func montar() -> void:
	UI.titulo(self, "Nova peça")
	var fn := UI.fileira(self)
	for par in TIPOS_NOVOS:
		var b := UI.botao(String(par[0]), fn, "Clique no mapa cria %s (Esc para)" % String(par[0]).to_lower())
		b.toggle_mode = true
		var tipo: String = par[1]
		b.pressed.connect(func(): if _f(): _f().escolher_tipo("" if _f().tipo_novo == tipo else tipo))
		_novos[tipo] = b
	var lo := UI.linha(self, "Junta")
	_op_nova = UI.escolha(lo, OPS, "Como a peça nova entra na forma em edição (Tab)")
	_op_nova.item_selected.connect(func(i): if _f(): _f().op_nova = OPS[i][1])
	var fg := UI.fileira(self)
	for par in GIZMO:
		var b := UI.botao(String(par[0]), fg)
		b.toggle_mode = true
		var m: String = par[1]
		b.pressed.connect(func(): if _f(): _f().modo_gizmo(m))
		_gizmo[m] = b

	UI.titulo(self, "Forma")
	var ln := UI.linha(self, "Nome")
	_nome_forma = LineEdit.new()
	_nome_forma.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nome_forma.text_submitted.connect(func(x): if _f(): _f().mudar_forma({"nome": x}); _nome_forma.release_focus())
	ln.add_child(_nome_forma)
	var lb := UI.linha(self, "No jogo")
	_barra = UI.escolha(lb, BARRAS)
	_barra.tooltip_text = "Auto: baixo vira chão, alto barra · Sobe: plataforma (anda-se em cima) · Barra · Nada"
	_barra.item_selected.connect(func(i): if _f(): _f().mudar_forma({"barra": FerramentaFormas.se(BARRAS[i][1] != "auto", BARRAS[i][1])}))
	_lista = ItemList.new()
	_lista.custom_minimum_size.y = 130
	_lista.select_mode = ItemList.SELECT_MULTI
	_lista.multi_selected.connect(func(_i, _s): _escolheu_na_lista())
	add_child(_lista)
	var fl := UI.fileira(self)
	UI.botao("▲", fl, "Sobe a peça (age antes)").pressed.connect(func(): _mover(-1))
	UI.botao("▼", fl, "Desce a peça (age depois)").pressed.connect(func(): _mover(1))
	UI.botao("Agrupar", fl, "Junta as peças escolhidas (Ctrl+G); o grupo assa à parte").pressed.connect(func(): if _f(): _f().agrupar())
	UI.botao("Desagrupar", fl).pressed.connect(_desagrupar)
	var fa := UI.fileira(self)
	UI.botao("Peças (Tab)", fa, "Entra nas peças da forma (ou volta à forma inteira)").pressed.connect(func(): if _f(): _f().trocar_edicao())
	UI.botao("Duplicar", fa, "Ctrl+D").pressed.connect(func(): if _f(): _f().duplicar())
	UI.botao("Apagar", fa, "Delete (Ctrl+Z desfaz)").pressed.connect(func(): if _f(): _f().apagar())
	var fs := UI.fileira(self)
	UI.botao("Salvar como asset", fs, "Guarda a forma no catálogo (Decorar), para pôr como móvel").pressed.connect(_salvar_asset)
	_aviso = Label.new()
	_aviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_aviso)

	_caixa_peca = VBoxContainer.new()
	add_child(_caixa_peca)
	_titulo_peca = UI.titulo(_caixa_peca, "Peça")
	var lop := UI.linha(_caixa_peca, "Operação")
	_op = UI.escolha(lop, OPS)
	_op.item_selected.connect(func(i): _mudar({"op": FerramentaFormas.se(OPS[i][1] != "somar", OPS[i][1])}))
	var lm := UI.linha(_caixa_peca, "Material")
	_material = OptionButton.new()
	_material.focus_mode = Control.FOCUS_NONE
	_material.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_material.item_selected.connect(func(i): _mudar({"material": FerramentaFormas.se(_materiais[i] != AssarFormas.MATERIAL_PADRAO, _materiais[i])}))
	lm.add_child(_material)
	_linha_tam = UI.linha(_caixa_peca, "Tamanho")
	for k in 3:
		var s := UI.numero(_linha_tam, 0.05, 100.0, 0.05, 1.0, "", 56)
		s.value_changed.connect(func(_v): _mudar({"tam": [_tam[0].value, _tam[1].value, _tam[2].value]}, "tam"))
		_tam.append(s)
	for c in CAMPOS:
		var l := UI.linha(_caixa_peca, String(c[1]))
		var s := UI.numero(l, float(c[2]), float(c[3]), float(c[4]), 1.0, String(c[5]))
		var chave: String = c[0]
		var inteiro := float(c[4]) >= 1.0 and chave in ["lados", "aneis"]
		s.value_changed.connect(func(v): _mudar({chave: int(v) if inteiro else v}, chave))
		_campos[chave] = {"linha": l, "spin": s, "tipos": c[6]}
	var lp := UI.linha(_caixa_peca, "Lugar")
	for k in 3:
		var s := UI.numero(lp, -1000.0, 1000.0, 0.05, 0.0, "", 56)
		s.value_changed.connect(func(_v): _mudar({"pos": [_pos[0].value, _pos[1].value, _pos[2].value]}, "pos"))
		_pos.append(s)
	var lg := UI.linha(_caixa_peca, "Giro")
	for k in 3:
		var s := UI.numero(lg, -360.0, 360.0, 5.0, 0.0, "°", 56)
		s.value_changed.connect(func(_v): _mudar({"giro": [_giro[0].value, _giro[1].value, _giro[2].value]}, "giro"))
		_giro.append(s)
	_acoes_peca = UI.fileira(_caixa_peca)
	UI.botao("Esconder (H)", _acoes_peca, "Esconde a peça (continua na lista)").pressed.connect(
		func(): if _f() and not _f().peca().is_empty(): _mudar({"oculto": FerramentaFormas.se(not _f().peca().get("oculto", false), true)}))
	UI.botao("Escala 1×", _acoes_peca, "Tira a escala do gizmo").pressed.connect(func(): _mudar({"escala": null}))
	_editar_curva = UI.botao("Editar curva", _acoes_peca, "Mexe nos pontos do perfil no modo Vetor")
	_editar_curva.pressed.connect(func(): _editar("perfil"))
	_editar_caminho = UI.botao("Editar caminho", _acoes_peca, "Mexe nos pontos do caminho no modo Vetor")
	_editar_caminho.pressed.connect(func(): _editar("caminho"))


func atualizar() -> void:
	var f := _f()
	if f == null or not serve():
		return
	for t in _novos:
		(_novos[t] as Button).set_pressed_no_signal(f.tipo_novo == t)
	for m in _gizmo:
		(_gizmo[m] as Button).set_pressed_no_signal(f.gizmo.modo == m)
	UI.escolher(_op_nova, OPS, f.op_nova)
	var forma := f.forma()
	_nome_forma.editable = not forma.is_empty()
	if not _nome_forma.has_focus():
		_nome_forma.text = String(forma.get("nome", "")) if not forma.is_empty() else "(clique numa forma)"
	_barra.disabled = forma.is_empty()
	UI.escolher(_barra, BARRAS, OcupacaoFormas.modo(forma))
	_lista.clear()
	_ids_lista = []
	for pc in forma.get("pecas", []):
		var p: Dictionary = pc
		var id := String(p.get("id", ""))
		var tp := String(p.get("tipo", "caixa"))
		var sinal: String = {"somar": "+", "subtrair": "−", "cruzar": "∩"}[Formas.op(p)]
		var texto := "%s %s" % [sinal, tp.capitalize()]
		if tp == "grupo":
			texto += " (%d)" % Formas.contar(p.get("pecas", []))
		if p.get("oculto", false):
			texto += " · escondida"
		_lista.add_item(texto)
		_ids_lista.append(id)
		if id in f.pecas_sel:
			_lista.select(_lista.item_count - 1, false)
	var esc := f.peca() if f.editando_pecas else {}
	_caixa_peca.visible = not esc.is_empty()
	if esc.is_empty():
		return
	_atualizar_peca(esc)


func _atualizar_peca(p: Dictionary) -> void:
	var tipo := String(p.get("tipo", "caixa"))
	_editar_curva.visible = tipo in ["extrusao", "torno", "varredura"]
	_editar_caminho.visible = tipo == "varredura"
	_titulo_peca.text = "Peça: %s" % tipo.capitalize()
	UI.escolher(_op, OPS, Formas.op(p))
	_encher_materiais(String(p.get("material", AssarFormas.MATERIAL_PADRAO)))
	_linha_tam.visible = tipo == "caixa"
	if tipo == "caixa":
		var t := Formas._v3(Formas.param(p, "tam"), Vector3.ONE)
		for k in 3:
			_por_valor(_tam[k], t[k])
	for chave in _campos:
		var c: Dictionary = _campos[chave]
		(c.linha as Control).visible = tipo in c.tipos
		if tipo in c.tipos:
			_por_valor(c.spin, float(Formas.param(p, chave)))
	var pos := Formas._v3(p.get("pos"), Vector3.ZERO)
	var giro := Formas._v3(p.get("giro"), Vector3.ZERO)
	for k in 3:
		_por_valor(_pos[k], pos[k])
		_por_valor(_giro[k], giro[k])


## Leva a peça para o modo Vetor (pontos do perfil ou do caminho).
func _editar(campo: String) -> void:
	var f := _f()
	if f == null or f.peca().is_empty() or painel.vetor == null:
		return
	var fid := f.forma_id
	var pid := String(f.peca().id)
	editor.trocar_modo("vetor")
	painel.vetor.editar_peca(fid, pid, campo)


func _por_valor(s: SpinBox, v: float) -> void:
	if not s.get_line_edit().has_focus():
		s.set_value_no_signal(v)


func _encher_materiais(atual: String) -> void:
	var nomes: Array = ConstrutorMapa._defs_materiais(editor.dados.get("materiais", {})).keys()
	nomes.sort()
	if nomes != _materiais:
		_materiais = nomes
		_material.clear()
		for n in nomes:
			_material.add_item(String(n))
	_material.select(maxi(0, _materiais.find(atual)))


func _mudar(campos: Dictionary, junta := "") -> void:
	if mudando() or _f() == null:
		return
	_f().mudar_peca(campos, "painel_forma_" + junta if junta != "" else "")


func _escolheu_na_lista() -> void:
	if mudando() or _f() == null:
		return
	var ids: Array = []
	for i in _lista.get_selected_items():
		ids.append(_ids_lista[i])
	_f().escolher_pecas(ids)


func _mover(passo: int) -> void:
	var f := _f()
	if f == null or f.pecas_sel.is_empty():
		return
	var i := _ids_lista.find(f.pecas_sel[0])
	if i < 0:
		return
	editor.aplicar(EdicaoFormas.mover_peca(editor.dados, f.forma_id, String(f.pecas_sel[0]), clampi(i + passo, 0, _ids_lista.size() - 1)))


func _salvar_asset() -> void:
	if _f() == null:
		return
	var r := _f().salvar_como_asset()
	if r.has("erro"):
		_aviso.text = String(r.erro)
	else:
		_aviso.text = "Asset \"%s\" no catálogo (%d triângulos)" % [r.id, int(r.tris)]


func _desagrupar() -> void:
	var f := _f()
	if f == null or f.peca().get("tipo", "") != "grupo":
		return
	var r := EdicaoFormas.desagrupar(editor.dados, f.forma_id, String(f.pecas_sel[0]))
	if editor.aplicar(r):
		f.escolher_pecas(r.novos)
