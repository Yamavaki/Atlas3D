class_name EditorCena
extends Node
## Modo de construção: liga a receita, o histórico, o construtor e o arquivo.
## Entrada: lotes de operações (das ferramentas e do painel). Saída: receita mudada, mapa refeito, arquivo gravado.
## Não sabe desenhar parede nem calcular cômodo: isso é de EdicaoParedes. Aqui só se aplica, desfaz e grava.

signal mudou  ## a receita mudou (o painel e a grade se atualizam)
signal gravado(caminho: String)

@export var construtor: ConstrutorMapa
## Arquivo da cena editada. Rodando pelo editor do Godot grava em res://; no jogo exportado, em user://.
@export_file("*.json") var arquivo := "res://mapas/editor_paredes.json"

var historico: Historico
var andar: Array = []  ## caminho do andar em que se desenha
var sujo := false  ## há mudança ainda não gravada
var caminho_atual := ""


func _ready() -> void:
	abrir.call_deferred()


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
	historico = Historico.new(d)
	historico.mudou.connect(_ao_mudar)
	andar = EdicaoParedes.andar_ativo(d)
	if construtor:
		construtor.montar(d)
	sujo = false
	mudou.emit()


## Cena vazia com os materiais da sala de teste (as texturas aparecem se estiverem no PC).
static func receita_nova() -> Dictionary:
	var d := Receita.nova("Construção nova", 1.5)
	var sala := Receita.ler("res://mapas/sala_teste.json")
	if sala.erros.is_empty():
		d.materiais = sala.dados.get("materiais", {}).duplicate(true)
	return d


## Aplica o resultado de uma edição ({ops, nome, andar}). Devolve true se algo mudou.
func aplicar(r: Dictionary) -> bool:
	if historico == null or r.is_empty() or r.get("ops", []).is_empty():
		return false
	var lote := historico.exec(r.ops, String(r.get("nome", "")), String(r.get("junta", "")))
	if lote.is_empty():
		return false
	if not r.get("andar", []).is_empty():
		andar = r.andar
	return true


func desfazer() -> void:
	if historico:
		historico.desfazer()


func refazer() -> void:
	if historico:
		historico.refazer()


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


func _ao_mudar(lote: Dictionary, sentido: int) -> void:
	if construtor:
		construtor.atualizar(lote, sentido)
	if andar.is_empty() or Receita.resolver(dados, andar) == null:
		andar = EdicaoParedes.andar_ativo(dados)
	sujo = true
	mudou.emit()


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
			gravar()
		KEY_O:
			abrir()
		_:
			return
	get_viewport().set_input_as_handled()
