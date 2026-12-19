extends SceneTree
## Mapa de teste das cavernas (res://mapas/caverna_teste.json): dois salões ligados por túnel, morro no
## chão, rampa e teto alto num salão. Rodar: godot --headless --path . -s res://ferramentas/gerar_caverna.gd


func _initialize() -> void:
	var dados := Receita.nova("Caverna de teste", 1.0)
	var h := Historico.new(dados)
	var faz := func(r: Dictionary) -> void:
		if not r.get("ops", []).is_empty():
			h.exec(r.ops, r.nome, String(r.get("junta", "")))
	faz.call(EdicaoCavernas.salao(dados, [], EdicaoCavernas.contorno([Vector2(20, 20), Vector2(23, 22)], 6.0, 0.6, 11)))
	faz.call(EdicaoCavernas.salao(dados, [], EdicaoCavernas.contorno([Vector2(24, 22), Vector2(30, 26), Vector2(36, 27)], 1.3, 0.5, 12)))
	faz.call(EdicaoCavernas.salao(dados, [], EdicaoCavernas.contorno([Vector2(38, 29)], 5.0, 0.7, 13)))
	var c: Dictionary = dados.construcoes[0]
	var cam := ["construcoes", String(c.id), "andares", String(c.andares[0].id)]
	for i in 3:
		faz.call(EdicaoCavernas.chao(dados, cam, "subir", Vector2(18, 19), 3.0, 0.4, 0.0, "morro"))
	faz.call(EdicaoCavernas.chao(dados, cam, "descer", Vector2(39, 30), 3.5, 0.6, 0.0, "fundo"))
	faz.call(EdicaoCavernas.rampa(dados, cam, Vector2(28, 25), Vector2(35, 27), 0.0, -0.6, 2.4))
	faz.call(EdicaoCavernas.teto(dados, cam, Vector2(38, 29), 5.0))
	Receita.gravar("res://mapas/caverna_teste.json", dados)
	print("caverna_teste: %d paredes, %d salões" % [c.andares[0].trechos.size(), Planta.do_andar(c.andares[0]).comodos.size()])
	quit()
