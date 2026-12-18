extends Node3D
## Prova da visão 3D (OlhoVisao): uma parede a 5 m em cada lado do cubo e o chão; confere as distâncias.
##   Rodar a cena res://ferramentas/prova_olho.tscn (F6) e ler a saída; ou xvfb-run godot --path . res://ferramentas/prova_olho.tscn


func _ready() -> void:
	var cena := self
	var cam := Camera3D.new()
	cam.cull_mask = 0xFFFFF & ~OlhoVisao.CAMADA_PROF
	cena.add_child(cam)
	cam.make_current()
	var muros := [[Vector3(5, 1, 0), Vector3(0.2, 6, 6)], [Vector3(-7, 1, 0), Vector3(0.2, 6, 6)], [Vector3(0, 1, 4), Vector3(6, 6, 0.2)], [Vector3(0, 1, -9), Vector3(6, 6, 0.2)], [Vector3(0, -1.6, 0), Vector3(30, 0.2, 30)]]
	for m in muros:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = m[1]
		mi.mesh = b
		mi.position = m[0]
		cena.add_child(mi)
	var olho := OlhoVisao.new()
	cena.add_child(olho)
	await get_tree().process_frame
	olho.olhar(Vector3.ZERO, 24.0)
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var falhas := 0
	for c in [[Vector3.RIGHT, 4.9], [Vector3.LEFT, 6.9], [Vector3.BACK, 3.9], [Vector3.FORWARD, 8.9], [Vector3.DOWN, 1.5], [Vector3(1, 0, 0.5).normalized(), 4.9 * Vector3(1, 0, 0.5).length()], [Vector3.UP, 24.0], [Vector3(0.3, -1, 0).normalized(), 1.5 / Vector3(0.3, -1, 0).normalized().y * -1.0], [Vector3(0, -1, 0.3).normalized(), 1.5 / Vector3(0, -1, 0.3).normalized().y * -1.0], [Vector3(0, 0.3, -1).normalized(), 8.9 / Vector3(0, 0.3, -1).normalized().z * -1.0]]:
		var d := olho.distancia_na_direcao(c[0])
		var ok := absf(d - float(c[1])) < 0.25
		if not ok:
			falhas += 1
		print("%s %s: %.2f (esperado %.2f)" % ["ok" if ok else "FALHA", c[0], d, c[1]])
	print("prova_olho: %d falhas" % falhas)
	get_tree().quit()
