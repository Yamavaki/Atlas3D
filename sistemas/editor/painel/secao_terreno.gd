class_name SecaoTerreno
extends SecaoPainel
## Espaço Terreno: pincel (tamanho, força), camadas de pintura (como as do Photoshop: ordem, visível,
## material, cor e segunda cor), água e gerador de relevo. Os pincéis (Subir, Pintar, Lago...) ficam na
## barra de ferramentas. Sem regra: chama a FerramentaTerreno e o EditorCena (EdicaoTerreno faz as contas).

const TIPOS_GERAR := [["Plano", "plano"], ["Acidentado", "acidentado"]]

var ferramenta: FerramentaTerreno
var _raio: SpinBox
var _forca: SpinBox
var _lista: VBoxContainer
var _chave_lista := "-"
var _nova: Button
var _prof: SpinBox
var _larg: SpinBox
var _gerar_tipo: OptionButton
var _tam: SpinBox
var _amp: SpinBox
var _esc: SpinBox
var _semente: SpinBox


func titulo() -> String:
	return "Terreno"


func serve() -> bool:
	return editor.modo == "terreno"


func montar() -> void:
	ferramenta = painel.ferr_terreno
	var lp := UI.linha(self, "Pincel")
	_raio = UI.numero(lp, 0.5, 40.0, 0.5, 4.0, " m", 90)
	_raio.tooltip_text = "Tamanho do pincel (raio). [ e ] também mudam"
	_raio.value_changed.connect(func(x): if not mudando(): ferramenta.raio = x)
	_forca = UI.numero(lp, 5.0, 100.0, 5.0, 40.0, " %", 90)
	_forca.tooltip_text = "Força de cada toque do pincel"
	_forca.value_changed.connect(func(x): if not mudando(): ferramenta.forca = x / 100.0)

	# camadas: a de cima primeiro (como no Photoshop); a última da lista é o fundo
	UI.titulo(self, "Camadas (a de cima cobre as de baixo)")
	_lista = VBoxContainer.new()
	_lista.add_theme_constant_override("separation", 6)
	add_child(_lista)
	_nova = UI.botao("+ Camada", UI.fileira(self))
	_nova.tooltip_text = "Camada nova em cima de todas (até %d)" % Terreno.MAX_CAMADAS
	_nova.pressed.connect(func(): editor.aplicar(EdicaoTerreno.nova_camada(editor.dados, "Camada", "terra")))

	# água
	var la := UI.linha(self, "Água")
	_prof = UI.numero(la, 0.3, 10.0, 0.1, 1.5, " m", 90)
	_prof.tooltip_text = "Profundidade do lago novo"
	_prof.value_changed.connect(func(x): if not mudando(): ferramenta.profundidade_lago = x)
	_larg = UI.numero(la, 1.0, 40.0, 0.5, 4.0, " m", 90)
	_larg.tooltip_text = "Largura do rio novo"
	_larg.value_changed.connect(func(x): if not mudando(): ferramenta.largura_rio = x)

	# gerador
	UI.titulo(self, "Gerar relevo")
	var lg := UI.linha(self, "Tipo")
	_gerar_tipo = UI.escolha(lg, TIPOS_GERAR)
	_gerar_tipo.select(1)
	_tam = UI.numero(lg, 16.0, 1024.0, 16.0, 128.0, " m", 90)
	_tam.tooltip_text = "Lado do mapa (quadrado a partir do 0, 0)"
	var lg2 := UI.linha(self, "Morros")
	_amp = UI.numero(lg2, 0.5, 60.0, 0.5, 6.0, " m", 90)
	_amp.tooltip_text = "Altura dos morros"
	_esc = UI.numero(lg2, 8.0, 400.0, 4.0, 45.0, " m", 90)
	_esc.tooltip_text = "Largura dos morros"
	var lg3 := UI.linha(self, "Semente")
	_semente = UI.numero(lg3, 0.0, 99999.0, 1.0, 1.0, "", 90)
	_semente.tooltip_text = "Semente (outro número, outro relevo)"
	var gb := UI.botao("Gerar", lg3)
	gb.tooltip_text = "Troca o relevo da área (a pintura fica; Ctrl+Z desfaz)"
	gb.pressed.connect(_gerar)


