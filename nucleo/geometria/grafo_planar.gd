class_name GrafoPlanar
extends RefCounted
## Faces fechadas de um grafo de linhas no plano (os cômodos de uma planta de paredes).
## Entrada: pontos por id e ligações [id_a, id_b]. Saída: lista de faces internas.
## Linhas soltas (pontas sem saída) não fecham face e são ignoradas.
## Supõe que as ligações não se cruzam fora dos nós (o editor parte a parede no cruzamento).


## nos: {id: Vector2}; ligacoes: [[id_a, id_b], ...].
## Devolve [{nos: [ids em volta], pontos: PackedVector2Array, area: float}], maior área primeiro.
static func faces(nos: Dictionary, ligacoes: Array) -> Array:
	# vizinhos de cada nó, em ordem de ângulo
	var viz := {}
	for l in ligacoes:
		var a = l[0]
		var b = l[1]
		if a == b or not nos.has(a) or not nos.has(b):
			continue
		if not viz.has(a):
			viz[a] = []
		if not viz.has(b):
			viz[b] = []
		if not viz[a].has(b):
			viz[a].append(b)
		if not viz[b].has(a):
			viz[b].append(a)
	for v in viz:
		var centro: Vector2 = nos[v]
		viz[v].sort_custom(func(p, q):
			var dp: Vector2 = nos[p] - centro
			var dq: Vector2 = nos[q] - centro
			return atan2(dp.y, dp.x) < atan2(dq.y, dq.x))

	var usadas := {}
	var saida: Array = []
	for u in viz:
		for v in viz[u]:
			var chave := _chave(u, v)
			if usadas.has(chave):
				continue
			# anda sempre virando o máximo possível para um mesmo lado
			var ids: Array = []
			var a = u
			var b = v
			var guarda := 0
			while guarda < 100000:
				guarda += 1
				usadas[_chave(a, b)] = true
				ids.append(a)
				var lista: Array = viz[b]
				var i := lista.find(a)
				var c = lista[(i - 1 + lista.size()) % lista.size()]
				a = b
				b = c
				if a == u and b == v:
					break
			var P := PackedVector2Array()
			for id in ids:
				P.append(nos[id])
			var ar := Vetor2D.area(P)
			if ar > 1e-9:
				saida.append({"nos": ids, "pontos": P, "area": ar})
	saida.sort_custom(func(p, q): return p.area > q.area)
	return saida


## A menor face que contém o ponto (cômodo dentro de cômodo: fica o de dentro), ou {}.
static func face_do_ponto(lista_faces: Array, p: Vector2) -> Dictionary:
	var melhor := {}
	for f in lista_faces:
		if Vetor2D.dentro(f.pontos, p) and (melhor.is_empty() or f.area < melhor.area):
			melhor = f
	return melhor


static func _chave(a: Variant, b: Variant) -> String:
	return "%s>%s" % [a, b]
