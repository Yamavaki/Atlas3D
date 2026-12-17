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
	for mi in cm.find_children("Paredes*", "MeshInstance3D", true, false):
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
