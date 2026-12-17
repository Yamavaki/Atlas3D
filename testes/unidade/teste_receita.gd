extends TesteBase
## Receita: texto estável, validação, caminhos, ids e migração da v1 (Prova 1).

const V1 := "res://testes/dados/sala_teste_v1.json"
const V2 := "res://mapas/sala_teste.json"


func teste_v1_migra_igual_ao_arquivo_v2() -> void:
	var r := Receita.ler(V1)
	igual(r.erros, [], "v1 lida sem erro")
	igual(int(r.dados.versao), 2, "virou v2")
	var esperado := FileAccess.get_file_as_string(V2)
	igual(Receita.para_texto(r.dados), esperado, "a migração gera exatamente mapas/sala_teste.json")


func teste_v2_reabre_igual() -> void:
	var texto := FileAccess.get_file_as_string(V2)
	var r := Receita.de_texto(texto)
	igual(r.erros, [], "v2 sem erros")
	igual(r.avisos, [], "v2 sem avisos")
	igual(Receita.para_texto(r.dados), texto, "ler e gravar não muda nenhum byte")
	var tmp := "user://teste_receita.json"
	igual(Receita.gravar(tmp, r.dados), OK)
	igual(FileAccess.get_file_as_string(tmp), texto, "gravar em arquivo e ler de volta")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))


func teste_migracao_mantem_medidas() -> void:
	var d: Dictionary = Receita.ler(V1).dados
	var g := Grade.de_receita(d)
	perto(g.lado_m, 1.5)
	var a: Dictionary = d.construcoes[0].andares[0]
	igual(a.nos.size(), 4)
	igual(a.trechos.size(), 4)
	perto(float(a.nos[2].p[0]), 10.65, 1e-9, "canto: 7 casas x 1,5 m + meia parede")
	perto(float(d.objetos[0].pos[0]), 5.25, 1e-9, "mesa no quadrado 3,5 = 5,25 m")
	igual(d.tokens_iniciais[0].casa, [2, 4], "Guerreiro na casa (2, 4)")
	igual(d.tokens_iniciais[1].casa, [4, 2], "Maga na casa (4, 2)")
	perto(float(d.luzes[0].pos[1]), 2.0, 1e-9, "altura da tocha virou y")


func teste_texto_estavel() -> void:
	var d := {"versao": 2, "formato": "mesa3d-cena", "z": 1.0, "a": [1.5, 2.0, 0.1 + 0.2], "b": {"y": true, "x": null}}
	var t := Receita.para_texto(d)
	verdade(t.begins_with("{\n\t\"formato\""), "formato vem primeiro")
	verdade(t.contains("[1.5, 2, 0.3]"), "números sem .0 e sem ruído: " + t)
	igual(Receita.para_texto(JSON.parse_string(t)), t, "ida e volta pelo JSON")
	var e: Dictionary = JSON.parse_string(t)
	igual(e.keys().size(), 5)


func teste_validacao() -> void:
	var d: Dictionary = Receita.ler(V2).dados
	igual(Receita.validar(d).erros, [])
	var ruim: Dictionary = d.duplicate(true)
	ruim.objetos[1].id = "o1"
	verdade(Receita.validar(ruim).erros.has("id repetido: o1"), "acha id repetido")
	ruim = d.duplicate(true)
	ruim.construcoes[0].andares[0].trechos[0].para = "n99"
	verdade(Receita.validar(ruim).erros.size() == 1, "acha trecho com nó que não existe")
	ruim = d.duplicate(true)
	ruim.objetos.append({"modelo": "x"})
	verdade(not Receita.validar(ruim).erros.is_empty(), "acha item sem id")
	ruim = d.duplicate(true)
	ruim.grade.lado_m = 0
	verdade(not Receita.validar(ruim).erros.is_empty(), "grade sem tamanho")
	igual(Receita.validar(Receita.nova()).erros, [], "cena nova é válida")


func teste_campos_desconhecidos_ficam() -> void:
	var d: Dictionary = Receita.ler(V2).dados
	d["coisa_do_futuro"] = {"x": 1}
	d.objetos[0]["brilho"] = 3
	var de_volta: Dictionary = Receita.de_texto(Receita.para_texto(d)).dados
	igual(int(de_volta.coisa_do_futuro.x), 1)
	igual(int(de_volta.objetos[0].brilho), 3)


func teste_caminhos_e_ids() -> void:
	var d: Dictionary = Receita.ler(V2).dados
	var t = Receita.resolver(d, ["construcoes", "c1", "andares", "a0", "trechos", "t2"])
	igual(t.de, "n2")
	igual(Receita.resolver(d, ["construcoes", "c9"]), null)
	verdade(Receita.ids(d).has("k2"))
	igual(Receita.novo_id(d, "o"), "o8")
	igual(Receita.novo_id(d, "t"), "t5")


func teste_formatos_errados() -> void:
	verdade(not Receita.de_texto("{ isso não é json").erros.is_empty())
	verdade(not Receita.de_texto("[1, 2]").erros.is_empty())
	verdade(not Receita.de_texto("{\"formato\": \"outro\"}").erros.is_empty())
	verdade(not Receita.de_texto("{\"formato\": \"mesa3d-cena\", \"versao\": 99}").erros.is_empty(), "versão do futuro")
	verdade(not Receita.ler("res://nao_existe.json").erros.is_empty())
