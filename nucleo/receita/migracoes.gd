class_name Migracoes
extends RefCounted
## Converte receitas antigas para a versão atual, um passo de cada vez (v1 → v2 → ...).
## Entrada: dicionário lido do arquivo. Saída: {dados, erros, avisos}. Nunca altera o dicionário recebido.


static func migrar(dados: Dictionary) -> Dictionary:
	var d: Dictionary = dados.duplicate(true)
	var avisos: Array[String] = []
	var versao := int(d.get("versao", 0))
	if d.get("formato") == "mesa3d-receita" and versao == 1:
		d = _v1_para_v2(d, avisos)
		versao = 2
	if d.get("formato") != Receita.FORMATO:
		return {"dados": {}, "erros": ["Formato desconhecido: %s" % d.get("formato", "(nenhum)")], "avisos": avisos}
	if versao > Receita.VERSAO:
		return {"dados": {}, "erros": ["Receita da versão %d, mais nova que este app (%d)." % [versao, Receita.VERSAO]], "avisos": avisos}
	_objetos_com_asset(d)
	if not d.has(Grupos.LISTA):
		# mapas de antes dos grupos: cada casa vira um grupo com o nome dela
		for o in Grupos.grupo_por_casa(d):
			Operacoes.aplicar(d, o, 1)
	return {"dados": d, "erros": [], "avisos": avisos}


## Objetos de antes da Etapa 8: "modelo" (caminho do arquivo) vira "asset" (o Catalogo acha pelo caminho).
static func _objetos_com_asset(d: Dictionary) -> void:
	for o in d.get("objetos", []):
		if typeof(o) == TYPE_DICTIONARY and o.has("modelo"):
			if not o.has("asset"):
				o["asset"] = o["modelo"]
			o.erase("modelo")


# ---------------------------------------------------------------- v1 → v2
## v1 (Prova 1): uma sala retangular em quadrados. v2: metros, construção com grafo de paredes, ids.
## As paredes da v1 ficavam do lado de fora do retângulo; aqui a linha do meio da parede passa a meia
## espessura para fora, então o espaço livre por dentro continua exatamente o mesmo.
static func _v1_para_v2(v1: Dictionary, avisos: Array[String]) -> Dictionary:
	var lado := float(v1.get("grade", {}).get("tamanho_quadrado_m", 1.5))
	var sala: Dictionary = v1.get("sala", {})
	var larg := float(sala.get("largura_quadrados", 7)) * lado
	var prof := float(sala.get("profundidade_quadrados", 7)) * lado
	var esp := float(sala.get("espessura_parede_m", 0.3))
	var meia := esp * 0.5
	var mat_parede := String(sala.get("material_parede", "parede"))

	var v2 := {
		"formato": Receita.FORMATO,
		"versao": 2,
		"id": "cena",
		"nome": v1.get("nome", "Cena"),
		"grade": {"tipo": "quadrada", "lado_m": lado, "origem": [0, 0]},
		"materiais": v1.get("materiais", {}),
		"construcoes": [],
		"objetos": [],
		"luzes": [],
		"tokens_iniciais": [],
	}
	if not sala.is_empty():
		var cantos := [[-meia, -meia], [larg + meia, -meia], [larg + meia, prof + meia], [-meia, prof + meia]]
		var nos: Array = []
		var trechos: Array = []
		for i in 4:
			nos.append({"id": "n%d" % (i + 1), "p": cantos[i]})
		for i in 4:
			trechos.append({
				"id": "t%d" % (i + 1),
				"de": "n%d" % (i + 1),
				"para": "n%d" % ((i + 1) % 4 + 1),
				"perfil": "cheia",
				"espessura_m": esp,
				"material_a": mat_parede,
				"material_b": mat_parede,
			})
		v2["construcoes"].append({
			"id": "c1",
			"nome": "Sala",
			"modo": "completa",
			"pos": [0, 0, 0],
			"giro": 0,
			"andares": [{
				"id": "a0",
				"cota_m": 0,
				"pe_direito_m": float(sala.get("altura_parede_m", 3.0)),
				"nos": nos,
				"trechos": trechos,
				"comodos": [{"id": "q1", "ponto": [larg * 0.5, prof * 0.5], "piso": String(sala.get("material_piso", "piso"))}],
				"aberturas": [],
				"escadas": [],
			}],
		})

	var i := 1
	for o in v1.get("objetos", []):
		var q: Array = o.get("quadrado", [0, 0])
		var novo := {"id": "o%d" % i, "modelo": o.get("modelo", ""), "pos": [float(q[0]) * lado, 0, float(q[1]) * lado], "giro": float(o.get("giro", 0))}
		if o.has("escala"):
			novo["escala"] = float(o["escala"])
		v2["objetos"].append(novo)
		i += 1
	i = 1
	for l in v1.get("luzes", []):
		var q: Array = l.get("quadrado", [0, 0])
		var nova: Dictionary = l.duplicate(true)
		nova.erase("quadrado")
		nova.erase("altura_m")
		nova["id"] = "l%d" % i
		nova["pos"] = [float(q[0]) * lado, float(l.get("altura_m", 2.0)), float(q[1]) * lado]
		v2["luzes"].append(nova)
		i += 1
	i = 1
	for t in v1.get("tokens", []):
		var q: Array = t.get("quadrado", [0, 0])
		var casa := [int(floor(float(q[0]))), int(floor(float(q[1])))]
		if absf(float(q[0]) - casa[0] - 0.5) > 0.01 or absf(float(q[1]) - casa[1] - 0.5) > 0.01:
			avisos.append("token %s estava fora do centro da casa e foi encaixado na casa %s" % [t.get("nome", "?"), str(casa)])
		v2["tokens_iniciais"].append({
			"id": "k%d" % i,
			"nome": t.get("nome", "Token"),
			"imagem": t.get("imagem", ""),
			"casa": casa,
			"tamanho": 1,
			"altura_m": float(t.get("altura_m", 1.8)),
		})
		i += 1
	avisos.append("Receita v1 convertida para v2 (metros e construção com paredes).")
	return v2