func _gerar() -> void:
	var lado := _tam.value
	ferramenta.gerar(TIPOS_GERAR[_gerar_tipo.selected][1], Rect2(0, 0, lado, lado),
		{"semente": int(_semente.value), "amplitude_m": _amp.value, "escala_m": _esc.value})


func atualizar() -> void:
	if ferramenta == null or not serve():
		return
	_raio.set_value_no_signal(ferramenta.raio)
	_forca.set_value_no_signal(ferramenta.forca * 100.0)
	var t := ferramenta.terreno()
	var chave := str([t.camadas, ferramenta.camada])
	if chave != _chave_lista:
		_chave_lista = chave
		_encher_camadas(t)
	_nova.disabled = t.camadas.size() >= Terreno.MAX_CAMADAS


## Duas linhas por camada, a de cima primeiro: [pintar, visível, nome, cor, cor 2] e [material, ↺, ▲, ▼, ✕].
func _encher_camadas(t: Terreno) -> void:
	for f in _lista.get_children():
		_lista.remove_child(f)
		f.queue_free()
	var pincel := ferramenta._camada_do_pincel()
	var grupo := ButtonGroup.new()
	for k in range(t.camadas.size() - 1, -1, -1):
		var cm: Dictionary = t.camadas[k]
		var id := String(cm.get("id", ""))
		var fundo := k == 0
		var bloco := VBoxContainer.new()
		bloco.add_theme_constant_override("separation", 2)
		_lista.add_child(bloco)
		var h := HBoxContainer.new()
		bloco.add_child(h)
		var usar := CheckBox.new()
		usar.button_group = grupo
		usar.focus_mode = Control.FOCUS_NONE
		usar.disabled = fundo
		usar.tooltip_text = "O fundo cobre tudo embaixo (não se pinta)" if fundo else "Pintar com esta camada"
		usar.set_pressed_no_signal(id == pincel)
		usar.pressed.connect(_usar_camada.bind(id))
		h.add_child(usar)
		var ver := CheckBox.new()
		ver.focus_mode = Control.FOCUS_NONE
		ver.tooltip_text = "Visível (desmarcada: a camada some, a pintura fica guardada)"
		ver.set_pressed_no_signal(bool(cm.get("visivel", true)))
		ver.toggled.connect(_ver_camada.bind(id))
		h.add_child(ver)
		var nome := LineEdit.new()
		nome.text = String(cm.get("nome", id))
		nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nome.text_submitted.connect(func(x): _mudar(id, {"nome": x}); nome.release_focus())
		h.add_child(nome)
		var cores := MalhaTerreno.cores_da_camada(cm)
		var c1 := ColorPickerButton.new()
		c1.custom_minimum_size = Vector2(26, 22)
		c1.color = cores[0]
		c1.edit_alpha = false
		c1.tooltip_text = "Cor da camada"
		c1.popup_closed.connect(func(): _mudar(id, {"cor": "#" + c1.color.to_html(false)}))
		h.add_child(c1)
		var c2 := ColorPickerButton.new()
		c2.custom_minimum_size = Vector2(26, 22)
		c2.color = cores[1]
		c2.edit_alpha = false
		c2.tooltip_text = "Segunda cor (manchas da textura)"
		c2.popup_closed.connect(func(): _mudar(id, {"cor2": "#" + c2.color.to_html(false)}))
		h.add_child(c2)
		var h2 := HBoxContainer.new()
		bloco.add_child(h2)
		var recuo := Control.new()
		recuo.custom_minimum_size.x = 48
		h2.add_child(recuo)
		var mat := OptionButton.new()
		mat.focus_mode = Control.FOCUS_NONE
		mat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for par in FerramentaTerreno.MATERIAIS:
			mat.add_item(par[0])
		mat.select(maxi(0, FerramentaTerreno.MATERIAIS.map(func(x): return x[1]).find(String(cm.get("material", "grama")))))
		mat.item_selected.connect(func(i): _mudar(id, {"material": FerramentaTerreno.MATERIAIS[i][1]}))
		h2.add_child(mat)
		UI.botao("↺", h2, "Volta às cores e à textura do material").pressed.connect(
			func(): _mudar(id, {"cor": null, "cor2": null, "textura": null, "metros": null, "giro": null}))
		var sobe := UI.botao("▲", h2, "Sobe a camada")
		sobe.disabled = fundo or k == t.camadas.size() - 1
		sobe.pressed.connect(func(): editor.aplicar(EdicaoTerreno.mover_camada(editor.dados, id, 1)))
		var desce := UI.botao("▼", h2, "Desce a camada")
		desce.disabled = fundo or k == 1
		desce.pressed.connect(func(): editor.aplicar(EdicaoTerreno.mover_camada(editor.dados, id, -1)))
		var apaga := UI.botao("✕", h2, "Apaga a camada e a pintura dela (Ctrl+Z desfaz)")
		apaga.disabled = fundo
		apaga.pressed.connect(func(): editor.aplicar(EdicaoTerreno.apagar_camada(editor.dados, id)))
		_linha_textura(bloco, cm, id)


