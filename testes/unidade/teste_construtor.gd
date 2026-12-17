extends TesteBase
## Construtor: a sala da v2 ocupa exatamente o mesmo espaço que a sala da Prova 1 (v1).


## Triângulos de todas as malhas com este nome (em coordenadas do nó raiz), como [a, b, c, normal].
static func triangulos(no: Node, nome: String) -> Array:
	var saida: Array = []
	for f in no.find_children(nome + "*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = f
		var m: Mesh = mi.mesh
		for s in m.get_surface_count():
			var arr := m.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var idx = arr[Mesh.ARRAY_INDEX]
			var ordem: Array = []
			if idx != null and idx.size() > 0:
				ordem = Array(idx)
			else:
				ordem = range(v.size())
			for k in range(0, ordem.size(), 3):
				saida.append([v[ordem[k]], v[ordem[k + 1]], v[ordem[k + 2]], nn[ordem[k]]])
	return saida


## Área vista de cima dos triângulos virados para cima na altura y (todas se y = null).
static func area_topo(tris: Array, y = null) -> float:
	var area := 0.0
	for t in tris:
		if t[3].y > 0.9 and (y == null or absf(t[0].y - y) < 1e-4):
			area += absf((t[1] - t[0]).cross(t[2] - t[0]).y) * 0.5
	return area


func teste_sala_igual_a_prova1() -> void:
	var d: Dictionary = Receita.ler("res://mapas/sala_teste.json").dados
	var c: Dictionary = d.construcoes[0]
	var r := MalhaEstrutura.construir(c, {}, 4.5)
	var raiz: Node3D = r.no
	var L := 10.5
	var e := 0.3
	var paredes := triangulos(raiz, "Paredes")
	verdade(paredes.size() > 0, "tem paredes")
	var cx := AABB(paredes[0][0], Vector3.ZERO)
	var por_dentro := 0
	for t in paredes:
		for k in 3:
			cx = cx.expand(t[k])
			var v: Vector3 = t[k]
			if v.x > 0.001 and v.x < L - 0.001 and v.z > 0.001 and v.z < L - 0.001:
				por_dentro += 1
		# a frente do triângulo é o lado da normal (sentido horário visto de frente)
		verdade((t[1] - t[0]).cross(t[2] - t[0]).dot(t[3]) < 0, "triângulo virado para fora")
	igual(por_dentro, 0, "nenhuma parede invade o espaço livre da sala")
	perto(cx.position.x, -e, 1e-4, "começa na face de fora (x)")
	perto(cx.end.z, L + e, 1e-4, "termina na face de fora (z)")
	perto(cx.size.y, 3.0, 1e-4, "altura 3 m")
	perto(area_topo(paredes, 3.0), (L + 2 * e) * (L + 2 * e) - L * L, 1e-3, "topo das paredes sem sobreposição nem fresta")
	# piso: vai até o meio das paredes (a parte debaixo delas não aparece), em pedaços de 4,5 m
	var pisos := triangulos(raiz, "Piso")
	perto(area_topo(pisos), (L + e) * (L + e), 1e-3, "área do piso")
	var n_pisos := raiz.find_children("Piso_*", "MeshInstance3D", true, false).size()
	igual(n_pisos, 9, "piso em 9 pedaços (de -0,15 a 10,65 m em pedaços de 4,5 m)")
	# o teto existe, escondido, virado para baixo
	var teto: Node3D = raiz.find_child("Teto", true, false)
	verdade(teto != null and not teto.visible, "teto pronto e escondido")
	verdade(r.pecas < 4 * 3 + 4 + 9, "menos chamadas de desenho que na Etapa 1 (%d)" % r.pecas)
	raiz.free()


func teste_construtor_monta_tudo() -> void:
	var cm := ConstrutorMapa.new()
	arvore.root.add_child(cm)
	var infos: Array = []
	cm.mapa_construido.connect(func(i): infos.append(i))
	cm.montar(Receita.ler("res://mapas/sala_teste.json").dados)
	igual(infos.size(), 1)
	verdade(int(infos[0].pedacos) > 0 and int(infos[0].pedacos) < 25, "pedaços: %d" % infos[0].pedacos)
	verdade(infos[0].primeira, "primeira montagem")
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
