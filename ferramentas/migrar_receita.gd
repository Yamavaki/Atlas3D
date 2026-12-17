extends SceneTree
## Converte uma receita antiga para a versão atual e grava.
##   godot --headless --path . -s res://ferramentas/migrar_receita.gd -- res://mapas/entrada.json res://mapas/saida.json
## Sem saída, grava por cima da entrada.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("uso: -- <entrada.json> [saida.json]")
		quit(2)
		return
	var entrada := args[0]
	var saida := args[1] if args.size() > 1 else entrada
	var r := Receita.ler(entrada)
	for a in r.avisos:
		print("aviso: ", a)
	for e in r.erros:
		printerr("erro: ", e)
	if not r.erros.is_empty():
		quit(1)
		return
	var err := Receita.gravar(saida, r.dados)
	print("gravado: %s (%s)" % [saida, error_string(err)])
	quit(0 if err == OK else 1)
