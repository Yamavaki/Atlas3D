extends SceneTree
## Grava a vitrine de telhados da Etapa 5 em res://mapas/telhados_teste.json: casas em L, T, U, cruz e com
## pátio, cada uma com o telhado automático, mais uma torre com cone, uma capela com duas águas e uma
## casa com mansarda (alas mudadas à mão). Montadas com as mesmas funções do editor.
##   godot --headless --path . -s res://ferramentas/gerar_telhados.gd


func _initialize() -> void:
	var dados := Receita.nova("Telhados de teste", 1.0)
	dados.nome = "Etapa 5 - vitrine de telhados"
	var exemplo := Receita.ler("res://mapas/sobrado_teste.json")
	if exemplo.erros.is_empty():
		dados.materiais = exemplo.dados.get("materiais", {}).duplicate(true)
	var h := Historico.new(dados)
	var casas := {
		"L": [[0, 0, 10, 6], [0, 6, 4, 12]],
		"T": [[14, 0, 26, 4], [18, 4, 22, 10]],
		"U": [[30, 0, 42, 4], [30, 4, 34, 10], [38, 4, 42, 10]],
		"cruz": [[4, 16, 8, 20], [0, 20, 12, 24], [4, 24, 8, 28]],
		"patio": [[16, 16, 28, 19], [16, 25, 28, 28], [16, 19, 19, 25], [25, 19, 28, 25]],
		"capela": [[32, 16, 38, 28]],
		"mansarda": [[0, 32, 8, 40]],
		"torre": [[14, 32, 18, 36]],
	}
	var cams := {}
	for nome in casas:
		var cam: Array = []
		for r in casas[nome]:
			var res := EdicaoParedes.sala(dados, cam, Vector2(r[0], r[1]), Vector2(r[2], r[3]))
			h.exec(res.ops, res.nome)
			if cam.is_empty():
				cam = res.andar
		cams[nome] = cam
	var p := EdicaoTelhado.alternar_descoberto(dados, cams.patio, Vector2(22, 22))
	h.exec(p.ops, p.nome)
	for nome in cams:
		var r := EdicaoTelhado.automatico(dados, cams[nome])
		h.exec(r.ops, r.nome)
	# ajustes à mão por ala: capela de duas águas bem inclinada, mansarda, torre com cone alto
	_ala(h, dados, cams.capela, {"tipo": "duas", "inclinacao_graus": 50.0})
	_ala(h, dados, cams.mansarda, {"tipo": "mansarda", "inclinacao_graus": 70.0})
	var c_torre: Dictionary = Receita.resolver(dados, cams.torre.slice(0, 2))
	var oito: Array = []
	for i in 12:
		var ang := TAU * i / 12.0
		oito.append([snappedf(16 + 2.4 * cos(ang), 0.0001), snappedf(34 + 2.4 * sin(ang), 0.0001)])
	_ala(h, dados, cams.torre, {"tipo": "cone", "inclinacao_graus": 75.0, "contorno": oito, "beiral_m": 0.3})
	h.exec(EdicaoAndares.mudar(dados, cams.torre, {"pe_direito_m": 6.0}).ops, "torre alta")
	# a base da ala acompanha o pé-direito novo
	_ala(h, dados, cams.torre, {"base_m": 6.0})
	print("torre: ", c_torre.telhados[0].alas.size(), " ala")
	var err := Receita.gravar("res://mapas/telhados_teste.json", dados)
	print("telhados_teste.json: ", "ok" if err == OK else "erro %d" % err, " · ", Receita.validar(dados).erros)
	quit()


func _ala(h: Historico, dados: Dictionary, cam: Array, campos: Dictionary) -> void:
	var c: Dictionary = Receita.resolver(dados, cam.slice(0, 2))
	var t: Dictionary = c.telhados[0]
	var r := EdicaoTelhado.mudar_ala(dados, cam, String(t.id), String(t.alas[0].id), campos)
	h.exec(r.ops, r.nome)
