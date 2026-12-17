extends TesteBase
## Etapa 5, parte 1: andares, cômodo sem piso (mezanino), guarda-corpo, pilares, laje e corte de visão.

const Sobrado := preload("res://testes/apoio/sobrado.gd")
const ARQ := "user://teste_editor_andares.json"


func teste_andar_novo_copia_so_as_paredes_de_fora() -> void:
	var dados := Receita.nova("X", 1.0)
	var h := Historico.new(dados)
	var r := EdicaoParedes.sala(dados, [], Vector2(0, 0), Vector2(10, 8))
	h.exec(r.ops, r.nome)
	var terreo: Array = r.andar
	h.exec(EdicaoParedes.desenhar(dados, terreo, Vector2(6, 0), Vector2(6, 8)).ops, "x")
	h.exec(EdicaoParedes.desenhar(dados, terreo, Vector2(6, 4), Vector2(10, 4)).ops, "x")
	var A: Dictionary = Receita.resolver(dados, terreo)
	igual(A.trechos.size(), 10, "térreo: 7 paredes de fora + 3 de dentro")
	igual(EdicaoAndares.trechos_de_fora(A).size(), 7, "7 paredes de fora")
	var rn := EdicaoAndares.novo(dados, terreo)
	h.exec(rn.ops, rn.nome)
	var B: Dictionary = Receita.resolver(dados, rn.andar)
	igual(B.trechos.size(), 7, "andar novo só com as de fora")
	perto(float(B.cota_m), 3.0, 1e-6, "em cima do térreo (cota = pé-direito)")
	igual(Planta.do_andar(B).comodos.size(), 1, "um cômodo só em cima")
	igual(EdicaoAndares.numero(dados, rn.andar), [2, 2], "andar 2 de 2")
	igual(EdicaoAndares.vizinho(dados, rn.andar, -1), terreo, "o de baixo é o térreo")
	igual(EdicaoAndares.vizinho(dados, rn.andar, 1), [], "não há andar acima")
	# ids não se repetem na receita inteira
	var vistos := {}
	var repetido := false
	for a in Receita.resolver(dados, terreo.slice(0, 3)):
		for lista in ["nos", "trechos"]:
			for x in a[lista]:
				repetido = repetido or vistos.has(x.id)
				vistos[x.id] = true
	verdade(not (repetido), "ids únicos entre os andares")
	igual(Receita.validar(dados).erros.size(), 0, "receita válida")
	# pé-direito do térreo leva o de cima junto; desfazer volta
	var rm := EdicaoAndares.mudar(dados, terreo, {"pe_direito_m": 3.5})
	h.exec(rm.ops, rm.nome)
	perto(float(Receita.resolver(dados, rn.andar).cota_m), 3.5, 1e-6, "andar de cima subiu 0,5 m")
	h.desfazer()
	perto(float(Receita.resolver(dados, rn.andar).cota_m), 3.0, 1e-6, "desfazer devolve")
	# apagar o andar volta para o térreo
	var ra := EdicaoAndares.apagar(dados, rn.andar)
	igual(ra.andar, terreo, "ativo passa para o de baixo")
	h.exec(ra.ops, ra.nome)
	igual(EdicaoAndares.andares(dados, terreo).size(), 1)
	igual(EdicaoAndares.apagar(dados, terreo).ops.size(), 0, "o único andar não se apaga")
	h.desfazer()
	igual(EdicaoAndares.andares(dados, terreo).size(), 2, "desfazer traz o andar")


