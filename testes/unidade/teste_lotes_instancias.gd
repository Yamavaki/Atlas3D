extends TesteBase
## Portas e vidros em lote (LotesInstancias): a caixa desenhada segue a folha (porta abre, andar cortado
## some) e cada região junta as folhas de todas as casas num desenho por material.

const SOBRADO := "res://mapas/sobrado_teste.json"


func _montar() -> ConstrutorMapa:
	var cm := ConstrutorMapa.new()
	cm.receita = ""
	arvore.root.add_child(cm)
	cm.estado = EstadoMesa.new()
	var d: Dictionary = Receita.ler(SOBRADO).dados
	cm.estado.sincronizar(d)
	cm.montar(d)
	cm.folhas_lote.atualizar()
	return cm


## O item do lote que desenha a folha da abertura id.
func _item(cm: ConstrutorMapa, id: String) -> Dictionary:
	var lista: Array = cm.folhas_lote._de_folha.get(id, [])
	return lista[0] if not lista.is_empty() else {}


func teste_folhas_viram_lote_e_seguem_a_porta() -> void:
	var cm := _montar()
	var it := _item(cm, "b1")
	verdade(not it.is_empty(), "a porta b1 está num lote")
	igual((it.mi as MeshInstance3D).layers, 0, "a malha da folha não desenha sozinha")
	# (sem placa de vídeo o servidor não guarda a MultiMesh: confere-se a conta que vai para ela)
	verdade(it.has("mm") and (it.mm as MultiMesh).instance_count > int(it.i), "tem lugar na MultiMesh do lote")
	var antes := LotesInstancias._xf(it)
	perto(antes.origin.distance_to((it.mi as MeshInstance3D).global_position), 0.0, 1e-4, "desenho no lugar da folha")
	cm.estado.abrir_porta("b1", true)
	await arvore.create_timer(ConstrutorMapa.TEMPO_PORTA + 0.15).timeout
	cm.folhas_lote.atualizar()
	var depois := LotesInstancias._xf(it)
	verdade(not depois.basis.is_equal_approx(antes.basis), "porta aberta: a caixa girou junto")
	verdade(cm.folhas_lote.desenhos() < cm._folhas.size(), "menos desenhos que folhas")
	cm.queue_free()


func teste_andar_cortado_some_do_lote() -> void:
	var cm := _montar()
	var it := _item(cm, "b4")  # porta do andar de cima (cota 3)
	verdade(not it.is_empty(), "porta de cima num lote")
	cm.corte_m = 1.0
	cm._reaplicar_cortes()
	cm.folhas_lote.atualizar()
	var xf := LotesInstancias._xf(it)
	verdade(xf.basis.get_scale().is_zero_approx(), "andar de cima cortado: a folha some")
	cm.corte_m = 100.0
	cm._reaplicar_cortes()
	cm.folhas_lote.atualizar()
	xf = LotesInstancias._xf(it)
	verdade(not xf.basis.get_scale().is_zero_approx(), "corte tirado: volta")
	cm.queue_free()


## A chama da tocha (como os objetos) não tapa a visão do token: o lote dela fica na camada que só a
## câmera do jogo desenha; a porta continua na camada do mundo (porta fechada tapa).
func teste_objeto_e_chama_nao_tapam_o_olho() -> void:
	var cm := ConstrutorMapa.new()
	cm.receita = ""
	arvore.root.add_child(cm)
	cm.estado = EstadoMesa.new()
	var d: Dictionary = Receita.ler(SOBRADO).dados
	d["luzes"] = [{"id": "l1", "tipo": "tocha", "pos": [2, 2, 2]}]
	cm.estado.sincronizar(d)
	cm.montar(d)
	cm.folhas_lote.atualizar()
	var chama := _item(cm, "l1")
	verdade(not chama.is_empty(), "a chama está num lote")
	var porta := _item(cm, "b1")
	var camadas := {}
	for k in cm.folhas_lote._lotes:
		var lote: Dictionary = cm.folhas_lote._lotes[k]
		for it in lote.itens:
			camadas[it.folha] = (lote.no as MultiMeshInstance3D).layers
	igual(camadas.get("l1"), OlhoVisao.CAMADA_OBJETOS, "lote da chama: só a câmera do jogo")
	igual(camadas.get("b1"), 1, "lote da porta: o olho vê (tapa)")
	verdade(OlhoVisao.VISTO_PELO_OLHO & OlhoVisao.CAMADA_OBJETOS == 0, "as câmeras do olho não desenham objetos")
	verdade(not porta.is_empty(), "porta no lote")
	cm.queue_free()
