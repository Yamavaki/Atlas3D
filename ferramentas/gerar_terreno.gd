extends SceneTree
## Grava o mapa de teste da Etapa 7 em res://mapas/terreno_teste.json: 128 × 128 m de relevo acidentado,
## um lago, um rio, pintura em camadas (terra no caminho, pedra nas encostas, areia na beira d'água) e uma
## casa num platô aplanado e outra torta (17°) na encosta, com fundação. Montado com as mesmas funções do editor.
##   godot --headless --path . -s res://ferramentas/gerar_terreno.gd


func _initialize() -> void:
	var dados := Receita.nova("Terreno de teste", 1.0)
	dados.nome = "Etapa 7 - terreno"
	var exemplo := Receita.ler("res://mapas/sobrado_teste.json")
	if exemplo.erros.is_empty():
		dados.materiais = exemplo.dados.get("materiais", {}).duplicate(true)
	var h := Historico.new(dados)
	_faz(h, EdicaoTerreno.gerar(dados, "acidentado", Rect2(0, 0, 128, 128), {"semente": 11, "amplitude_m": 7.0, "escala_m": 45.0}))
	h.exec([Operacoes.muda(dados, ["terreno"], {"area_m": [0, 0, 128, 128]})], "área")
	_faz(h, EdicaoTerreno.nova_camada(dados, "Areia", "areia"))
	_faz(h, EdicaoTerreno.lago(dados, _circulo(Vector2(90, 34), 13.0), 1.8))
	_faz(h, EdicaoTerreno.rio(dados, PackedVector2Array([Vector2(0, 92), Vector2(30, 86), Vector2(58, 98), Vector2(90, 90), Vector2(128, 104)]), 5.0, 1.4))
	# casa num platô
	var casa := PackedVector2Array([Vector2(36, 40), Vector2(48, 40), Vector2(48, 50), Vector2(36, 50)])
	var t := Terreno.de(dados)
	var alt := t.altura_em(Vector2(42, 45))
	_faz(h, EdicaoTerreno.aplanar(dados, casa, alt - 0.03, 4.0))  # um pouco abaixo do piso (sem briga de profundidade)
	var r := EdicaoParedes.sala(dados, [], Vector2(36, 40), Vector2(48, 50), {})
	h.exec(r.ops, r.nome)
	h.exec([Operacoes.muda(dados, r.andar.slice(0, 2), {"pos": [0, snappedf(alt, 0.01), 0]})], "base")
	# casa torta (17°) na encosta, só assentada: a fundação aparece sozinha onde o chão desce
	var r2 := EdicaoParedes.sala(dados, [], Vector2(62, 54), Vector2(70, 60), {})
	h.exec(r2.ops, r2.nome)
	var id2 := String(r2.andar[1])
	_faz(h, Construcoes.mudar_lugar(dados, id2, {"giro": 17.0}))
	_faz(h, Construcoes.assentar(dados, id2))
	# pintura: pedra nas encostas, areia na beira d'água, terra num caminho até a casa
	t = Terreno.de(dados)
	var areia := String(t.camadas[3].id)
	var pedra := String(t.camadas[2].id)
	var terra := String(t.camadas[1].id)
	for j in range(0, 129, 3):
		for i in range(0, 129, 3):
			var p := Vector2(i, j)
			if t.inclinacao_em(p) > 24.0:
				_faz(h, EdicaoTerreno.pintar(dados, pedra, p, 2.5, 0.8))
	for a in t.aguas:
		var pts: Array = a.get("contorno", a.get("linha", []))
		for q in pts:
			_faz(h, EdicaoTerreno.pintar(dados, areia, Vector2(q[0], q[1]), 6.0, 0.9))
	for k in 40:
		_faz(h, EdicaoTerreno.pintar(dados, terra, Vector2(42, 50).lerp(Vector2(30, 88), k / 39.0), 1.8, 0.7))
	var erros: Array = Receita.validar(dados).erros
	if not erros.is_empty():
		push_error(str(erros))
	Receita.gravar("res://mapas/terreno_teste.json", dados)
	print("gravado: %d blocos, %d águas" % [dados.terreno.blocos.size(), dados.terreno.aguas.size()])
	quit()


func _faz(h: Historico, r: Dictionary) -> void:
	if not r.get("ops", []).is_empty():
		h.exec(r.ops, String(r.get("nome", "")))


func _circulo(c: Vector2, raio: float) -> PackedVector2Array:
	var P := PackedVector2Array()
	for i in 20:
		P.append(c + Vector2.from_angle(TAU * i / 20.0) * raio * (1.0 + 0.15 * sin(i * 1.7)))
	return P
