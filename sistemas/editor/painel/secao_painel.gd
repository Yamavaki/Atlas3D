class_name SecaoPainel
extends VBoxContainer
## Um pedaço do painel do construtor (casa, telhado, parede, peças, rede). Cada seção monta os próprios
## controles e se atualiza a partir do editor. Entrada: cliques. Saída: chama o editor e as ferramentas.
## Sem regra: as contas ficam nas ferramentas e no núcleo.

var painel: PainelEditor
var editor: EditorCena


func _init(p: PainelEditor) -> void:
	painel = p
	editor = p.editor
	add_theme_constant_override("separation", 6)


## Nome no título da seção (coluna de propriedades).
func titulo() -> String:
	return ""


## A seção serve agora (modo, ferramenta, seleção)? Fora disso a coluna a esconde inteira (nem desenha).
func serve() -> bool:
	return true


## Começa fechada (só o título)?
func fechada() -> bool:
	return false


## Cria os controles (uma vez).
func montar() -> void:
	pass


## Mostra o estado atual (chamado com painel.mudando = true: os sinais dos controles não agem).
func atualizar() -> void:
	pass


## Os controles estão sendo preenchidos pelo painel: não é o usuário mexendo.
func mudando() -> bool:
	return painel.mudando
