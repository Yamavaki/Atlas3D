extends SceneTree
## Grava o sobrado de teste da Etapa 5 (térreo, mezanino, pé-direito duplo, varanda em balanço e pilares)
## em res://mapas/sobrado_teste.json. Monta com as mesmas funções do editor (testes/apoio/sobrado.gd).
##   godot --headless --path . -s res://ferramentas/gerar_sobrado.gd

const Sobrado := preload("res://testes/apoio/sobrado.gd")


func _initialize() -> void:
	var s: Dictionary = Sobrado.montar()
	var dados: Dictionary = s.dados
	dados.luzes = [
		{"id": "l1", "tipo": "tocha", "pos": [8.0, 1.8, 2.0], "cor": "#ffad5c", "alcance_m": 7.0, "energia": 2.2},
		{"id": "l2", "tipo": "tocha", "pos": [2.0, 4.8, 1.5], "cor": "#ffad5c", "alcance_m": 7.0, "energia": 2.2},
	]
	var err := Receita.gravar("res://mapas/sobrado_teste.json", dados)
	print("sobrado_teste.json: ", "ok" if err == OK else "erro %d" % err)
	quit()
