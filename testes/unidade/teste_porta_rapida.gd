extends TesteBase
## Abrir porta no jogo troca só ela (Bloqueios.com_porta + Superficies.para), sem montar a receita de novo:
## o resultado tem que ser o mesmo de montar tudo com a porta aberta, e os Bloqueios antigos não mudam.

const SOBRADO := "res://mapas/sobrado_teste.json"


func teste_com_porta_igual_a_montar_de_novo() -> void:
	var d: Dictionary = Receita.ler(SOBRADO).dados
	var fechada := Bloqueios.da_receita(d, {})
	var aberta_cheia := Bloqueios.da_receita(d, {"b1": true})
	var aberta := fechada.com_porta("b1", true)
	verdade(aberta != null, "achou a porta")
	igual(fechada.com_porta("nao_existe", true), null, "porta que não existe: null")
	igual(aberta.segmentos.size(), aberta_cheia.segmentos.size(), "mesmos segmentos")
	var iguais := true
	for i in aberta.segmentos.size():
		var a: Dictionary = aberta.segmentos[i]
		var b: Dictionary = aberta_cheia.segmentos[i]
		if a.tipo != b.tipo or a.bloqueia != b.bloqueia or a.a != b.a or a.b != b.b:
			iguais = false
	verdade(iguais, "igual a montar tudo com a porta aberta")
	var mudou: Rect2 = aberta.get_meta("caixa_mudou")
	var c := mudou.get_center()
	# atravessar a porta: um passo perpendicular à folha
	var dir := (Vector2(1, 0) if mudou.size.y > mudou.size.x else Vector2(0, 1))
	verdade(fechada.cruza(c - dir, c + dir), "fechada barra")
	verdade(not aberta.cruza(c - dir, c + dir), "aberta deixa passar")
	verdade(fechada.cruza(c - dir, c + dir), "a antiga não mudou (quem lê noutro núcleo continua certo)")


func teste_superficies_passam_para_a_nova() -> void:
	var d: Dictionary = Receita.ler(SOBRADO).dados
	var g := Grade.new(1.0)
	var fechada := Bloqueios.da_receita(d, {})
	var aberta := fechada.com_porta("b1", true)
	var mudou: Rect2 = aberta.get_meta("caixa_mudou")
	var s := Caminho.superficies(fechada, g)
	var longe := g.casa_de(mudou.get_center()) + Vector2i(40, 40)
	s.chaos(longe)
	Caminho.trocar_bloqueios(fechada, aberta, mudou)
	var s2 := Caminho.superficies(aberta, g)
	verdade(not is_same(s, s2), "grade nova")
	verdade(is_same(s2.bl, aberta), "dos Bloqueios novos")
	var cheia := Superficies.de(Bloqueios.da_receita(d, {"b1": true}), g)
	var casa := g.casa_de(mudou.get_center())
	var iguais := true
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			var k := casa + Vector2i(dx, dz)
			for i in s2.chaos(k).size():
				var no := Vector3i(k.x, k.y, i)
				if s2.ligacoes(no).size() != cheia.ligacoes(no).size():
					iguais = false
	verdade(iguais, "ligações perto da porta iguais às de montar tudo")
