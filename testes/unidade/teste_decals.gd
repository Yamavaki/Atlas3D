extends TesteBase
## Etapa 8B B7: decals soltos (Decals no núcleo, LotesDecals, modo Detalhes com o raio nas paredes).


func _dados() -> Dictionary:
	return {"formato": Receita.FORMATO, "versao": Receita.VERSAO, "grade": {"lado_m": 1.0}, "construcoes": []}


func teste_lugar_e_orientacao() -> void:
	var d := {"pos": [1, 2, 3], "normal": [0, 0, 1], "tamanho": 2.0, "giro": 90}
	var xf: Transform3D = Decals.xf(d, {})
	perto(xf.origin.z, 3.0 + Decals.AFASTAR, 1e-5, "afasta 1 cm da parede")
	verdade(xf.basis.z.normalized().is_equal_approx(Vector3(0, 0, 1)), "olha para a normal")
	perto(xf.basis.x.length(), 2.0, 1e-5, "tamanho 2 m")
	perto(absf(xf.basis.x.normalized().y), 1.0, 1e-4, "giro 90°: x virou vertical")
	var chao: Transform3D = Decals.xf({"pos": [0, 0, 0], "normal": [0, 1, 0]}, {})
	verdade(chao.basis.z.normalized().is_equal_approx(Vector3.UP), "no chão deitado")
	igual(Decals.xf({"preso_a": "f9"}, {}), null, "preso a forma que não existe: nada")
	igual(Decals.indice("runa"), 8, "quadro do atlas")


func teste_criar_preso_e_apagar() -> void:
	var dados := _dados()
	dados["formas"] = [{"id": "f1", "pos": [10, 0, 0], "giro": [0, 90, 0], "pecas": [{"id": "p1", "tipo": "caixa"}]}]
	var r := Decals.criar_varios(dados, [{"imagem": "musgo", "pos": Vector3(10.5, 0.5, 0), "normal": Vector3.RIGHT, "preso_a": "f1"},
		{"imagem": "sangue", "pos": Vector3(3, 0, 3), "normal": Vector3.UP, "cor": "#ff0000"}])
	igual(r.novos.size(), 2, "dois de uma vez")
	_aplicar(dados, r.ops)
	igual(dados.decals.size(), 2, "na receita")
	var d1 := Decals.achar(dados, String(r.novos[0]))
	igual(String(d1.preso_a), "f1", "preso à forma")
	perto(float(d1.pos[2]), 0.5, 1e-3, "pos no espaço da forma (girada)")
	dados.formas[0].pos = [20, 0, 0]
	var xf: Transform3D = Decals.xf(d1, Decals.xfs_das_formas(dados))
	perto(xf.origin.x, 20.5 + Decals.AFASTAR, 1e-3, "segue a forma")
	igual(Decals.perto(dados, Vector3(3, 0, 3), 0.5), [String(r.novos[1])], "perto")
	_aplicar(dados, Decals.apagar(dados, [r.novos[1]]).ops)
	igual(dados.decals.size(), 1, "apagou")
	verdade(Receita.validar(dados).erros.is_empty(), "receita válida: %s" % [Receita.validar(dados).erros])


func _aplicar(dados: Dictionary, ops: Array) -> bool:
	for op in ops:
		Operacoes.aplicar(dados, op, 1)
	return true


func teste_lotes_por_regiao() -> void:
	var dados := _dados()
	var lista: Array = []
	for i in 50:
		lista.append({"imagem": "folhas", "pos": Vector3(i * 2.0, 0, 0), "normal": Vector3.UP})
	_aplicar(dados, Decals.criar_varios(dados, lista).ops)
	var ld := LotesDecals.new()
	arvore.root.add_child(ld)
	ld.montar(dados)
	igual(ld.quantos(), 50, "todos")
	igual(ld.desenhos(), 4, "100 m em regiões de 32 m: 4 desenhos")
	_aplicar(dados, Decals.apagar(dados, [dados.decals[0].id]).ops)
	ld.atualizar(dados, ["dc1"])
	igual(ld.desenhos(), 4, "a região continua")
	igual(ld.quantos(), 49, "tirou um")
	ld.free()


## O modo Detalhes acerta o piso e a forma pelo triângulo, cola, tira e desfaz.
func teste_editor_detalhes() -> void:
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "res://mapas/sala_teste.json"
	arvore.root.add_child(cena)
	await arvore.process_frame
	await arvore.process_frame
	ed.trocar_modo("detalhes")
	var dt: FerramentaDetalhes = ed.get_node("Detalhes")
	verdade(dt.ativa(), "modo Detalhes")
	var a := dt.acertar(Vector3(5, 10, 5), Vector3.DOWN)
	verdade(not a.is_empty(), "acerta o piso da sala")
	verdade(String(a.get("camada", "")).begins_with("c1/"), "camada do andar: %s" % a.get("camada", ""))
	dt.giro_aleatorio = false
	dt.escolher_imagem("runa")
	var id := dt.colar(a)
	verdade(id != "", "colou")
	var d := Decals.achar(ed.dados, id)
	igual(String(d.imagem), "runa", "imagem")
	var cm := ed.construtor
	igual(cm.decals.quantos(), 1, "desenhado")
	# parede: raio de fora na direção da parede de x = 10,65
	var w := dt.acertar(Vector3(14, 1.2, 5), Vector3.LEFT)
	verdade(not w.is_empty() and absf((w.normal as Vector3).x) > 0.9, "acerta a parede de lado: %s" % [w])
	igual(dt.tirar(a), 1, "Ctrl tira")
	igual(cm.decals.quantos(), 0, "sumiu da tela")
	ed.desfazer()
	igual(cm.decals.quantos(), 1, "desfazer volta")
	var painel: PainelEditor = cena.get_node("PainelEditor")
	painel.atualizar()
	verdade(painel.secao_detalhes.serve(), "seção Detalhes")
	verdade((painel.secao_detalhes._botoes["runa"] as Button).button_pressed, "runa escolhida no painel")
	arvore.root.remove_child(cena)
	cena.free()
