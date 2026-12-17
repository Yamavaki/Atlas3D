extends TesteBase
## Construtor: a sala da v2 ocupa exatamente o mesmo espaço que a sala da Prova 1 (v1).


func _caixas_paredes(no: Node) -> Array:
	var saida: Array = []
	for f in no.find_children("Parede*", "MeshInstance3D", true, false) + no.find_children("Pilar*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = f
		var aabb: AABB = mi.global_transform * mi.mesh.get_aabb() if mi.is_inside_tree() else mi.transform * mi.mesh.get_aabb()
		saida.append(aabb)
	return saida


func teste_sala_igual_a_prova1() -> void:
	var d: Dictionary = Receita.ler("res://mapas/sala_teste.json").dados
	var c: Dictionary = d.construcoes[0]
	var r := MalhaEstrutura.construir(c, {}, 4.5)
	var raiz: Node3D = r.no
	arvore.root.add_child(raiz)
	var L := 10.5
	var e := 0.3
	var caixas := _caixas_paredes(raiz)
	igual(caixas.size(), 4 * 3 + 4, "4 paredes de 10,5 m em 3 pedaços + 4 pilares")
	var tudo: AABB = caixas[0]
	var soma := 0.0
	for b in caixas:
		tudo = tudo.merge(b)
		soma += b.size.x * b.size.z
		# nenhuma parede invade o espaço livre da sala
		var dentro := AABB(Vector3(0.001, -1, 0.001), Vector3(L - 0.002, 10, L - 0.002))
		verdade(not dentro.intersects(b), "parede dentro da sala: %s" % b)
	perto(tudo.position.x, -e, 1e-4, "começa na face de fora (x)")
	perto(tudo.end.z, L + e, 1e-4, "termina na face de fora (z)")
	perto(tudo.size.y, 3.0, 1e-4, "altura 3 m")
	perto(soma, (L + 2 * e) * (L + 2 * e) - L * L, 1e-3, "sem sobreposição nem fresta entre paredes e pilares")
	# piso: 10,5 x 10,5 m, em pedaços de 4,5 m (3 x 3 = 9 pedaços)
	var pisos := raiz.find_children("Piso_*", "MeshInstance3D", true, false)
	igual(pisos.size(), 9, "piso em 9 pedaços")
	var area := 0.0
	var cx := AABB()
	for i in pisos.size():
		var m: Mesh = pisos[i].mesh
		var b := m.get_aabb()
		cx = b if i == 0 else cx.merge(b)
		var arr := m.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for k in range(0, v.size(), 3):
			area += absf((v[k + 1] - v[k]).cross(v[k + 2] - v[k]).y) * 0.5
			verdade((v[k + 1] - v[k]).cross(v[k + 2] - v[k]).y < 0, "triângulo do piso virado para cima")
	perto(area, L * L, 1e-3, "área do piso")
	perto(cx.position.x, 0.0, 1e-4)
	perto(cx.end.z, L, 1e-4)
	raiz.queue_free()


func teste_construtor_monta_tudo() -> void:
	var cm := ConstrutorMapa.new()
	arvore.root.add_child(cm)
	var infos: Array = []
	cm.mapa_construido.connect(func(i): infos.append(i))
	cm.montar(Receita.ler("res://mapas/sala_teste.json").dados)
	igual(infos.size(), 1)
	igual(int(infos[0].pedacos), 4 * 3 + 4 + 9)
	var centro: Vector3 = infos[0].centro
	perto(centro.x, 5.25, 1e-4, "centro da sala")
	var tokens := cm.find_children("*", "TokenEmPe", true, false)
	igual(tokens.size(), 2)
	for t in tokens:
		if t.name == "Guerreiro":
			perto(t.position.x, 3.75, 1e-6, "Guerreiro no centro da casa 2")
			perto(t.position.z, 6.75, 1e-6, "Guerreiro no centro da casa 4")
	igual(cm.find_children("l1", "OmniLight3D", true, false).size(), 1, "tocha")
	cm.queue_free()


func teste_cena_vazia_e_grade_de_1m() -> void:
	var d := Receita.nova("vazia", 1.0)
	d.tokens_iniciais.append({"id": "k1", "nome": "T", "casa": [3, 3], "tamanho": 2})
	var cm := ConstrutorMapa.new()
	arvore.root.add_child(cm)
	cm.montar(d)
	var t: Node3D = cm.find_children("T", "", true, false)[0]
	perto(t.position.x, 4.0, 1e-6, "token 2 x 2 na casa 3 com grade de 1 m: centro em 4 m")
	cm.queue_free()
