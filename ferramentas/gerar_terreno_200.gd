extends SceneTree
## Mapa grande da Etapa 7 (critério de pronto): res://mapas/terreno_200.json, 200 × 200 m de relevo, rio, lago,
## pintura em camadas e casas em alturas diferentes (uma num platô aplanado, uma torta 17° na encosta com
## fundação, um sobrado de dois andares), cada uma com porta (vão) para o token entrar do terreno.
##   godot --headless --path . -s res://ferramentas/gerar_terreno_200.gd


func _initialize() -> void:
	var dados := Receita.nova("Terreno 200", 1.0)
	dados.nome = "Etapa 7 - mapa 200 x 200"
	var exemplo := Receita.ler("res://mapas/sobrado_teste.json")
	if exemplo.erros.is_empty():
		dados.materiais = exemplo.dados.get("materiais", {}).duplicate(true)
	var h := Historico.new(dados)
	var area := Rect2(0, 0, 200, 200)
	_faz(h, EdicaoTerreno.gerar(dados, "acidentado", area, {"semente": 7, "amplitude_m": 9.0, "escala_m": 60.0}))
	h.exec([Operacoes.muda(dados, ["terreno"], {"area_m": [0, 0, 200, 200]})], "área")
	_faz(h, EdicaoTerreno.nova_camada(dados, "Areia", "areia"))
	_faz(h, EdicaoTerreno.lago(dados, _circulo(Vector2(150, 50), 18.0), 2.0))
	_faz(h, EdicaoTerreno.rio(dados, PackedVector2Array([Vector2(0, 140), Vector2(50, 132), Vector2(95, 150), Vector2(140, 138), Vector2(200, 160)]), 6.0, 1.6))
	# casa 1: platô aplanado
	var c1 := _casa(h, dados, Vector2(60, 60), Vector2(72, 70))
	_faz(h, Construcoes.mudar_lugar(dados, c1, {"base_m": snappedf(Terreno.de(dados).altura_em(Vector2(66, 65)), 0.01)}))
	_faz(h, Construcoes.aplanar_embaixo(dados, c1))
	# casa 2: torta, só assentada (fundação)
	var c2 := _casa(h, dados, Vector2(100, 80), Vector2(108, 86))
	_faz(h, Construcoes.mudar_lugar(dados, c2, {"giro": 17.0}))
	_faz(h, Construcoes.assentar(dados, c2))
	# casa 3: sobrado (dois andares) num platô
	var c3 := _casa(h, dados, Vector2(40, 100), Vector2(50, 108))
	_faz(h, Construcoes.mudar_lugar(dados, c3, {"base_m": snappedf(Terreno.de(dados).altura_em(Vector2(45, 104)) + 0.3, 0.01)}))
	_faz(h, Construcoes.aplanar_embaixo(dados, c3))
	var cam: Array = ["construcoes", c3, "andares", String(Receita.resolver(dados, ["construcoes", c3]).andares[0].id)]
	var r := EdicaoAndares.novo(dados, cam, true)
	_faz(h, r)
	for id in [c1, c2, c3]:
		_faz(h, EdicaoTelhado.automatico(dados, ["construcoes", id, "andares", String(Receita.resolver(dados, ["construcoes", id]).andares[0].id)]))
	# pintura: pedra nas encostas, areia na beira d'água, terra num caminho entre as casas
	var t := Terreno.de(dados)
	var areia := String(t.camadas[3].id)
	var pedra := String(t.camadas[2].id)
	var terra := String(t.camadas[1].id)
	for j in range(0, 201, 3):
		for i in range(0, 201, 3):
			if t.inclinacao_em(Vector2(i, j)) > 24.0:
				_faz(h, EdicaoTerreno.pintar(dados, pedra, Vector2(i, j), 2.5, 0.8))
	for a in t.aguas:
		for q in a.get("contorno", a.get("linha", [])):
			_faz(h, EdicaoTerreno.pintar(dados, areia, Vector2(q[0], q[1]), 7.0, 0.9))
	for par in [[Vector2(66, 72), Vector2(104, 80)], [Vector2(66, 72), Vector2(45, 98)]]:
		for k in 40:
			_faz(h, EdicaoTerreno.pintar(dados, terra, par[0].lerp(par[1], k / 39.0), 1.8, 0.7))
	var erros: Array = Receita.validar(dados).erros
	if not erros.is_empty():
		push_error(str(erros))
	Receita.gravar("res://mapas/terreno_200.json", dados)
	print("gravado: %d blocos, %d águas, %d casas" % [dados.terreno.blocos.size(), dados.terreno.aguas.size(), dados.construcoes.size()])
	for c in dados.construcoes:
		print("  %s base %.2f giro %s" % [c.nome, float(c.pos[1]), c.get("giro", 0)])
	quit()


## Sala nova (casa nova) com um vão de 2 m no meio da parede de baixo. Devolve o id da casa.
func _casa(h: Historico, dados: Dictionary, a: Vector2, b: Vector2) -> String:
	var r := EdicaoParedes.sala(dados, [], a, b, {})
	h.exec(r.ops, r.nome)
	var cam: Array = r.andar
	var A: Dictionary = Receita.resolver(dados, cam)
	var nos := Planta.pontos(A)
	for t in A.trechos:
		var p: Vector2 = nos[String(t.de)]
		var q: Vector2 = nos[String(t.para)]
		if absf(p.y - b.y) < 0.01 and absf(q.y - b.y) < 0.01:
			var meio := (a.x + b.x) * 0.5
			_faz(h, EdicaoParedes.por_abertura(dados, cam, String(t.id), absf(meio - p.x), "vao", {"largura_m": 2.0}))
			break
	return String(cam[1])


func _faz(h: Historico, r: Dictionary) -> void:
	if not r.get("ops", []).is_empty():
		h.exec(r.ops, String(r.get("nome", "")))


func _circulo(c: Vector2, raio: float) -> PackedVector2Array:
	var P := PackedVector2Array()
	for i in 24:
		P.append(c + Vector2.from_angle(TAU * i / 24.0) * raio * (1.0 + 0.15 * sin(i * 1.7)))
	return P
