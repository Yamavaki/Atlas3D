class_name Receita
extends RefCounted
## Receita de uma cena: ler, gravar, validar e achar coisas por caminho.
## Entrada: texto JSON ou dicionário. Saída: dicionário da receita v2 + listas de erros e avisos.
## Não cria nós do Godot e não sabe desenhar: só cuida dos dados.
##
## Caminho = lista de passos para chegar a algo dentro da receita. Num dicionário o passo é a chave;
## numa lista o passo é o "id" do item. Ex.: ["construcoes", "c1", "andares", "a0", "trechos"].

const FORMATO := "mesa3d-cena"
const VERSAO := 2

## Seções que são listas de itens com "id".
const LISTAS_RAIZ := ["construcoes", "objetos", "luzes", "regioes", "tokens_iniciais", "geracoes", "grupos", "formas", "decals", "espalhados", "detalhes"]  ## formas: Formas; decals: Decals; detalhes: Detalhes (8B)
## Chaves que vêm primeiro ao gravar, nesta ordem; as outras vêm depois, em ordem alfabética.
const ORDEM_CHAVES := ["formato", "versao", "id", "tipo", "nome", "de", "para", "p", "pos", "casa"]


## Cena nova e vazia, já válida.
static func nova(nome := "Cena nova", lado_m := 1.5) -> Dictionary:
	return {
		"formato": FORMATO,
		"versao": VERSAO,
		"id": "cena",
		"nome": nome,
		"grade": {"tipo": "quadrada", "lado_m": lado_m, "origem": [0, 0]},
		"materiais": {},
		"construcoes": [],
		"objetos": [],
		"luzes": [],
		"tokens_iniciais": [],
		"grupos": [],
	}


## Lê um arquivo e devolve {dados, erros, avisos}. Receitas antigas são migradas na memória
## (o arquivo só muda quando alguém grava).
static func ler(caminho: String) -> Dictionary:
	if not FileAccess.file_exists(caminho):
		return {"dados": {}, "erros": ["Receita não encontrada: %s" % caminho], "avisos": []}
	return de_texto(FileAccess.get_file_as_string(caminho))


