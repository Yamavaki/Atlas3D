extends SceneTree
## Mede uma caverna grande (40 salões ligados por túneis, embaixo do terreno_200): montar a malha, a
## máscara do terreno e as superfícies. Rodar: godot --headless --path . -s res://ferramentas/medir_caverna.gd


func _initialize() -> void:
	var dados: Dictionary = Receita.ler("res://mapas/terreno_200.json").dados
	var h := Historico.new(dados)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var t0 := Time.get_ticks_usec()
	var antes := Vector2(30, 150)
	for i in 40:
		var c := Vector2(30 + (i % 8) * 20 + rng.randf_range(-3, 3), 30 + (i / 8) * 25 + rng.randf_range(-3, 3))
		var r := EdicaoCavernas.salao(dados, [], EdicaoCavernas.contorno([c], rng.randf_range(3.5, 6.0), 0.6, i))
		if not r.ops.is_empty():
			h.exec(r.ops, r.nome)
		if i > 0:
			r = EdicaoCavernas.salao(dados, [], EdicaoCavernas.contorno([antes, c], 1.3, 0.5, 100 + i))
			if not r.ops.is_empty():
				h.exec(r.ops, r.nome)
		antes = c
	var cav: Array = dados.construcoes.filter(func(x): return EdicaoCavernas.e_caverna(x))
	print("editar 40 salões + túneis: %.0f ms; %d caverna(s), %d paredes" % [(Time.get_ticks_usec() - t0) / 1000.0, cav.size(), cav.reduce(func(s, x): return s + (x.andares[0].trechos as Array).size(), 0)])
	for c in cav:
		var cam := ["construcoes", String(c.id), "andares", String(c.andares[0].id)]
		var r := EdicaoCavernas.chao(dados, cam, "descer", Vector2(100, 100), 60.0, 2.0)
		if not r.ops.is_empty():
			h.exec(r.ops, r.nome)
	for nivel in [["baixo", 6], ["medio", 12]]:
		t0 = Time.get_ticks_usec()
		var tris := 0
		for c in cav:
			var m := MalhaEstrutura.construir(c, {}, 8.0, null, Telhado.FAIXAS, RecorteParedes.new(), int(nivel[1]))
			for mi in (m.no as Node).find_children("*", "MeshInstance3D", true, false):
				var malha: Mesh = (mi as MeshInstance3D).mesh
				for s in malha.get_surface_count():
					tris += (malha.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
			(m.no as Node).free()
		print("malha (%s): %.0f ms, %d mil triângulos" % [nivel[0], (Time.get_ticks_usec() - t0) / 1000.0, tris / 1000])
	t0 = Time.get_ticks_usec()
	var mc := MascaraCavernas.new()
	mc.montar(dados, Terreno.de(dados))
	print("máscara: %.0f ms (%dx%d)" % [(Time.get_ticks_usec() - t0) / 1000.0, mc.tam.x, mc.tam.y])
	t0 = Time.get_ticks_usec()
	mc.abrir({String(cav[0].id): true})
	print("abrir: %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	t0 = Time.get_ticks_usec()
	var b := Bloqueios.da_receita(dados)
	print("bloqueios: %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	quit()
