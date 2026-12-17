class_name TesteBase
extends RefCounted
## Base dos testes: cada método que começa com "teste_" é um caso. Falhas são anotadas, não param o resto.

var arvore: SceneTree
var falhas: Array[String] = []
var conferencias := 0
var _caso := ""


func verdade(cond: bool, msg := "") -> void:
	conferencias += 1
	if not cond:
		falhas.append("%s: %s" % [_caso, msg if msg != "" else "esperava verdadeiro"])


func igual(obtido: Variant, esperado: Variant, msg := "") -> void:
	conferencias += 1
	if typeof(obtido) != typeof(esperado) and not (typeof(obtido) in [TYPE_INT, TYPE_FLOAT] and typeof(esperado) in [TYPE_INT, TYPE_FLOAT]):
		falhas.append("%s: %s (tipos diferentes: %s, esperado %s)" % [_caso, msg, var_to_str(obtido), var_to_str(esperado)])
	elif obtido != esperado:
		falhas.append("%s: %s (obtido %s, esperado %s)" % [_caso, msg, var_to_str(obtido), var_to_str(esperado)])


func perto(obtido: float, esperado: float, eps := 1e-5, msg := "") -> void:
	conferencias += 1
	if absf(obtido - esperado) > eps:
		falhas.append("%s: %s (obtido %s, esperado %s)" % [_caso, msg, obtido, esperado])


func perto_v2(obtido: Vector2, esperado: Vector2, eps := 1e-5, msg := "") -> void:
	conferencias += 1
	if obtido.distance_to(esperado) > eps:
		falhas.append("%s: %s (obtido %s, esperado %s)" % [_caso, msg, obtido, esperado])


func ler_json(caminho: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(caminho))
