extends TesteBase
## Pincel de espalhar (Etapa 8, A5): enche até a densidade sem amontoar, respeita a distância, evita casa e
## água, apaga, desfaz, guarda compacto e desenha em MultiMesh por bloco.

const ARQ := "user://teste_espalhar.json"
const OPC := {"assets": [{"id": "tufo_grama", "peso": 3}, {"id": "flores", "peso": 1}], "densidade": 2.0, "distancia": 0.3}


func _contar(dados: Dictionary) -> int:
	return Espalhar.contar(dados)


func _aplicar(dados: Dictionary, r: Dictionary) -> void:
	Historico.new(dados).exec(r.ops, r.nome)


func teste_enche_sem_amontoar() -> void:
	var d := Receita.nova("Espalhar", 1.0)
	var r := Espalhar.pincel(d, Vector2(10, 10), 3.0, OPC)
	verdade(not r.is_empty(), "espalhou")
	_aplicar(d, r)
	var n := _contar(d)
	verdade(n > 40 and n <= roundi(PI * 9.0 * 2.0), "perto da densidade (%d)" % n)
	var r2 := Espalhar.pincel(d, Vector2(10, 10), 3.0, OPC)
	verdade(r2.is_empty() or r2.ops.size() <= 1, "passar de novo não amontoa")
	var lista: Array = []
	for e in d.espalhados:
		lista.append_array(Espalhar.itens(e))
	var minimo := INF
	for i in lista.size():
		verdade(lista[i].pos.distance_to(Vector2(10, 10)) <= 3.01, "dentro do pincel")
		verdade(lista[i].asset in ["tufo_grama", "flores"], "asset do pincel")
		for j in range(i + 1, lista.size()):
			minimo = minf(minimo, lista[i].pos.distance_to(lista[j].pos))
	verdade(minimo >= 0.29, "distância mínima (%.2f)" % minimo)


func teste_blocos_apagar_e_desfazer() -> void:
	var d := Receita.nova("Espalhar", 1.0)
	var h := Historico.new(d)
	var r := Espalhar.pincel(d, Vector2(32, 32), 4.0, OPC)  # no canto de 4 blocos
	h.exec(r.ops, r.nome)
	igual(d.espalhados.size(), 4, "um item por bloco de 32 m")
	var n := _contar(d)
	var a := Espalhar.apagar(d, Vector2(30, 30), 2.0)
	h.exec(a.ops, a.nome)
	verdade(_contar(d) < n, "a borracha tirou")
	for e in d.espalhados:
		for it in Espalhar.itens(e):
			verdade(it.pos.distance_to(Vector2(30, 30)) > 2.0, "nada sobra no círculo")
	var so := Espalhar.apagar(d, Vector2(32, 32), 10.0, ["flores"])
	h.exec(so.ops, so.nome)
	for e in d.espalhados:
		igual(e.assets, ["tufo_grama"], "só as flores saíram (lista do bloco enxuta)")
	h.desfazer()
	h.desfazer()
	igual(_contar(d), n, "desfazer volta tudo")
	var tudo := Espalhar.apagar(d, Vector2(32, 32), 10.0)
	h.exec(tudo.ops, tudo.nome)
	igual(d.espalhados.size(), 0, "bloco vazio sai da receita")
	verdade((Receita.validar(d).erros as Array).is_empty(), "receita válida")


func teste_evita_casa_e_agua() -> void:
	var d := Receita.nova("Espalhar", 1.0)
	var rs := EdicaoParedes.sala(d, [], Vector2(4, 4), Vector2(10, 8))
	_aplicar(d, rs)
	var casas := RaioCasas.de(d)
	var r := Espalhar.pincel(d, Vector2(7, 6), 6.0, OPC, FerramentaEspalhar._evitar.bind(casas, null))
	_aplicar(d, r)
	var fora := 0
	for e in d.espalhados:
		for it in Espalhar.itens(e):
			verdade(casas.dentro(it.pos) == "", "nada dentro da casa")
			fora += 1
	verdade(fora > 20, "espalhou em volta (%d)" % fora)


func teste_desenho_e_editor() -> void:
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	var d := Receita.nova("Espalhar", 1.0)
	Receita.gravar(ARQ, d)
	ed.arquivo = ARQ
	arvore.root.add_child(cena)
	ed.abrir()
	await arvore.process_frame
	ed.trocar_modo("espalhar")
	igual(EditorCena.espaco_de("espalhar"), "decorar", "no espaço Decorar")
	var f: FerramentaEspalhar = ed.get_node("Espalhar")
	f.alternar_asset("tufo_grama")
	f.alternar_asset("pedra_baixa")
	igual(f.assets.size(), 2, "dois assets no pincel")
	f.raio = 3.0
	f.comecar_traco(Vector2(5, 5))
	f.tocar(Vector2(7, 5))
	f.fim_traco()
	var lotes: LotesEspalhados = ed.construtor.espalhados
	verdade(lotes.desenhos() >= 2, "uma MultiMesh por asset (%d)" % lotes.desenhos())
	var n := 0
	for mmi in lotes.find_children("*", "MultiMeshInstance3D", true, false):
		n += (mmi as MultiMeshInstance3D).multimesh.instance_count
	verdade(n > 0 and n >= _contar(ed.dados), "instâncias desenhadas")
	ed.desfazer()
	igual(_contar(ed.dados), 0, "a pincelada inteira é um passo do Desfazer")
	await arvore.process_frame
	igual(lotes.desenhos(), 0, "desfazer tira o desenho")
	f.alternar_asset("pedra_baixa")
	igual(f.assets.size(), 1, "clicar de novo tira do pincel")
	arvore.root.remove_child(cena)
	cena.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ARQ))
