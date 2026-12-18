extends TesteBase
## RaioCasas: a casa que o raio do mouse acerta primeiro (parede de cima de um sobrado, não a casa de trás).


func teste_parede_de_cima_acha_o_sobrado() -> void:
	var dados: Dictionary = Receita.ler("res://mapas/cidade_estresse.json").dados
	var rc := RaioCasas.de(dados)
	var alto := {}
	for c in dados.construcoes:
		if c.andares.size() >= 3:
			alto = c
			break
	verdade(not alto.is_empty(), "a cidade tem casa de 3 andares")
	var caixa := Construcoes.caixa(alto, 0.0)
	var base := Construcoes.base(alto)
	# mira o meio da fachada de baixo (z menor) a 7 m de altura, vindo de longe e de cima, de frente
	var alvo := Vector3(caixa.get_center().x, base + 7.0, caixa.position.y + 0.3)
	var o := alvo + Vector3(0, 12, -20)
	var r := rc.casa(o, (alvo - o).normalized())
	igual(String(r.get("id", "")), String(alto.id), "o raio na parede de cima acha a casa dela")
	# o mesmo raio, cortado no plano do chão, cai atrás da fachada (o jeito antigo errava a casa)
	var d := (alvo - o).normalized()
	var chao := o + d * ((base - o.y) / d.y)
	verdade(chao.z > caixa.position.y + 3.0, "o plano do chão cai bem para dentro/atrás da casa")
	# para o céu: nada
	verdade(rc.casa(o, Vector3.UP).is_empty(), "raio para cima não acha casa")
	verdade(not rc.cruzadas(o, (alvo - o).normalized()).is_empty(), "cruzadas inclui a casa")
