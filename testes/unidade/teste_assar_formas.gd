extends TesteBase
## Etapa 8B B2: formas assadas pelo CSG na fila (um por quadro), cache por hash, grupos à parte, nós no mapa.


func _esperar(a: AssarFormas, max_quadros := 60) -> void:
	for i in max_quadros:
		if a.pendentes() == 0:
			return
		await arvore.process_frame


func teste_assa_na_fila_e_guarda() -> void:
	AssarFormas.esquecer()
	var a := AssarFormas.new()
	a.com_disco = false
	arvore.root.add_child(a)
	var arco: Array = [{"id": "p1", "tipo": "caixa", "tam": [3, 3, 0.6]},
		{"id": "p2", "tipo": "cilindro", "raio": 1, "altura": 1, "giro": [90, 0, 0], "pos": [0, -0.5, 0], "op": "subtrair"}]
	verdade(a.pedir(arco, false) == null, "primeira vez vai para a fila")
	a.pedir(arco, false)
	igual(a.pendentes(), 1, "o mesmo pedido não repete")
	await _esperar(a)
	var m := a.pronta(arco, false)
	verdade(m != null and m.get_surface_count() == 1, "assou")
	var cx := m.get_aabb()
	perto(cx.size.x, 3.0, 1e-3, "largura do arco")
	var tris := floori(m.surface_get_array_len(0) / 3.0)
	verdade(tris > 20, "o furo fez triângulos (%d)" % tris)
	igual(m.surface_get_material(0).resource_name, "pedra", "material padrão marcado")
	verdade(a.pedir(arco, false) == m, "segunda vez sai do cache na hora")
	var baixo := a.pedir(arco, true)
	verdade(baixo == null, "nível baixo é outra malha")
	await _esperar(a)
	verdade(a.pronta(arco, true).surface_get_array_len(0) < m.surface_get_array_len(0), "baixo tem menos triângulos")
	a.free()


func teste_tipos_e_grupo() -> void:
	AssarFormas.esquecer()
	var a := AssarFormas.new()
	a.com_disco = false
	arvore.root.add_child(a)
	var perfil := {"curvas": [Perfil2D.retangulo(Vector2(1, 2), Vector2(0, 1))]}
	var pecas: Array = [
		{"id": "p1", "tipo": "extrusao", "perfil": perfil, "profundidade": 0.4},
		{"id": "p2", "tipo": "torno", "perfil": {"curvas": [Perfil2D.retangulo(Vector2(0.3, 1), Vector2(0.15, 0.5))]}, "pos": [2, 0, 0]},
		{"id": "p3", "tipo": "grupo", "pos": [0, 0, 3], "pecas": [
			{"id": "p4", "tipo": "esfera", "raio": 0.5, "material": "madeira"},
			{"id": "p5", "tipo": "cone", "raio": 0.4, "altura": 1, "pos": [0, 1, 0]}]},
		{"id": "p6", "tipo": "varredura", "perfil": {"curvas": [Perfil2D.circulo(0.1)]},
			"caminho": {"pontos": [[0, -2], [2, -2], [2, -4]], "fechado": false}},
		{"id": "p7", "tipo": "cilindro", "raio": 0.5, "raio_topo": 0.2, "altura": 1, "pos": [-2, 0, 0]}]
	a.pedir(pecas, false)
	igual(a.pendentes(), 2, "grupo assa antes, à parte")
	await _esperar(a)
	var m := a.pronta(pecas, false)
	verdade(m != null, "assou com todos os tipos")
	igual(m.get_surface_count(), 2, "duas superfícies (pedra e madeira)")
	var cx := m.get_aabb()
	perto(cx.position.z, -4.0, 0.05, "varredura chegou ao fim do caminho")
	perto(cx.end.z, 3.5, 0.05, "grupo no lugar dele")
	verdade(a.pronta(pecas[2].pecas, false) != null, "malha do grupo no cache")
	# mexer fora do grupo: o grupo vem do cache (só um pedido)
	pecas[0].profundidade = 0.6
	a.pedir(pecas, false)
	igual(a.pendentes(), 1, "grupo não refaz")
	await _esperar(a)
	perto(a.pronta(pecas, false).get_aabb().size.z, cx.size.z, 0.05, "mesmo tamanho")
	a.free()


func teste_formas_no_mapa() -> void:
	AssarFormas.esquecer()
	var d := Receita.nova("Formas", 1.5)
	var cm := ConstrutorMapa.new()
	cm.receita = ""  # quem monta é o teste
	arvore.root.add_child(cm)
	cm.assar_formas.com_disco = false
	var h := Historico.new(d)
	h.mudou.connect(func(lote, s): cm.atualizar(lote, s))
	cm.montar(d)
	var r := EdicaoFormas.criar(d, "caixa", Vector3(2, 0, 3), {"peca": {"tam": [2, 1, 2]}})
	h.exec(r.ops, r.nome)
	var fid: String = r.novos[0]
	var mi := cm.formas_m.no(fid)
	verdade(mi != null, "nó da forma")
	igual(cm.formas_m.esperando(), 1, "esperando a malha")
	await _esperar(cm.assar_formas)
	verdade(mi.mesh != null, "malha posta")
	verdade(mi.get_surface_override_material(0) is ShaderMaterial, "material do mapa")
	perto(mi.global_position.x, 2.0, 1e-4, "no lugar")
	var velha := mi.mesh
	var r2 := EdicaoFormas.mudar_peca(d, fid, r.peca, {"tam": [3, 1, 2]})
	h.exec(r2.ops, r2.nome)
	verdade(mi.mesh == velha, "malha velha fica até a nova sair")
	await _esperar(cm.assar_formas)
	perto(mi.mesh.get_aabb().size.x, 3.0, 1e-3, "malha nova")
	var r3 := EdicaoFormas.mudar_forma(d, fid, {"pos": Vector3(5, 0, 0)})
	h.exec(r3.ops, r3.nome)
	igual(cm.assar_formas.pendentes(), 0, "mover não assa")
	perto(mi.global_position.x, 5.0, 1e-4, "moveu")
	h.desfazer()
	h.desfazer()
	h.desfazer()
	await arvore.process_frame
	verdade(cm.formas_m.no(fid) == null, "desfazer tira a forma")
	cm.queue_free()
