extends TesteBase
## Assets modulares (Etapa 8, A7): o jeito (ponta, reta, canto, curva, T, cruz) e o giro saem dos vizinhos.

func _por(d: Dictionary, asset: String, casas: Array, curvo := false) -> void:
	var h := Historico.new(d)
	for c: Vector2i in casas:
		var opc := {"escala": Vector3(1.5, 1.0, 1.5), "curvo": curvo}
		var r := EdicaoObjetos.colocar(d, asset, Vector3((c.x + 0.5) * 1.5, 0, (c.y + 0.5) * 1.5), opc)
		h.exec(r.ops, r.nome)


func _jeitos(d: Dictionary) -> Dictionary:
	var g := Grade.de_receita(d)
	var r := Modulares.resolver(d, g)
	var saida := {}
	for o in d.objetos:
		var p: Array = o.pos
		var c := g.casa_de(Vector2(float(p[0]), float(p[2])))
		saida[c] = "%s %d" % [r[o.id].jeito, int(r[o.id].giro)]
	return saida


func teste_jeito_pelos_lados() -> void:
	igual(Modulares.jeito([]), {"jeito": "solo", "giro": 0}, "sozinha")
	igual(Modulares.jeito([90]), {"jeito": "ponta", "giro": 90}, "ponta para o vizinho")
	igual(Modulares.jeito([90, 270]).jeito, "reta", "reta")
	igual(int(Modulares.jeito([270, 90]).giro), 90, "reta no eixo z")
	igual(Modulares.jeito([0, 270]), {"jeito": "canto", "giro": 0}, "canto +X e +Z")
	igual(Modulares.jeito([0, 90]), {"jeito": "canto", "giro": 90}, "canto +X e -Z")
	igual(Modulares.jeito([0, 90], true).jeito, "curva", "curvo")
	igual(Modulares.jeito([0, 90, 180]), {"jeito": "t", "giro": 180}, "T sem o +Z")
	igual(Modulares.jeito([0, 90, 180, 270]).jeito, "cruz", "cruz")
	# o giro leva os braços da peça (canto: +X e +Z) aos lados certos
	var b := Basis(Vector3.UP, deg_to_rad(90.0))
	verdade((b * Vector3.RIGHT).is_equal_approx(Vector3(0, 0, -1)), "90° leva +X a -Z")
	verdade((b * Vector3.BACK).is_equal_approx(Vector3.RIGHT), "e +Z a +X")


func teste_balcao_em_l() -> void:
	var d := Receita.nova("Balcão", 1.5)
	_por(d, "balcao_mod", [Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2), Vector2i(4, 3), Vector2i(4, 4)])
	var j := _jeitos(d)
	igual(j[Vector2i(2, 2)], "ponta 0", "ponta virada para a direita")
	igual(j[Vector2i(3, 2)], "reta 0", "reta")
	igual(j[Vector2i(4, 2)], "canto 270", "canto -X e +Z")
	igual(j[Vector2i(4, 3)], "reta 90", "reta em z")
	igual(j[Vector2i(4, 4)], "ponta 90", "ponta para -Z")
	var r := Modulares.resolver(d, Grade.de_receita(d))
	var o_canto := ""
	for o in d.objetos:
		if Grade.de_receita(d).casa_de(Vector2(float(o.pos[0]), float(o.pos[2]))) == Vector2i(4, 2):
			o_canto = o.id
	igual(r[o_canto].asset, "balcao_mod_canto", "a peça do canto")
	verdade(Bloqueios.da_receita(d).cruza(Vector2(5.25, 5.25), Vector2(8.25, 5.25)), "barra o token")
	var dc := Receita.nova("Curvo", 1.5)
	_por(dc, "cerca", [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)], true)
	igual(_jeitos(dc)[Vector2i(1, 0)], "curva 270", "cerca com curva")
	igual(Modulares.resolver(dc, Grade.de_receita(dc)).values().map(func(x): return x.asset).count("cerca_curva"), 1, "peça curva")
	verdade(not Catalogo.padrao().lista("", "balc").any(func(e): return String(e.id).begins_with("balcao_mod_")), "peças escondidas do navegador")


func teste_editor_pinta_e_vizinhos_mudam() -> void:
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	var d := Receita.nova("Modular", 1.5)
	Receita.gravar("user://teste_modulares.json", d)
	ed.arquivo = "user://teste_modulares.json"
	arvore.root.add_child(cena)
	ed.abrir()
	await arvore.process_frame
	ed.trocar_modo("objetos")
	var f: FerramentaObjetos = ed.get_node("Objetos")
	f.escolher_asset("balcao_mod")
	var junta := Historico.ACUMULA + "modular_teste"
	var a := f.colocar_em(Vector3(0.75, 0, 0.75), junta)
	verdade(a != "", "pôs a primeira")
	igual(f.colocar_em(Vector3(0.8, 0, 0.7), junta), "", "mesma casa não repete")
	igual(ed.construtor._modulares[a].jeito, "solo", "sozinha")
	var b := f.colocar_em(Vector3(2.25, 0, 0.75), junta)
	igual(ed.construtor._modulares[a].jeito, "ponta", "a vizinha virou ponta (refeita sem mexer nela)")
	igual(ed.construtor._modulares[b].asset, "balcao_mod_ponta", "a nova também")
	var no := ed.construtor.objeto_no(a)
	perto(no.rotation_degrees.y, 0.0, 0.1, "giro da ponta para +X")
	perto(no.scale.x, 1.5, 0.01, "esticada para a casa de 1,5 m")
	f.escolher_asset("")
	f.escolher([a, b])
	f.curvar(true)
	verdade(ed.dados.objetos.all(func(o): return o.get("curvo", false)), "cantos curvos nos escolhidos")
	ed.desfazer()
	verdade(not ed.dados.objetos.any(func(o): return o.get("curvo", false)), "desfaz o curvo")
	ed.desfazer()
	igual(ed.dados.objetos.size(), 0, "a pincelada toda é um passo")
	verdade(ed.construtor._modulares.is_empty(), "desenho limpo")
	arvore.root.remove_child(cena)
	cena.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://teste_modulares.json"))
