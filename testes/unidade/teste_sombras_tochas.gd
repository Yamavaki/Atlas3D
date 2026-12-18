extends TesteBase
## SombrasTochas: só as tochas mais perto da câmera fazem sombra, nunca mais que o máximo, e o atlas de
## sombras tem vaga para todas (no Compatibility, tocha sem vaga apagava a pintura das casas: ficavam cinza).


func _tochas(n: int) -> Array:
	var lista: Array = []
	for i in n:
		var t := OmniLight3D.new()
		t.omni_range = 8.0
		t.position = Vector3(i * 10.0, 2, 0)
		t.shadow_enabled = true
		lista.append(t)
	return lista


func teste_so_as_mais_perto_fazem_sombra() -> void:
	var s := SombrasTochas.new()
	s.tochas = _tochas(10)
	s.maximo = 3
	s.alcance_m = 1000.0
	s.aplicar(Vector3(41, 0, 0))
	var ligadas: Array = s.tochas.filter(func(t): return t.shadow_enabled)
	igual(ligadas.size(), 3, "no máximo 3 com sombra")
	verdade(s.tochas[4].shadow_enabled and s.tochas[3].shadow_enabled and s.tochas[5].shadow_enabled, "as 3 mais perto")
	s.aplicar(Vector3(0, 0, 0))
	verdade(s.tochas[0].shadow_enabled and not s.tochas[5].shadow_enabled, "a câmera andou: troca")
	s.maximo = 0
	s.aplicar(Vector3(0, 0, 0))
	verdade(s.tochas.all(func(t): return not t.shadow_enabled), "máximo 0: nenhuma")
	for t in s.tochas:
		t.free()
	s.free()


func teste_longe_demais_sem_sombra() -> void:
	var s := SombrasTochas.new()
	s.tochas = _tochas(3)
	s.maximo = 3
	s.alcance_m = 5.0
	s.aplicar(Vector3(0, 0, 0))
	verdade(s.tochas[0].shadow_enabled and s.tochas[1].shadow_enabled, "dentro de alcance + raio da tocha")
	verdade(not s.tochas[2].shadow_enabled, "a 20 m (alcance 5 + raio 8): sem sombra")
	for t in s.tochas:
		t.free()
	s.free()


func teste_atlas_com_vaga_para_todas() -> void:
	var vp := SubViewport.new()
	SombrasTochas.preparar_atlas(vp, 4096, 12)
	igual(vp.positional_shadow_atlas_size, 4096, "tamanho")
	for q in 4:
		igual(vp.get_positional_shadow_atlas_quadrant_subdiv(q), Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16, "quadrante %d com 16 vagas" % q)
	SombrasTochas.preparar_atlas(vp, 2048, 4)
	igual(vp.get_positional_shadow_atlas_quadrant_subdiv(0), Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4, "4 tochas: 4 vagas")
	for nivel in ["medio", "alto"]:
		var q := Qualidade.de(nivel)
		verdade(int(q.tochas_com_sombra) <= 16, "%s: tochas com sombra cabem num quadrante" % nivel)
	vp.free()