## Terceira linha da camada: textura (com miniatura), tamanho da textura (m) e giro.
func _linha_textura(bloco: Node, cm: Dictionary, id: String) -> void:
	var h3 := HBoxContainer.new()
	bloco.add_child(h3)
	var recuo := Control.new()
	recuo.custom_minimum_size.x = 48
	h3.add_child(recuo)
	var tex := OptionButton.new()
	tex.focus_mode = Control.FOCUS_NONE
	tex.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tex.fit_to_longest_item = false
	tex.tooltip_text = "Textura da camada (a cor da camada tinge a textura)"
	var bases: Array = [""]
	tex.add_item("Sem textura")
	for t in BibliotecaTexturas.lista():
		bases.append(t.base)
		tex.add_icon_item(BibliotecaTexturas.miniatura(t.base), String(t.nome))
	var atual := TexturasTerreno.base_da_camada(cm)
	if not atual in bases:
		bases.append(atual)
		tex.add_item(atual.get_file())
	tex.select(bases.find(atual))
	tex.item_selected.connect(func(i): _mudar(id, {"textura": bases[i]}))
	h3.add_child(tex)
	var tam := UI.numero(h3, 0.25, 64.0, 0.25, TexturasTerreno.metros(cm), " m", 64)
	tam.tooltip_text = "Tamanho da textura no chão (metros por repetição)"
	tam.value_changed.connect(func(v): _mudar(id, {"metros": v}))
	var gi := UI.numero(h3, -180.0, 180.0, 15.0, TexturasTerreno.giro(cm), "°", 58)
	gi.tooltip_text = "Giro da textura"
	gi.value_changed.connect(func(v): _mudar(id, {"giro": v}))
	tam.editable = atual != ""
	gi.editable = atual != ""


## Mostra ou esconde a camada (visível = tira o campo; escondida = visivel false).
func _ver_camada(x: bool, id: String) -> void:
	var campos := {"visivel": false}
	if x:
		campos.visivel = null
	_mudar(id, campos)


## Pintar com a camada id (troca para o pincel de pintar, se estava em outro).
func _usar_camada(id: String) -> void:
	ferramenta.camada = id
	if ferramenta.ferramenta not in ["pintar", "apagar"]:
		ferramenta.ferramenta = "pintar"
	editor.ferramenta_mudou.emit()


func _mudar(id: String, campos: Dictionary) -> void:
	if mudando():
		return
	editor.aplicar(EdicaoTerreno.mudar_camada(editor.dados, id, campos))
