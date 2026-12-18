extends TesteBase
## Etapa 6.5: perfis de parede (meia, ameia, balaustrada) e acabamentos (cornija, embasamento, rodapé, friso).


## Uma parede reta de (0,0) a (L,0) com os campos dados. Devolve {dados, andar, id}.
func _parede(L: float, campos: Dictionary) -> Dictionary:
	var dados := Receita.nova("Perfis", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.desenhar(dados, [], Vector2(0, 0), Vector2(L, 0), campos)
	h.exec(r.ops, r.nome)
	var A: Dictionary = Receita.resolver(dados, r.andar)
	return {"dados": dados, "andar": r.andar, "id": String(A.trechos[0].id)}


func _vertices(no: Node) -> int:
	var total := 0
	for filho in no.find_children("*", "MeshInstance3D", true, false):
		var m := (filho as MeshInstance3D).mesh
		if m == null:
			continue
		for i in m.get_surface_count():
			total += (m.surface_get_arrays(i)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	return total


func _malha(dados: Dictionary, andar: Array) -> Dictionary:
	var c: Dictionary = Receita.resolver(dados, andar.slice(0, 2))
	return MalhaEstrutura.construir(c, {}, 8.0)


func teste_dentes_da_ameia() -> void:
	# 10 m: 10 passos de 1 m = 9 dentes inteiros e meio dente em cada ponta
	var dentes := MalhaEstrutura.dentes_da_ameia(10.0, 0.0, 10.0)
	igual(dentes.size(), 11, "9 dentes + 2 meios em 10 m")
	perto(dentes[0].x, 0.0, 1e-6, "dente na ponta de começo")
	perto(dentes[0].y, MalhaEstrutura.AMEIA_DENTE * 0.5, 1e-6, "meio dente na ponta")
	perto(dentes[dentes.size() - 1].y, 10.0, 1e-6, "dente na ponta de fim")
	# num pedacinho do meio (curva) só os dentes dele, cortados nas bordas
	var meio := MalhaEstrutura.dentes_da_ameia(10.0, 2.3, 1.0)
	verdade(meio.size() >= 1 and meio.size() <= 2, "pedaço de 1 m com 1 ou 2 dentes")
	for dn in meio:
		verdade(dn.x >= 2.3 - 1e-6 and dn.y <= 3.3 + 1e-6, "dente dentro do pedaço")
	igual(MalhaEstrutura.dentes_da_ameia(0.3, 0.0, 0.3).size(), 2, "parede curtinha: os dois meios dentes")


func teste_perfis_baixos_barram_so_o_caminho() -> void:
	for perfil in ["meia", "balaustrada", "guarda_corpo", "ameia"]:
		var s := _parede(4.0, {"perfil": perfil})
		var bl := Bloqueios.da_receita(s.dados)
		verdade(bl.cruza(Vector2(2, 1), Vector2(2, -1)), "%s barra o caminho" % perfil)
		verdade(not bl.cruza(Vector2(2, 1), Vector2(2, -1), Bloqueios.VISAO), "%s não tapa a visão" % perfil)
	# muralha alta com ameias: o corpo tapa a visão
	var m := _parede(4.0, {"perfil": "ameia", "altura_m": 4.0})
	var blm := Bloqueios.da_receita(m.dados)
	verdade(blm.cruza(Vector2(2, 1), Vector2(2, -1), Bloqueios.VISAO), "muralha de 4 m tapa a visão")
	perto(EdicaoAndares.altura_trecho({"perfil": "meia"}, 3.0), 1.2, 1e-6, "meia parede: 1,2 m")


func teste_malha_dos_perfis_e_acabamentos() -> void:
	var lisa := _parede(6.0, {})
	var r0 := _malha(lisa.dados, lisa.andar)
	var v0 := _vertices(r0.no)
	(r0.no as Node).free()
	var am := _parede(6.0, {"perfil": "ameia", "altura_m": 3.0})
	var r1 := _malha(am.dados, am.andar)
	var v1 := _vertices(r1.no)
	# a parede da ameia sobe até 3 m + dente
	var topo := -INF
	for filho in (r1.no as Node).find_children("*", "MeshInstance3D", true, false):
		topo = maxf(topo, (filho as MeshInstance3D).get_aabb().end.y)
	perto(topo, 3.0 + MalhaEstrutura.AMEIA_ALTURA, 0.01, "dentes acima da muralha")
	verdade(v1 > v0, "ameias somam peças (%d > %d)" % [v1, v0])
	(r1.no as Node).free()
	var ac := _parede(6.0, {"acabamentos": [EdicaoParedes.ACABAMENTOS.cornija.duplicate(), EdicaoParedes.ACABAMENTOS.embasamento.duplicate()]})
	var r2 := _malha(ac.dados, ac.andar)
	verdade(_vertices(r2.no) > v0, "cornija e embasamento somam peças")
	(r2.no as Node).free()
	var ba := _parede(6.0, {"perfil": "balaustrada"})
	var r3 := _malha(ba.dados, ba.andar)
	verdade(_vertices(r3.no) > 0, "balaustrada montada")
	(r3.no as Node).free()


func teste_acabamento_pula_a_porta() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var P := MalhaEstrutura._perfil_acabamento(EdicaoParedes.ACABAMENTOS.rodape, 0.0, 3.0)
	var porta := {"s0": 2.0, "s1": 3.0, "y0": 0.0, "y1": 2.1}
	MalhaEstrutura._faixa_perfil(st, Vector2(0, 0.15), Vector2(6, 0.15), Vector2.ZERO, Vector2.RIGHT, Vector2.UP, P, [porta])
	var arr := st.commit_to_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	verdade(vs.size() > 0, "rodapé montado")
	var no_vao := 0
	for v in vs:
		if v.x > 2.01 and v.x < 2.99:
			no_vao += 1
	igual(no_vao, 0, "rodapé não passa na porta")
	# a cornija fica acima da porta: não é cortada
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	var Pc := MalhaEstrutura._perfil_acabamento(EdicaoParedes.ACABAMENTOS.cornija, 0.0, 3.0)
	MalhaEstrutura._faixa_perfil(st2, Vector2(0, 0.15), Vector2(6, 0.15), Vector2.ZERO, Vector2.RIGHT, Vector2.UP, Pc, [porta])
	var tem_em_cima := false
	for v: Vector3 in (st2.commit_to_arrays()[Mesh.ARRAY_VERTEX] as PackedVector3Array):
		if v.x < -0.01 or v.x > 6.01:
			tem_em_cima = true
	verdade(tem_em_cima, "cornija corre a parede toda (passa a saliência nas pontas)")


func teste_painel_liga_acabamento_na_parede() -> void:
	var s := _parede(4.0, {})
	var t: Dictionary = EdicaoParedes._trecho(Receita.resolver(s.dados, s.andar), s.id)
	verdade(not t.has("acabamentos"), "sem acabamento")
	var r := EdicaoParedes.mudar_trecho(s.dados, s.andar, s.id, {"acabamentos": [EdicaoParedes.ACABAMENTOS.friso.duplicate()]})
	var h := Historico.new(s.dados)
	h.exec(r.ops, r.nome)
	t = EdicaoParedes._trecho(Receita.resolver(s.dados, s.andar), s.id)
	igual((t.acabamentos as Array).size(), 1, "friso na receita")
	igual(Receita.validar(s.dados).erros.size(), 0, "receita válida")
	h.desfazer()
	t = EdicaoParedes._trecho(Receita.resolver(s.dados, s.andar), s.id)
	verdade(not t.has("acabamentos") or t.acabamentos == null, "desfazer tira o friso")


func teste_editor_perfil_e_acabamento_pelo_painel() -> void:
	const ARQ := "user://teste_perfis_editor.json"
	if FileAccess.file_exists(ARQ):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ARQ))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = ARQ
	arvore.root.add_child(cena)
	ed.abrir()
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(4, 0, 4))
	cam.giro = 0.0
	cam.inclinacao = 80.0
	cam.distancia = 20.0
	cam._atualizar(1.0)
	var m := MouseSimulado.new(arvore.root)
	ed.mudar_grade(1.0)
	var fp: FerramentaParedes = cena.get_node("Ferramenta")
	var painel: Node = cena.get_node("PainelEditor")
	# muralha: perfil Ameia e cornija ligados antes de desenhar
	m.tecla(KEY_P)
	painel._perfil.select(painel.PERFIS.map(func(x): return x[1]).find("ameia"))
	painel._perfil.item_selected.emit(painel._perfil.selected)
	(painel._acabamentos["cornija"] as CheckBox).button_pressed = true
	igual(fp.perfil, "ameia", "perfil escolhido no painel")
	verdade(fp.acabamentos.has("cornija"), "cornija ligada para as próximas")
	m.clicar(Vector3(2, 0, 4))
	m.clicar(Vector3(7, 0, 4))
	m.tecla(KEY_ESCAPE)
	var A: Dictionary = Receita.resolver(ed.dados, ed.andar)
	igual(A.get("trechos", []).size(), 1, "uma parede")
	if A.get("trechos", []).size() != 1:
		cena.queue_free()
		return
	var t: Dictionary = A.trechos[0]
	igual(String(t.get("perfil", "")), "ameia", "parede nasce com ameias")
	igual((t.get("acabamentos", []) as Array).size(), 1, "e com cornija")
	# escolhe a parede e liga o rodapé pelo painel (um passo do histórico)
	m.tecla(KEY_V)
	m.clicar(Vector3(4, 0, 4))
	verdade(fp.selecionado != "", "parede escolhida")
	(painel._acabamentos["rodape"] as CheckBox).button_pressed = true
	t = Receita.resolver(ed.dados, ed.andar).trechos[0]
	igual((t.acabamentos as Array).size(), 2, "rodapé somado na parede")
	(painel._acabamentos["cornija"] as CheckBox).button_pressed = false
	t = Receita.resolver(ed.dados, ed.andar).trechos[0]
	igual((t.acabamentos as Array).size(), 1, "cornija tirada")
	igual(String(t.acabamentos[0].tipo), "rodape", "ficou o rodapé")
	m.tecla(KEY_Z, true)
	t = Receita.resolver(ed.dados, ed.andar).trechos[0]
	igual((t.acabamentos as Array).size(), 2, "Ctrl+Z volta a cornija")
	cena.queue_free()