static func de_texto(texto: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(texto) != OK:
		return {"dados": {}, "erros": ["JSON inválido na linha %d: %s" % [json.get_error_line(), json.get_error_message()]], "avisos": []}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {"dados": {}, "erros": ["A receita precisa ser um objeto JSON."], "avisos": []}
	var m := Migracoes.migrar(json.data)
	if not m.erros.is_empty():
		return {"dados": {}, "erros": m.erros, "avisos": m.avisos}
	var v := validar(m.dados)
	return {"dados": m.dados, "erros": v.erros, "avisos": m.avisos + v.avisos}


## Grava a receita. Devolve OK ou o erro do Godot.
static func gravar(caminho: String, dados: Dictionary) -> Error:
	var f := FileAccess.open(caminho, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(para_texto(dados))
	f.close()
	return OK


# ---------------------------------------------------------------- texto estável
## JSON com ordem de chaves fixa, números sem ".0" à toa e listas curtas numa linha só.
## O mesmo dado sempre vira o mesmo texto: diff limpo no Git e fácil para a IA ler.
static func para_texto(dados: Variant) -> String:
	return _valor(dados, "") + "\n"


static func _valor(v: Variant, recuo: String) -> String:
	match typeof(v):
		TYPE_DICTIONARY:
			return _dicionario(v, recuo)
		TYPE_ARRAY:
			return _lista(v, recuo)
		TYPE_FLOAT, TYPE_INT:
			return _numero(float(v))
		TYPE_BOOL:
			return "true" if v else "false"
		TYPE_NIL:
			return "null"
		TYPE_STRING, TYPE_STRING_NAME:
			return JSON.stringify(String(v))
		TYPE_VECTOR2, TYPE_VECTOR2I:
			return "[%s, %s]" % [_numero(v.x), _numero(v.y)]
		TYPE_VECTOR3, TYPE_VECTOR3I:
			return "[%s, %s, %s]" % [_numero(v.x), _numero(v.y), _numero(v.z)]
	push_warning("Receita: tipo %s gravado como texto" % type_string(typeof(v)))
	return JSON.stringify(str(v))


static func _numero(x: float) -> String:
	if is_nan(x) or is_inf(x):
		return "0"
	var r := snappedf(x, 0.000001)
	if r == floorf(r) and absf(r) < 1e15:
		return str(int(r))
	return String.num(r, 6)


static func chaves_ordenadas(d: Dictionary) -> Array:
	var primeiras: Array = []
	for k in ORDEM_CHAVES:
		if d.has(k):
			primeiras.append(k)
	var resto: Array = []
	for k in d.keys():
		if not primeiras.has(k):
			resto.append(String(k))
	resto.sort()
	return primeiras + resto


static func _simples(v: Variant) -> bool:
	var t := typeof(v)
	if t == TYPE_ARRAY:
		for x in v:
			if typeof(x) not in [TYPE_FLOAT, TYPE_INT]:
				return false
		return true
	return t not in [TYPE_DICTIONARY]


static func _dicionario(d: Dictionary, recuo: String) -> String:
	if d.is_empty():
		return "{}"
	var partes: Array[String] = []
	var tudo_simples := true
	for k in chaves_ordenadas(d):
		partes.append("%s: %s" % [JSON.stringify(String(k)), _valor(d[k], recuo + "\t")])
		if not _simples(d[k]):
			tudo_simples = false
	var linha := "{ " + ", ".join(partes) + " }"
	if tudo_simples and partes.size() <= 8 and linha.length() + recuo.length() * 4 <= 110:
		return linha
	var dentro := recuo + "\t"
	return "{\n" + dentro + (",\n" + dentro).join(partes) + "\n" + recuo + "}"


static func _lista(a: Array, recuo: String) -> String:
	if a.is_empty():
		return "[]"
	var partes: Array[String] = []
	for x in a:
		partes.append(_valor(x, recuo + "\t"))
	var linha := "[" + ", ".join(partes) + "]"
	var numeros := true
	for x in a:
		if typeof(x) not in [TYPE_FLOAT, TYPE_INT, TYPE_ARRAY]:
			numeros = false
			break
		if typeof(x) == TYPE_ARRAY and not _simples(x):
			numeros = false
			break
	if numeros and linha.length() + recuo.length() * 4 <= 110:
		return linha
	var dentro := recuo + "\t"
	return "[\n" + dentro + (",\n" + dentro).join(partes) + "\n" + recuo + "]"


# ---------------------------------------------------------------- caminhos e ids
## Acha o que está no fim do caminho, ou null.
static func resolver(dados: Variant, caminho: Array) -> Variant:
	var atual: Variant = dados
	for passo in caminho:
		if typeof(atual) == TYPE_DICTIONARY:
			if not atual.has(passo):
				return null
			atual = atual[passo]
		elif typeof(atual) == TYPE_ARRAY:
			var i := indice_do_id(atual, String(passo))
			if i < 0:
				return null
			atual = atual[i]
		else:
			return null
	return atual


static func indice_do_id(lista: Array, id: String) -> int:
	for i in lista.size():
		var item = lista[i]
		if typeof(item) == TYPE_DICTIONARY and String(item.get("id", "")) == id:
			return i
	return -1


## Todos os ids da receita (de qualquer lista, em qualquer profundidade), com o caminho de cada um.
static func ids(dados: Variant) -> Dictionary:
	var saida := {}
	_coleta_ids(dados, [], saida, [])
	return saida


static func _coleta_ids(v: Variant, caminho: Array, saida: Dictionary, repetidos: Array) -> void:
	if typeof(v) == TYPE_DICTIONARY:
		for k in v:
			_coleta_ids(v[k], caminho + [k], saida, repetidos)
	elif typeof(v) == TYPE_ARRAY:
		for item in v:
			if typeof(item) == TYPE_DICTIONARY and item.has("id"):
				var id := String(item["id"])
				if saida.has(id):
					repetidos.append(id)
				saida[id] = caminho + [id]
				_coleta_ids(item, caminho + [id], saida, repetidos)
			else:
				_coleta_ids(item, caminho, saida, repetidos)


## Um id que ainda não existe na receita, como "o12".
static func novo_id(dados: Dictionary, prefixo: String) -> String:
	var usados := ids(dados)
	var n := 1
	while usados.has("%s%d" % [prefixo, n]):
		n += 1
	return "%s%d" % [prefixo, n]


# ---------------------------------------------------------------- validação
## Confere formato, versão, ids únicos e referências. Devolve {erros, avisos}.
static func validar(dados: Dictionary) -> Dictionary:
	var erros: Array[String] = []
	var avisos: Array[String] = []
	if dados.get("formato") != FORMATO:
		erros.append("formato deveria ser \"%s\"" % FORMATO)
	if int(dados.get("versao", 0)) != VERSAO:
		erros.append("versao deveria ser %d" % VERSAO)
	var grade = dados.get("grade", {})
	if typeof(grade) != TYPE_DICTIONARY or float(grade.get("lado_m", 0)) <= 0.0:
		erros.append("grade.lado_m precisa ser maior que zero")
	for secao in LISTAS_RAIZ:
		if dados.has(secao) and typeof(dados[secao]) != TYPE_ARRAY:
			erros.append("%s precisa ser uma lista" % secao)

	# ids únicos e presentes
	var repetidos: Array = []
	_coleta_ids(dados, [], {}, repetidos)
	for id in repetidos:
		erros.append("id repetido: %s" % id)
	_itens_sem_id(dados, [], erros)

	# referências das construções
	var construcoes: Array = dados.get("construcoes", []) if typeof(dados.get("construcoes")) == TYPE_ARRAY else []
	for c in construcoes:
		var andares: Array = c.get("andares", [])
		for a in andares:
			var nos := {}
			for n in a.get("nos", []):
				nos[String(n.get("id", ""))] = true
				if typeof(n.get("p")) != TYPE_ARRAY or n["p"].size() != 2:
					erros.append("nó %s sem ponto p [x, z]" % n.get("id", "?"))
			for t in a.get("trechos", []):
				for lado in ["de", "para"]:
					if not nos.has(String(t.get(lado, ""))):
						erros.append("trecho %s: nó \"%s\" não existe no andar %s" % [t.get("id", "?"), t.get(lado, ""), a.get("id", "?")])
				if t.get("de") == t.get("para"):
					erros.append("trecho %s liga um nó a ele mesmo" % t.get("id", "?"))
	for o in dados.get("objetos", []):
		var preso = o.get("preso_a")
		if typeof(preso) == TYPE_DICTIONARY:
			var cid := String(preso.get("construcao", ""))
			if resolver(dados, ["construcoes", cid]) == null:
				erros.append("objeto %s preso a construção que não existe: %s" % [o.get("id", "?"), cid])
	var materiais = dados.get("materiais", {})
	for c in construcoes:
		for a in c.get("andares", []):
			for t in a.get("trechos", []):
				for k in ["material_a", "material_b"]:
					if t.has(k) and typeof(materiais) == TYPE_DICTIONARY and not materiais.has(t[k]):
						avisos.append("trecho %s usa material que não existe: %s" % [t.get("id", "?"), t[k]])
	return {"erros": erros, "avisos": avisos}


static func _itens_sem_id(v: Variant, caminho: Array, erros: Array[String]) -> void:
	if typeof(v) == TYPE_DICTIONARY:
		for k in v:
			if k in LISTAS_RAIZ or k in ["andares", "nos", "trechos", "comodos", "aberturas", "escadas", "pilares", "telhados", "alas", "chamines", "pecas"]:
				if typeof(v[k]) == TYPE_ARRAY:
					for item in v[k]:
						if typeof(item) != TYPE_DICTIONARY or String(item.get("id", "")) == "":
							erros.append("item sem id em %s" % "/".join(caminho + [k]))
			_itens_sem_id(v[k], caminho + [k], erros)
	elif typeof(v) == TYPE_ARRAY:
		for item in v:
			if typeof(item) == TYPE_DICTIONARY:
				_itens_sem_id(item, caminho + [item.get("id", "?")], erros)
