extends TesteBase
## Grupos: agrupar, aninhar, mover, girar, duplicar e apagar, tudo com desfazer; mapa antigo ganha um
## grupo por casa; ciclo recusado; a cópia mantém as ligações de dentro (parede -> nó, porta -> parede).

const SOBRADO := "res://mapas/sobrado_teste.json"


func _receita() -> Dictionary:
	return Receita.ler(SOBRADO).dados


func _exec(h: Historico, r: Dictionary) -> Dictionary:
	return h.exec(r.ops, r.nome)


func teste_mapa_antigo_ganha_grupo_por_casa() -> void:
	var texto := FileAccess.get_file_as_string(SOBRADO)
	var cru: Dictionary = JSON.parse_string(texto)
	cru.erase("grupos")
	var d: Dictionary = Migracoes.migrar(cru).dados
	var casas: Array = d.construcoes
	igual(Grupos.lista(d).size(), casas.size(), "um grupo por casa")
	for c in casas:
		var g := Grupos.de(d, Grupos.pai_de(d, String(c.id)))
		igual(String(g.get("nome", "")), String(c.get("nome", "Casa")), "grupo com o nome da casa")
	igual(Receita.validar(d).erros, [], "receita continua válida")


func teste_agrupar_aninhar_e_desfazer() -> void:
	var d := _receita()
	d["grupos"] = []
	d.objetos.append({"id": "o1", "modelo": "mesa", "pos": [1, 0, 1]})
	d.objetos.append({"id": "o2", "modelo": "cadeira", "pos": [2, 0, 1]})
	var h := Historico.new(d)
	var antes := Receita.para_texto(d)
	var r := Grupos.criar(d, ["o1", "o2"], "Mobília")
	_exec(h, r)
	var gm := String(r.grupo)
	igual(Grupos.pai_de(d, "o1"), gm)
	var cid := String(d.construcoes[0].id)
	var r2 := Grupos.criar(d, [cid, gm], "Taverna")
	_exec(h, r2)
	var gt := String(r2.grupo)
	igual(Grupos.pai_de(d, gm), gt, "mobília dentro da taverna")
	igual(String(Grupos.de(d, gm).pai), gt, "campo pai acompanha")
	igual(Grupos.raiz_de(d, "o1"), gt, "clique na mesa escolhe a taverna")
	igual(Grupos.pecas(d, gt).size(), 3, "taverna tem casa + 2 móveis")
	# ciclo: taverna dentro da mobília
	igual(Grupos.por_em(d, gt, gm).ops, [], "ciclo recusado")
	# tirar a cadeira para a raiz
	_exec(h, Grupos.por_em(d, "o2", ""))
	igual(Grupos.pai_de(d, "o2"), "")
	_exec(h, Grupos.desagrupar(d, gt))
	igual(Grupos.pai_de(d, gm), "", "mobília solta depois de desagrupar")
	igual(Grupos.pai_de(d, cid), "")
	igual(Receita.validar(d).erros, [])
	for i in 4:
		h.desfazer()
	igual(Receita.para_texto(d), antes, "desfazer tudo volta byte a byte")


func teste_mover_e_girar_grupo() -> void:
	var d := _receita()
	d["grupos"] = []
	var c: Dictionary = d.construcoes[0]
	d.luzes.append({"id": "lx", "pos": [0, 2, 0]})
	var h := Historico.new(d)
	var r := Grupos.criar(d, [String(c.id), "lx"], "Casa")
	_exec(h, r)
	var gid := String(r.grupo)
	var antes_c: Array = c.pos.duplicate()
	_exec(h, Grupos.mover(d, [gid], Vector3(3, 0.5, -2)))
	perto(float(c.pos[0]), float(antes_c[0]) + 3.0, 0.002)
	perto(float(c.pos[1]), float(antes_c[1]) + 0.5, 0.002)
	perto(float(Receita.resolver(d, ["luzes", "lx"]).pos[2]), -2.0, 0.002)
	# girar 90°: a distância entre casa e luz não muda e a casa gira junto
	var pc := Vector2(float(c.pos[0]), float(c.pos[2]))
	var lx: Array = Receita.resolver(d, ["luzes", "lx"]).pos
	var dist := pc.distance_to(Vector2(float(lx[0]), float(lx[2])))
	var p_mundo := Construcoes.xf(c) * Vector2(1, 0)
	var l_antes := Vector2(float(lx[0]), float(lx[2]))
	_exec(h, Grupos.mover(d, [gid], Vector3.ZERO, 90.0, "Girar"))
	perto(float(c.giro), 90.0, 0.002)
	lx = Receita.resolver(d, ["luzes", "lx"]).pos
	var l_depois := Vector2(float(lx[0]), float(lx[2]))
	pc = Vector2(float(c.pos[0]), float(c.pos[2]))
	perto(pc.distance_to(l_depois), dist, 0.01, "corpo rígido")
	# o ponto (1, 0) da casa girou junto com a luz (mesmo giro em volta do mesmo pivô)
	var p_depois := Construcoes.xf(c) * Vector2(1, 0)
	perto(p_depois.distance_to(l_depois), p_mundo.distance_to(l_antes), 0.01, "casa e luz giram juntas")
	h.desfazer()
	h.desfazer()
	perto(float(c.pos[0]), float(antes_c[0]), 0.002)