func teste_sobrado_mezanino_varanda_e_pilares() -> void:
	var s: Dictionary = Sobrado.montar()
	var dados: Dictionary = s.dados
	igual(Receita.validar(dados).erros.size(), 0, "receita válida")
	var C: Dictionary = Receita.resolver(dados, s.cima)
	var pl := Planta.do_andar(C)
	var vazios: Array = pl.comodos.filter(func(q): return q.vazio)
	igual(vazios.size(), 1, "um cômodo sem piso (pé-direito duplo)")
	igual(pl.comodos.size(), 4, "mezanino, vazio, quarto e varanda")
	var guardas: Array = C.trechos.filter(func(t): return String(t.get("perfil", "")) == "guarda_corpo")
	igual(guardas.size(), 4, "guarda-corpo do mezanino (1) e da varanda (3)")
	perto(EdicaoAndares.altura_trecho(guardas[0], 3.0), 1.0, 1e-6, "guarda-corpo tem 1 m")
	igual(Receita.resolver(dados, s.terreo).pilares.size(), 2, "dois pilares no térreo")
	# ida e volta pelo texto não muda nada
	var texto := Receita.para_texto(dados)
	var de_novo := Receita.de_texto(texto)
	igual(Receita.para_texto(de_novo.dados), texto, "texto estável")
	# desfazer tudo e refazer tudo
	var h: Historico = s.h
	var passos := 0
	while h.pode_desfazer():
		h.desfazer()
		passos += 1
	igual(dados.construcoes.size(), 0, "desfazer tudo esvazia (%d passos)" % passos)
	while h.pode_refazer():
		h.refazer()
	igual(Receita.para_texto(dados), texto, "refazer tudo volta igual")


func teste_bloqueios_guarda_corpo_e_pilar() -> void:
	var s: Dictionary = Sobrado.montar()
	var b := Bloqueios.da_receita(s.dados)
	# guarda-corpo do mezanino (z = 3, no andar de cima, cota 3)
	verdade(b.cruza(Vector2(3, 2.5), Vector2(3, 3.5), Bloqueios.MOV, 3.0), "guarda-corpo barra o movimento")
	verdade(not (b.cruza(Vector2(3, 2.5), Vector2(3, 3.5), Bloqueios.VISAO, 3.0)), "mas não a visão")
	verdade(not (b.cruza(Vector2(3, 2.5), Vector2(3, 3.5), Bloqueios.LUZ, 3.0)), "nem a luz")
	verdade(not (b.cruza(Vector2(3, 2.5), Vector2(3, 3.5), Bloqueios.MOV, 0.0)), "no térreo não há nada ali")
	# pilar redondo de 0,3 m em (11,8; 0,2), no térreo
	verdade(b.cruza(Vector2(11.3, 0.2), Vector2(12.3, 0.2), Bloqueios.MOV, 0.0), "pilar barra o movimento")
	verdade(b.cruza(Vector2(11.3, 0.2), Vector2(12.3, 0.2), Bloqueios.VISAO, 0.0), "e a visão")
	verdade(not (b.cruza(Vector2(11.3, 1.0), Vector2(12.3, 1.0), Bloqueios.MOV, 0.0)), "ao lado do pilar passa")


func teste_malha_laje_vazio_e_alturas() -> void:
	var s: Dictionary = Sobrado.montar()
	var dados: Dictionary = s.dados
	for a in dados.construcoes[0].andares:
		a.escadas = []  # só paredes, pisos e laje aqui (escadas têm teste próprio)
	var c: Dictionary = dados.construcoes[0]
	var r := MalhaEstrutura.construir(c, {}, 8.0)
	var raiz: Node3D = r.no
	var terreo: Node3D = raiz.get_node("Andar_%s" % s.terreo[3])
	var cima: Node3D = raiz.get_node("Andar_%s" % s.cima[3])
	perto(cima.position.y, 3.0, 1e-6, "nó do andar de cima na cota 3")
	var pt := _caixa(terreo, "Paredes")
	var pc := _caixa(cima, "Paredes")
	perto(pt.end.y, 3.0 - MalhaEstrutura.LAJE, 1e-4, "paredes do térreo param na laje")
	perto(pt.position.y, 0.0, 1e-4, "e começam no chão")
	perto(pc.position.y, -MalhaEstrutura.LAJE, 1e-4, "paredes de cima cobrem a borda da laje")
	perto(pc.end.y, 3.0, 1e-4, "e vão até o pé-direito")
	# piso de cima: sem o cômodo vazio; o fundo da laje aparece por baixo
	var area_com_vazio := _area_piso(cima)
	var cam: Array = s.cima
	var pl := Planta.do_andar(Receita.resolver(dados, cam))
	var vazio: Dictionary = pl.comodos.filter(func(q): return q.vazio)[0]
	var h: Historico = s.h
	var rv := EdicaoAndares.alternar_vazio(dados, cam, Planta.ponto_interno(vazio.contorno))
	h.exec(rv.ops, rv.nome)
	var r2 := MalhaEstrutura.construir(dados.construcoes[0], {}, 8.0)
	var area_sem := _area_piso((r2.no as Node3D).get_node("Andar_%s" % s.cima[3]))
	perto(area_sem - area_com_vazio, absf(Vetor2D.area(vazio.contorno)), 0.05, "o vazio tira exatamente o piso do cômodo")
	var fundo := _caixa(cima, "Piso")
	perto(fundo.position.y, -MalhaEstrutura.LAJE, 1e-4, "laje com 0,2 m de espessura")
	verdade(not (_tem(terreo, "Teto") and _tem_malha(terreo, "Teto")), "térreo sem teto próprio (o fundo da laje faz o papel)")
	raiz.free()
	(r2.no as Node3D).free()


