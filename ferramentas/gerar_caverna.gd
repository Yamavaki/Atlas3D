extends SceneTree
## Mapa de teste das cavernas (res://mapas/caverna_teste.json): terreno de 64 m com um morro; salão raso com
## boca a oeste, túnel que desce (rampa) até um salão fundo (-3 m) embaixo do morro, de teto alto.
## Rodar: godot --headless --path . -s res://ferramentas/gerar_caverna.gd


func _initialize() -> void:
	var dados := Receita.nova("Caverna de teste", 1.0)
	var h := Historico.new(dados)
	var faz := func(r: Dictionary) -> void:
		if not r.get("ops", []).is_empty():
			h.exec(r.ops, r.nome, String(r.get("junta", "")))
		else:
			push_warning("sem operações: %s" % r.get("nome", ""))
	faz.call(EdicaoTerreno.gerar(dados, "plano", Rect2(0, 0, 64, 64)))
	for i in 4:
		faz.call(EdicaoTerreno.pincel(dados, "subir", Vector2(40, 32), 12.0, 1.0))
	faz.call(EdicaoCavernas.salao(dados, [], EdicaoCavernas.contorno([Vector2(14, 22), Vector2(17, 23)], 4.5, 0.6, 11)))
	faz.call(EdicaoCavernas.salao(dados, [], EdicaoCavernas.contorno([Vector2(18, 24), Vector2(26, 27), Vector2(34, 30)], 1.3, 0.5, 12)))
	faz.call(EdicaoCavernas.salao(dados, [], EdicaoCavernas.contorno([Vector2(38, 32)], 5.5, 0.7, 13)))
	var c: Dictionary = dados.construcoes[0]
	var cam := ["construcoes", String(c.id), "andares", String(c.andares[0].id)]
	faz.call(EdicaoCavernas.chao(dados, cam, "nivelar", Vector2(38, 32), 7.0, 1.0, -3.0, "fundo"))
	faz.call(EdicaoCavernas.rampa(dados, cam, Vector2(20, 25), Vector2(34, 30), 0.0, -3.0, 3.2))
	for i in 2:
		faz.call(EdicaoCavernas.chao(dados, cam, "subir", Vector2(13, 21), 2.0, 0.3, 0.0, "morro"))
	faz.call(EdicaoCavernas.teto(dados, cam, Vector2(38, 32), 5.0))
	faz.call(EdicaoCavernas.boca(dados, cam, Vector2(9.5, 22.5), 2.0))
	Receita.gravar("res://mapas/caverna_teste.json", dados)
	c = dados.construcoes[0]
	print("caverna_teste: %d paredes, %d salões, %d aberturas" % [c.andares[0].trechos.size(), Planta.do_andar(c.andares[0]).comodos.size(), c.andares[0].aberturas.size()])
	quit()
