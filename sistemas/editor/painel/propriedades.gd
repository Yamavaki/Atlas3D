class_name Propriedades
extends PanelContainer
## Coluna da direita: as seções (SecaoPainel) do que se está fazendo, cada uma com um título que abre e
## fecha. Seção que não serve agora (SecaoPainel.serve) some inteira e não é desenhada; a coluna rola
## quando não cabe. Só arruma; cada seção monta e atualiza os próprios controles.

var painel: PainelEditor
var _coluna: VBoxContainer
var _caixas := {}  ## SecaoPainel -> o bloco dobrável dela (título + corpo)


func _init(p: PainelEditor) -> void:
	painel = p
	name = "Propriedades"
	UI.fundo_barra(self, 8)
	UI.faixa(self, "direita")
	grow_horizontal = Control.GROW_DIRECTION_BEGIN  # se algo pedir mais largura, cresce para dentro da tela
	clip_contents = true


func montar() -> void:
	var rolagem := ScrollContainer.new()
	rolagem.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(rolagem)
	_coluna = VBoxContainer.new()
	_coluna.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_coluna.add_theme_constant_override("separation", 10)
	rolagem.add_child(_coluna)


## Põe a seção na coluna, dentro de um bloco com o título dela.
func por(s: SecaoPainel) -> void:
	var d := UI.dobravel(_coluna, s.titulo(), not s.fechada())
	d.corpo.add_child(s)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.montar()
	_caixas[s] = d.caixa


## Mostra só as seções que servem agora e atualiza essas (chamado com painel.mudando = true).
func atualizar() -> void:
	var alguma := false
	for s: SecaoPainel in _caixas:
		var serve := s.serve()
		(_caixas[s] as Control).visible = serve
		if serve:
			alguma = true
			s.atualizar()
	visible = alguma
