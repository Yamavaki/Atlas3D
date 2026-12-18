extends TesteBase
## Recorte das paredes como no The Sims (RecorteParedes): a parede de frente para a câmera com cômodo
## atrás fica um toco inteira; a do fundo fica de pé; pilar, piso e escada nunca cortam.


func teste_regra_pura() -> void:
	var olhar := Vector2(0, -1)  # câmera ao sul olhando para o norte (-z)
	# parede com o lado A para o sul (+z), cômodo ao norte (lado B): está na frente, corta
	verdade(RecorteParedes.corta(Vector2(0, 1), false, true, olhar), "parede da frente com sala atrás corta")
	verdade(not RecorteParedes.corta(Vector2(0, 1), true, false, olhar), "parede do fundo (rua atrás) fica")
	verdade(RecorteParedes.corta(Vector2(0, -1), true, false, olhar), "mesma regra com o lado A virado")
	verdade(RecorteParedes.corta(Vector2(0, 1), true, true, olhar), "parede de dentro de frente corta")
	verdade(not RecorteParedes.corta(Vector2(1, 0), true, true, olhar), "parede de lado para a câmera não corta")


func teste_casa_inteira_pela_camera() -> void:
	var r := Receita.ler("res://mapas/casa_teste.json")
	var cm := ConstrutorMapa.new()
	arvore.root.add_child(cm)
	cm.montar(r.dados)
	verdade(cm.recorte.quantas() > 0, "paredes registradas")
	# índices no UV2 da malha das paredes
	var com_indice := false
	for mi in cm.lotes.find_children("Lote_*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh as ArrayMesh
		if m and m.get_surface_count() > 0:
			var uv2: PackedVector2Array = m.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
			if uv2.size() > 0 and uv2[0].x > 0.5:
				com_indice = true
	verdade(com_indice, "malha das paredes leva o índice no UV2")
	# casa de 12 x 9 (x 0..12, z 0..9) sem telhado. Câmera ao sul (+z) olhando para o norte.
	cm.recortar(Vector2(0, -1), true)
	var sul := cm.recorte.cortadas().size()
	verdade(sul > 0, "algumas paredes cortadas")
	verdade(sul < cm.recorte.quantas(), "nem todas")
	verdade(cm.recorte.textura != null, "textura dos cortes pronta")
	var cortes_sul := cm.recorte.cortadas().duplicate()
	for i in cortes_sul:
		perto(float(cortes_sul[i]), RecorteParedes.TOCO, 1e-4, "toco acima do piso")
	# com foco num cômodo: corta menos (só o que tapa aquele cômodo); fora de casa, nada
	cm.recortar(Vector2(0, -1), true, Vector3(2, 0, 7.5))
	var com_foco := cm.recorte.cortadas().size()
	verdade(com_foco > 0 and com_foco < sul, "foco num cômodo corta só parte (%d de %d)" % [com_foco, sul])
	cm.recortar(Vector2(0, -1), true, Vector3(-20, 0, 4))
	igual(cm.recorte.cortadas().size(), 0, "mouse fora da casa: nada corta")
	cm.recortar(Vector2(0, 1), true)
	verdade(cm.recorte.cortadas() != cortes_sul, "virando a câmera, corta outras")
	cm.recortar(Vector2(0, 1), false)
	igual(cm.recorte.cortadas().size(), 0, "desligado: nada corta")
	# com o telhado aparecendo (vista de fora), a casa fica inteira
	var cid := String(r.dados.construcoes[0].id)
	var dados: Dictionary = r.dados.duplicate(true)
	var c0: Dictionary = dados.construcoes[0]
	c0["telhados"] = [{"id": "tl1", "material": "telhado", "auto": true, "alas": EdicaoTelhado.alas_automaticas(c0, {})}]
	cm.montar(dados)
	cm.recortar(Vector2(0, -1), true)
	igual(cm.recorte.cortadas().size(), 0, "com telhado à vista nada corta")
	cm.cortes = {cid: 0.0}
	cm.recortar(Vector2(0, -1), true)
	verdade(cm.recorte.cortadas().size() > 0, "de dentro (telhado cortado) corta")
	cm.queue_free()


## Pedido do Gustavo: só corta a parede entre a câmera e o cômodo do foco (token ou mouse do mestre).
func teste_so_corta_o_que_tapa_o_foco() -> void:
	var r := RecorteParedes.new()
	# dois cômodos: S (z 5..10) e N (z 0..5); câmera ao sul olhando para o norte (-z)
	r.comodo("c1", 0.0, PackedVector2Array([Vector2(0, 5), Vector2(10, 5), Vector2(10, 10), Vector2(0, 10)]))
	r.comodo("c1", 0.0, PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 5), Vector2(0, 5)]))
	var sul := r.parede("c1", 0.0, Vector2(0, 1), false, true, Vector2(0, 10), Vector2(10, 10))
	var meio := r.parede("c1", 0.0, Vector2(0, 1), true, true, Vector2(0, 5), Vector2(10, 5))
	var norte := r.parede("c1", 0.0, Vector2(0, 1), true, false, Vector2(0, 0), Vector2(10, 0))
	var pode := {"c1": 0.0}
	var olhar := Vector2(0, -1)
	r.decidir(olhar, pode, true)
	verdade(r.cortada(sul) and r.cortada(meio) and not r.cortada(norte), "sem foco: tudo o que a regra manda")
	r.decidir(olhar, pode, true, Vector3(5, 0, 7))
	verdade(r.cortada(sul), "foco no cômodo da frente: corta a parede da frente dele")
	verdade(not r.cortada(meio), "a parede do meio (atrás do foco) fica de pé")
	r.decidir(olhar, pode, true, Vector3(5, 0, 2))
	verdade(r.cortada(meio), "foco no cômodo de trás: corta a do meio")
	verdade(not r.cortada(sul), "a parede longe do foco fica de pé")
	r.decidir(olhar, pode, true, Vector3(30, 0, 2))
	igual(r.cortadas().size(), 0, "foco fora de casa: nada corta")
	# o mouse do mestre fica no plano do andar ativo: a casa debaixo dele pode ter outra base ou outro
	# andar à vista (pedido do Gustavo, cidade): vale o cômodo do andar à vista dela
	r.decidir(olhar, pode, true, Vector3(5, 3, 7))
	verdade(r.cortada(sul) and not r.cortada(meio), "foco em outra altura: o andar à vista da casa corta")
	r.decidir(olhar, {}, true, Vector3(5, 3, 7))
	igual(r.cortadas().size(), 0, "casa sem andar que possa cortar: nada corta")
	# de lado: parede que não cobre o cômodo do foco não corta
	r.comodo("c1", 0.0, PackedVector2Array([Vector2(10, 5), Vector2(20, 5), Vector2(20, 10), Vector2(10, 10)]))
	var outra := r.parede("c1", 0.0, Vector2(0, 1), false, true, Vector2(10, 10), Vector2(20, 10))
	r.decidir(olhar, pode, true, Vector3(5, 0, 7))
	verdade(r.cortada(sul) and not r.cortada(outra), "parede do cômodo ao lado não corta")