func teste_corte_esconde_os_andares_de_cima() -> void:
	var s: Dictionary = Sobrado.montar()
	var cm := ConstrutorMapa.new()
	cm.receita = ""
	arvore.root.add_child(cm)
	cm.montar(s.dados)
	igual(cm.andares_visiveis().size(), 2, "sem corte: os dois andares")
	cm.corte_m = 0.0
	igual(cm.andares_visiveis(), ["%s/Andar_%s" % [s.terreo[1], s.terreo[3]]], "corte no térreo: só ele")
	cm.corte_m = 3.0
	igual(cm.andares_visiveis().size(), 2, "corte no de cima: os dois")
	cm.corte_m = 0.0
	cm.montar(s.dados)  # refazer o mapa mantém o corte
	igual(cm.andares_visiveis().size(), 1, "o corte vale depois de refazer")
	cm.queue_free()


func teste_editor_troca_andar_pilar_e_sem_piso() -> void:
	if FileAccess.file_exists(ARQ):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ARQ))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = ARQ
	arvore.root.add_child(cena)
	ed.abrir()
	var cam: CameraMesa = cena.get_node("Camera")
	cam.centralizar(Vector3(5, 0, 4))
	cam.giro = 0.0
	cam.inclinacao = 70.0
	cam.distancia = 24.0
	cam._atualizar(1.0)
	var cm: ConstrutorMapa = cena.get_node("Construtor")
	var guia: GuiaAndar = cena.get_node("GuiaAndar")
	var m := MouseSimulado.new(arvore.root)
	ed.mudar_grade(1.0)
	m.tecla(KEY_R)
	m.arrastar(Vector3(0, 0, 0), Vector3(10, 0, 8))
	var terreo: Array = ed.andar.duplicate()
	# pilar no térreo pelo mouse (modo I)
	m.tecla(KEY_I)
	igual(ed.modo, "pilar", "tecla I = pilar")
	m.clicar(Vector3(5, 0, 4))
	var A: Dictionary = Receita.resolver(ed.dados, terreo)
	igual(A.get("pilares", []).size(), 1, "pilar posto")
	if A.get("pilares", []).size() == 1:
		perto(Vector2(A.pilares[0].p[0], A.pilares[0].p[1]).distance_to(Vector2(5, 4)), 0.0, 1e-3, "no ponto da grade")
	# arrastar o pilar 2 m
	m.arrastar(Vector3(5, 0, 4), Vector3(7, 0, 4))
	A = Receita.resolver(ed.dados, terreo)
	perto(float(A.pilares[0].p[0]), 7.0, 1e-3, "pilar arrastado")
	# andar novo: corte, grade e câmera sobem; guia mostra as paredes de baixo
	verdade(ed.novo_andar(), "andar novo")
	igual(EdicaoAndares.numero(ed.dados, ed.andar), [2, 2], "ativo é o de cima")
	perto(ed.altura_ativa(), 3.0, 1e-6, "altura ativa 3 m")
	verdade(guia.linhas >= 8, "guia do andar de baixo desenhada (%d linhas)" % guia.linhas)
	igual(cm.andares_visiveis().size(), 2, "vendo o de cima: os dois aparecem")
	cam._atualizar(1.0)
	perto(cam.global_position.y, 3.0, 1e-3, "câmera subiu")
	# sem piso: clique no cômodo de cima (no plano y = 3)
	m.tecla(KEY_K)
	m.clicar(Vector3(3, 3, 3))
	var pl := Planta.do_andar(Receita.resolver(ed.dados, ed.andar))
	igual(pl.comodos.filter(func(q): return q.vazio).size(), 1, "cômodo de cima ficou sem piso")
	m.clicar(Vector3(3, 3, 3))
	pl = Planta.do_andar(Receita.resolver(ed.dados, ed.andar))
	igual(pl.comodos.filter(func(q): return q.vazio).size(), 0, "outro clique põe o piso de volta")
	# PageDown volta ao térreo e corta o de cima; PageUp sobe de novo
	m.tecla(KEY_PAGEDOWN)
	igual(ed.andar, terreo, "PageDown: térreo")
	igual(cm.andares_visiveis().size(), 1, "só o térreo aparece")
	igual(guia.linhas, 0, "no térreo não há guia")
	m.tecla(KEY_PAGEUP)
	igual(EdicaoAndares.numero(ed.dados, ed.andar), [2, 2], "PageUp: de cima")
	# parede de guarda-corpo pelo painel
	var fe: FerramentaParedes = cena.get_node("Ferramenta")
	fe.mudar_perfil("guarda_corpo")
	m.tecla(KEY_P)
	m.clicar(Vector3(0, 3, 5))
	m.clicar(Vector3(10, 3, 5))
	m.tecla(KEY_ESCAPE)
	var C: Dictionary = Receita.resolver(ed.dados, ed.andar)
	igual(C.trechos.filter(func(t): return String(t.get("perfil", "")) == "guarda_corpo").size(), 1, "guarda-corpo desenhado no andar de cima")
	fe.mudar_perfil("cheia")
	# apagar o pilar no modo X (volta ao térreo)
	ed.trocar_andar(-1)
	cam._atualizar(1.0)
	m.tecla(KEY_X)
	m.clicar(Vector3(7, 0, 4))
	igual(Receita.resolver(ed.dados, terreo).get("pilares", []).size(), 0, "X apaga o pilar")
	# desfazer até o começo funciona
	while ed.historico.pode_desfazer():
		ed.desfazer()
	igual(ed.dados.construcoes.size(), 0, "desfazer tudo")
	cena.queue_free()


