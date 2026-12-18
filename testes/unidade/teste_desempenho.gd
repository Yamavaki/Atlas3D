extends TesteBase
## Otimização antes da Etapa 5: níveis de qualidade num lugar só, metas por nível e paredes/pisos
## juntados em pedaços grandes (menos desenhos, inclusive nas passadas de sombra das tochas).


func teste_metas_dizem_o_que_passou() -> void:
	igual(Qualidade.estouros("baixo", {"desenhos": 250, "triangulos": 1000, "vram_mb": 100, "quadro_ms": 20}).size(), 0, "tudo dentro no baixo")
	var fora := Qualidade.estouros("baixo", {"desenhos": 2580, "triangulos": 12727, "vram_mb": 65, "quadro_ms": 5})
	igual(fora.size(), 1, "só os desenhos passaram")
	igual(fora[0].medida, "desenhos")
	perto(fora[0].meta, 300.0, 1e-6)
	igual(Qualidade.estouros("alto", {"desenhos": 2580}).size(), 1, "2.580 desenhos passa até no alto")
	igual(Qualidade.estouros("alto", {"desenhos": 500}).size(), 0)
	perto(Qualidade.uso("medio", {"desenhos": 400, "quadro_ms": 4.0}), 0.5, 1e-6, "a maior fração da meta")
	igual(Qualidade.estouros("nivel_que_nao_existe", {"desenhos": 900}).size(), 1, "nível desconhecido usa o médio")
	for n: String in ConstrutorMapa.NIVEIS:
		var q := Qualidade.de(n)
		for m: String in Qualidade.MEDIDAS:
			verdade(float(q.meta[m]) > 0.0, "%s tem meta de %s" % [n, m])
	verdade(Qualidade.de("baixo").meta.desenhos < Qualidade.de("medio").meta.desenhos, "baixo é a meta mais apertada")


func _mapa_grande(nx: int, nz: int) -> Dictionary:
	var dados := Receita.nova("Grande", 1.0)
	var h := Historico.new(dados)
	var andar: Array = []
	for i in nx:
		for k in nz:
			var a := Vector2(i * 4.0, k * 4.0)
			var r := EdicaoParedes.sala(dados, andar, a, a + Vector2(4, 4))
			h.exec(r.ops, r.nome)
			if andar.is_empty():
				andar = r.andar
	for s in 4:
		dados.luzes.append({"id": "l%d" % s, "tipo": "tocha", "pos": [2.0 + 8.0 * s, 2, 2.0], "alcance_m": 9})
	return dados


func teste_mapa_grande_em_poucos_pedacos() -> void:
	var dados := _mapa_grande(8, 6)  # 32 × 24 m, 48 salas
	var cm := ConstrutorMapa.new()
	arvore.root.add_child(cm)
	cm.nivel = "alto"
	cm.montar(dados)
	# lotes por região (16 m no alto) e material: 32 × 24 m = 2 × 2 regiões (a parede de fora passa um pouco)
	var lotes: Array = cm.lotes.find_children("Lote_*", "MeshInstance3D", true, false)
	verdade(cm.lotes.regioes().size() <= 9, "%d regiões" % cm.lotes.regioes().size())
	verdade(lotes.size() <= 30, "%d lotes (com pedaços de 3 m seriam mais de 90 malhas)" % lotes.size())
	verdade(lotes.any(func(p: MeshInstance3D) -> bool: return p.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF), "piso do chão num lote sem sombra")
	verdade(lotes.any(func(p: MeshInstance3D) -> bool: return p.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON), "parede continua fazendo sombra")
	verdade(cm.find_children("Paredes_*", "MeshInstance3D", true, false).is_empty(), "nenhuma malha de parede ficou fora dos lotes")
	# nenhuma malha recebe mais luzes do que o projeto deixa (senão uma tocha some num pedaço)
	var limite: int = ProjectSettings.get_setting("rendering/limits/opengl/max_lights_per_object", 8)
	var pior := 0
	for mi: MeshInstance3D in lotes:
		var cx := mi.global_transform * mi.get_aabb()
		var k := 0
		for t: OmniLight3D in cm.find_children("*", "Tocha", true, false):
			if t.global_position.clamp(cx.position, cx.end).distance_to(t.global_position) < t.omni_range:
				k += 1
		pior = maxi(pior, k)
	verdade(pior <= limite, "no máximo %d luzes numa malha (limite %d)" % [pior, limite])
	verdade(limite >= 16, "limite de luzes por malha aumentado para os pedaços grandes (%d)" % limite)
	cm.queue_free()


func teste_nivel_liga_o_que_a_tabela_diz() -> void:
	var dados := _mapa_grande(2, 1)
	var cm := ConstrutorMapa.new()
	arvore.root.add_child(cm)
	cm.nivel = "baixo"
	cm.montar(dados)
	var tocha: OmniLight3D = cm.find_children("*", "Tocha", true, false)[0]
	verdade(not tocha.shadow_enabled, "baixo: tocha sem sombra")
	cm.trocar_nivel("alto")
	tocha = cm.find_children("*", "Tocha", true, false)[0]
	var sombras: SombrasTochas = cm.get_node("SombrasTochas")
	verdade(sombras.maximo > 0, "alto: tochas com sombra (as mais perto da câmera)")
	sombras.aplicar(tocha.global_position)
	verdade(tocha.shadow_enabled, "alto: a tocha perto da câmera faz sombra")
	igual(cm.ajustes(), Qualidade.de("alto"))
	cm.queue_free()


func teste_painel_mede_e_avisa() -> void:
	var cm := ConstrutorMapa.new()
	arvore.root.add_child(cm)
	var p: Node = load("res://sistemas/depuracao/painel_desempenho.gd").new()
	p.set("construtor", cm)
	arvore.root.add_child(p)
	for i in 3:
		await arvore.process_frame
	var m: Dictionary = p.get("medidas")
	for k: String in ["desenhos", "triangulos", "vram_mb", "quadro_ms", "cpu_ms", "gpu_ms"]:
		verdade(m.has(k), "medida %s" % k)
	verdade(float(m.quadro_ms) >= 0.0, "tempo do quadro")
	p.queue_free()
	cm.queue_free()