## Sala em L em volta de um cômodo de trás (mapa do Gustavo): com o token na sala, a parede de dentro com
## a porta (entre a sala e o cômodo de trás) fica de pé, mesmo a sala indo mais para o fundo do lado.
func teste_sala_em_L_nao_corta_parede_de_dentro() -> void:
	var r := RecorteParedes.new()
	# cômodo de trás: x 6..12, z 0..5; sala em L: x 0..12, z 5..12 mais x 0..6, z 0..5
	r.comodo("c1", 0.0, PackedVector2Array([Vector2(6, 0), Vector2(12, 0), Vector2(12, 5), Vector2(6, 5)]))
	r.comodo("c1", 0.0, PackedVector2Array([Vector2(0, 0), Vector2(6, 0), Vector2(6, 5), Vector2(12, 5), Vector2(12, 12), Vector2(0, 12)]))
	var frente := r.parede("c1", 0.0, Vector2(0, 1), false, true, Vector2(0, 12), Vector2(12, 12))
	var dentro := r.parede("c1", 0.0, Vector2(0, 1), true, true, Vector2(6, 5), Vector2(12, 5))
	var pode := {"c1": 0.0}
	r.decidir(Vector2(0, -1), pode, true, Vector3(8, 0, 9))
	verdade(r.cortada(frente), "parede da frente da sala corta")
	verdade(not r.cortada(dentro), "parede de dentro com a porta fica de pé")
	r.decidir(Vector2(0, -1), pode, true, Vector3(9, 0, 2))
	verdade(r.cortada(dentro), "com o foco no cômodo de trás ela corta")
