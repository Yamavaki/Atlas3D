extends SceneTree
## Lê e grava de novo todos os mapas de mapas/ (aplica as migrações, como grupos por casa).
##   godot --headless --path . -s res://ferramentas/regravar_mapas.gd


func _initialize() -> void:
	for nome in DirAccess.get_files_at("res://mapas"):
		if not nome.ends_with(".json"):
			continue
		var cam := "res://mapas/" + nome
		var r := Receita.ler(cam)
		if not r.erros.is_empty():
			print("pulei ", nome, ": ", r.erros)
			continue
		Receita.gravar(cam, r.dados)
		print("regravado ", nome)
	quit()