# ------------------------------------------------------------------ apoio
func _malhas(no: Node, prefixo: String) -> Array:
	return no.find_children(prefixo + "*", "MeshInstance3D", true, false)


func _tem(no: Node, prefixo: String) -> bool:
	return not _malhas(no, prefixo).is_empty()


func _tem_malha(no: Node, prefixo: String) -> bool:
	for mi in _malhas(no, prefixo):
		if (mi as MeshInstance3D).mesh and (mi as MeshInstance3D).mesh.get_surface_count() > 0:
			return true
	return false


func _caixa(no: Node, prefixo: String) -> AABB:
	var caixa := AABB()
	var tem := false
	for mi in _malhas(no, prefixo):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var c := m.transform * m.mesh.get_aabb()
		caixa = caixa.merge(c) if tem else c
		tem = true
	return caixa


## Área dos triângulos virados para cima na altura do piso (y = 0).
func _area_piso(no: Node) -> float:
	var area := 0.0
	for mi in _malhas(no, "Piso"):
		var m := (mi as MeshInstance3D).mesh
		for si in m.get_surface_count():
			var arr := m.surface_get_arrays(si)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var tri := idx.size() if idx.size() > 0 else v.size()
			for i in range(0, tri, 3):
				var a := v[idx[i]] if idx.size() > 0 else v[i]
				var b := v[idx[i + 1]] if idx.size() > 0 else v[i + 1]
				var c := v[idx[i + 2]] if idx.size() > 0 else v[i + 2]
				var nn := n[idx[i]] if idx.size() > 0 else n[i]
				if nn.y > 0.9 and absf(a.y) < 1e-4:
					area += (b - a).cross(c - a).length() * 0.5
	return area
