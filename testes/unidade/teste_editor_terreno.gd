extends TesteBase
## Etapa 7.5: modo Terreno do editor (pincel em passos do Desfazer, pintura por camada, água, gerador, painel).

const ARQ := "user://teste_editor_terreno.json"


func _abrir() -> Node:
	if FileAccess.file_exists(ARQ):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ARQ))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = ARQ
	arvore.root.add_child(cena)
	ed.abrir()
	ed.trocar_modo("terreno")
	return cena


func teste_pincelada_e_um_passo() -> void:
	var cena := _abrir()
	var ed: EditorCena = cena.get_node("Editor")
	var ft: FerramentaTerreno = cena.get_node("Terreno")
	verdade(ft.ativa(), "modo Terreno")
	ft.ferramenta = "subir"
	ft.raio = 3.0
	ft.forca = 1.0
	ft.comecar_traco(Vector2(10, 10))
	for k in 6:
		ft.tocar(Vector2(10 + k * 2.0, 10))  # anda e passa para o bloco vizinho (x >= 16)
	ft.fim_traco()
	var t := Terreno.de(ed.dados)
	verdade(t.altura_em(Vector2(10, 10)) > 0.4, "subiu no começo")
	verdade(t.altura_em(Vector2(20, 10)) > 0.4, "e no fim (outro bloco)")
	ft.comecar_traco(Vector2(40, 40))
	ft.fim_traco()
	ed.historico.desfazer()
	perto(Terreno.de(ed.dados).altura_em(Vector2(40, 40)), 0.0, 1e-6, "desfaz só a segunda pincelada")
	verdade(Terreno.de(ed.dados).altura_em(Vector2(20, 10)) > 0.4, "a primeira fica")
	ed.historico.desfazer()
	perto(Terreno.de(ed.dados).altura_em(Vector2(20, 10)), 0.0, 1e-6, "a primeira pincelada inteira é um passo")
	perto(Terreno.de(ed.dados).altura_em(Vector2(10, 10)), 0.0, 1e-6, "inclusive o começo")
	arvore.root.remove_child(cena)
	cena.free()


func teste_pintar_camadas_e_painel() -> void:
	var cena := _abrir()
	var ed: EditorCena = cena.get_node("Editor")
	var ft: FerramentaTerreno = cena.get_node("Terreno")
	var painel: SecaoTerreno = (cena.get_node("PainelEditor") as PainelEditor).terreno
	ed.trocar_modo("terreno")
	ft.ferramenta = "pintar"
	ft.camada = "cm2"
	ft.raio = 3.0
	ft.forca = 1.0
	ft.comecar_traco(Vector2(5, 5))
	ft.fim_traco()
	igual(Terreno.de(ed.dados).camada_visivel(5, 5), "cm2", "pintou a terra")
	painel.atualizar()
	igual(painel._lista.get_child_count(), 3, "três camadas no painel")
	painel._mudar("cm2", {"cor": "#a07050"})
	igual(String(Terreno.de(ed.dados).camadas[1].get("cor", "")), "#a07050", "cor pelo painel")
	var cores := MalhaTerreno.cores_da_camada(Terreno.de(ed.dados).camadas[1])
	verdade((cores[0] as Color).is_equal_approx(Color("#a07050")), "cor escolhida é a cor que aparece")
	verdade(not (cores[1] as Color).is_equal_approx(cores[0]), "a segunda cor acompanha, diferente")
	painel._mudar("cm2", {"cor": null, "cor2": null})
	verdade(not Terreno.de(ed.dados).camadas[1].has("cor"), "volta à cor do material")
	painel._usar_camada("cm3")
	igual(ft.camada, "cm3", "escolher camada no painel")
	var antes: int = Terreno.de(ed.dados).camadas.size()
	painel._nova.pressed.emit()
	igual(Terreno.de(ed.dados).camadas.size(), antes + 1, "+ Camada")
	painel.atualizar()
	igual(painel._lista.get_child_count(), antes + 1, "linha nova no painel")
	arvore.root.remove_child(cena)
	cena.free()


func teste_lago_rio_e_gerar() -> void:
	var cena := _abrir()
	var ed: EditorCena = cena.get_node("Editor")
	var ft: FerramentaTerreno = cena.get_node("Terreno")
	verdade(ft.gerar("acidentado", Rect2(0, 0, 64, 64), {"semente": 3, "amplitude_m": 4.0, "escala_m": 30.0}), "gerou")
	igual(ed.dados.terreno.area_m, [0.0, 0.0, 64.0, 64.0], "área do mapa")
	ft.ferramenta = "lago"
	for p in [Vector2(20, 20), Vector2(30, 20), Vector2(30, 30), Vector2(20, 30)]:
		ft.pontos.append(p)
	verdade(ft.fechar_agua(), "lago")
	ft.ferramenta = "rio"
	ft.pontos.append(Vector2(0, 50))
	ft.pontos.append(Vector2(64, 52))
	verdade(ft.fechar_agua(), "rio")
	igual(ed.dados.terreno.aguas.size(), 2, "duas águas")
	verdade(ft.tirar_agua(Vector2(25, 25)), "tira o lago clicando nele")
	igual(ed.dados.terreno.aguas.size(), 1, "sobrou o rio")
	arvore.root.remove_child(cena)
	cena.free()