func teste_duplicar_grupo_com_ids_novos() -> void:
	var d := _receita()
	d["grupos"] = []
	var c: Dictionary = d.construcoes[0]
	var h := Historico.new(d)
	var r := Grupos.criar(d, [String(c.id)], "Sobrado")
	_exec(h, r)
	var n_ids := Receita.ids(d).size()
	var rd := Grupos.duplicar(d, [String(r.grupo)], Vector3(30, 0, 0))
	_exec(h, rd)
	igual(d.construcoes.size(), 2, "casa copiada")
	igual(Grupos.lista(d).size(), 2, "grupo copiado")
	igual(Receita.validar(d).erros, [], "sem id repetido e sem trecho apontando para nó de fora")
	verdade(Receita.ids(d).size() > n_ids * 1.8, "ids de dentro também são novos")
	var copia: Dictionary = d.construcoes[1]
	perto(float(copia.pos[0]), float(c.pos[0]) + 30.0, 0.002)
	igual(Grupos.pecas(d, String(rd.novos[0])), [String(copia.id)], "grupo novo guarda a casa nova")
	# a porta da cópia aponta para uma parede da cópia
	var a0: Dictionary = copia.andares[0]
	var trechos := {}
	for t in a0.trechos:
		trechos[String(t.id)] = true
	for ab in a0.get("aberturas", []):
		verdade(trechos.has(String(ab.get("trecho", ""))), "abertura %s na parede da cópia" % ab.id)
	# Bloqueios da cópia montam igual aos do original (mesma planta, só deslocada)
	var p0 := Planta.do_andar(c.andares[0])
	var p1 := Planta.do_andar(a0)
	igual(p1.comodos.size(), p0.comodos.size(), "mesmos cômodos")
	h.desfazer()
	igual(d.construcoes.size(), 1)


func teste_apagar_grupo_so_o_grupo_ou_tudo() -> void:
	var d := _receita()
	d["grupos"] = []
	d.objetos.append({"id": "o1", "pos": [1, 0, 1]})
	var h := Historico.new(d)
	var cid := String(d.construcoes[0].id)
	var r := Grupos.criar(d, [cid, "o1"])
	_exec(h, r)
	var gid := String(r.grupo)
	_exec(h, Grupos.apagar(d, [gid], false))
	igual(Grupos.lista(d).size(), 0)
	igual(d.construcoes.size(), 1, "só o grupo some")
	h.desfazer()
	_exec(h, Grupos.apagar(d, [gid]))
	igual(d.construcoes.size(), 0, "grupo e peças somem")
	igual(d.objetos.size(), 0)
	igual(Receita.validar(d).erros, [])
	h.desfazer()
	igual(d.construcoes.size(), 1)
	igual(Grupos.pecas(d, gid).size(), 2, "desfazer devolve tudo")


func teste_peca_apagada_por_fora_e_ignorada() -> void:
	var d := _receita()
	d["grupos"] = []
	d.objetos.append({"id": "o1", "pos": [1, 0, 1]})
	var r := Grupos.criar(d, ["o1"])
	var h := Historico.new(d)
	_exec(h, r)
	h.exec([Operacoes.apaga(d, ["objetos"], "o1")])
	igual(Grupos.pecas(d, String(r.grupo)), [], "id que não existe é ignorado")
	igual(Grupos.mover(d, [String(r.grupo)], Vector3.ONE).ops, [], "nada para mover")


## Casa nova nasce num grupo; apagar a casa tira ela do grupo e o grupo vazio some; Ctrl+Z volta tudo.
func teste_casa_nova_ganha_grupo_e_apagar_limpa() -> void:
	var d := _receita()
	var h := Historico.new(d)
	var antes := Receita.para_texto(d)
	var n0 := Grupos.lista(d).size()
	var casa := {"id": "c99", "nome": "Celeiro", "pos": [20, 0, 20], "giro": 0, "andares": []}
	var ops: Array = [Operacoes.cria(["construcoes"], casa)]
	ops += Grupos.acompanhar(d, ops)
	h.exec(ops, "Casa nova")
	igual(Grupos.lista(d).size(), n0 + 1, "um grupo a mais")
	var g := Grupos.de(d, Grupos.pai_de(d, "c99"))
	igual(String(g.get("nome", "")), "Celeiro", "com o nome da casa")
	# apagar a casa: o grupo dela fica vazio e some junto
	var ap: Array = [Operacoes.apaga(d, ["construcoes"], "c99")]
	ap += Grupos.acompanhar(d, ap)
	h.exec(ap, "Apagar casa")
	igual(Grupos.lista(d).size(), n0, "o grupo vazio sumiu")
	h.desfazer()
	igual(Grupos.pai_de(d, "c99"), String(g.id), "Ctrl+Z volta a casa para o grupo")
	h.desfazer()
	igual(Receita.para_texto(d), antes, "e o mapa de antes")
	# casa que o próprio lote já põe num grupo não ganha outro
	var dup := Grupos.duplicar(d, [Grupos.pai_de(d, String(d.construcoes[0].id))])
	igual(Grupos.acompanhar(d, dup.ops).size(), 0, "duplicar já cuida dos grupos")
