class_name EdicaoMateriais
extends RefCounted
## Materiais das estruturas (paredes, pisos, escadas, telhados): a biblioteca "materiais" da receita, por
## nome. Cada parede usa material_a/material_b, o telhado "material", o cômodo "piso". Aqui: criar, mudar,
## duplicar (variação), renomear (leva junto quem usa) e apagar (só sem uso). Devolve {ops, nome} para o
## Historico. Só dados: o desenho é do MaterialMesa.
##
##   "materiais": {"parede": {textura, tinta, metros_por_repeticao, repeticao: [x, y], giro (graus),
##     deslocamento: [x, y] (fração da repetição), brilho, contraste, saturacao, matiz (graus), cor2,
##     aspereza, relevo}}

const VAZIO := {"ops": [], "nome": ""}
## Padrões: um campo igual ao padrão não vai para a receita.
const CAMPOS := {
	"textura": "", "tinta": "#ffffff", "metros_por_repeticao": 2.0, "repeticao": [1.0, 1.0], "giro": 0.0,
	"deslocamento": [0.0, 0.0], "brilho": 0.0, "contraste": 1.0, "saturacao": 1.0, "matiz": 0.0,
	"cor2": "", "aspereza": 0.9, "relevo": 1.0,
}
## Onde a receita aponta para um material (chaves dos itens que guardam nome de material).
const CHAVES_USO := ["material_a", "material_b", "material", "piso", "piso_padrao", "teto", "teto_padrao", "saia_material", "material_terraco"]


## O material com todos os campos (os que faltam com o padrão).
static func com_padrao(d: Dictionary) -> Dictionary:
	var p := CAMPOS.duplicate(true)
	for k in d:
		p[k] = d[k]
	return p


## Algum ajuste de cor fora do padrão (o shader só faz essas contas se precisar)?
static func tem_ajustes(p: Dictionary) -> bool:
	return absf(float(p.get("brilho", 0.0))) > 1e-4 or absf(float(p.get("contraste", 1.0)) - 1.0) > 1e-4 \
		or absf(float(p.get("saturacao", 1.0)) - 1.0) > 1e-4 or absf(float(p.get("matiz", 0.0))) > 1e-4


static func lista(dados: Dictionary) -> Array:
	var m = dados.get("materiais", {})
	var nomes: Array = m.keys() if typeof(m) == TYPE_DICTIONARY else []
	nomes.sort()
	return nomes


static func de(dados: Dictionary, nome: String) -> Dictionary:
	var m = dados.get("materiais", {})
	if typeof(m) == TYPE_DICTIONARY and typeof(m.get(nome)) == TYPE_DICTIONARY:
		return m[nome]
	return {}


## Muda campos do material (valor igual ao padrão tira o campo). junta: arrastar um controle vira um passo.
static func mudar(dados: Dictionary, nome: String, campos: Dictionary, junta := "") -> Dictionary:
	if de(dados, nome).is_empty() and not dados.get("materiais", {}).has(nome):
		return VAZIO
	var novos := {}
	for k in campos:
		var v = campos[k]
		novos[k] = null if CAMPOS.has(k) and _igual(v, CAMPOS[k]) else v
	var ops := _garantir(dados)
	ops.append(Operacoes.muda(dados, ["materiais", nome], novos))
	return {"ops": ops, "nome": "Material %s" % nome, "junta": junta}


## Material novo (copia de "base", se existir). Devolve também o nome que ficou ("parede 2"...).
static func criar(dados: Dictionary, nome: String, base := "") -> Dictionary:
	var livre := nome_livre(dados, nome)
	var d: Dictionary = de(dados, base).duplicate(true) if base != "" else {"tinta": "#d8d0c4"}
	var ops := _garantir(dados)
	ops.append(Operacoes.muda(dados, ["materiais"], {livre: d}))
	return {"ops": ops, "nome": "Novo material", "material": livre}


## Cópia para variar (mudar a cor de uma parede só sem mexer nas outras).
static func duplicar(dados: Dictionary, nome: String) -> Dictionary:
	return criar(dados, nome, nome)


## Troca o nome e leva junto tudo o que usava o nome velho (paredes, pisos, telhados).
static func renomear(dados: Dictionary, nome: String, novo: String) -> Dictionary:
	novo = novo.strip_edges()
	if novo == "" or novo == nome or de(dados, nome).is_empty() or dados.get("materiais", {}).has(novo):
		return VAZIO
	var ops: Array = [Operacoes.muda(dados, ["materiais"], {novo: de(dados, nome).duplicate(true), nome: null})]
	for u in usos(dados, nome):
		ops.append(Operacoes.muda(dados, u.caminho, {u.chave: novo}))
	return {"ops": ops, "nome": "Renomear material"}


## Apaga o material se ninguém usa (senão devolve VAZIO).
static func apagar(dados: Dictionary, nome: String) -> Dictionary:
	if de(dados, nome).is_empty() or not usos(dados, nome).is_empty():
		return VAZIO
	return {"ops": [Operacoes.muda(dados, ["materiais"], {nome: null})], "nome": "Apagar material"}


## Põe o material num lado de parede, piso de cômodo, telhado... caminho = item da receita, chave = campo.
static func aplicar_em(dados: Dictionary, alvos: Array, nome: String) -> Dictionary:
	var ops: Array = []
	for a in alvos:
		var item = Receita.resolver(dados, a.caminho)
		if typeof(item) == TYPE_DICTIONARY and item.get(a.chave) != nome:
			ops.append(Operacoes.muda(dados, a.caminho, {a.chave: nome}))
	return {"ops": ops, "nome": "Pintar %s" % nome} if not ops.is_empty() else VAZIO


## Quem usa o material: [{caminho, chave}] (dentro das construções).
static func usos(dados: Dictionary, nome: String) -> Array:
	var saida: Array = []
	for c in dados.get("construcoes", []):
		_usos_em(c, ["construcoes", String(c.get("id", ""))], nome, saida)
	return saida


static func _usos_em(v: Variant, caminho: Array, nome: String, saida: Array) -> void:
	if typeof(v) == TYPE_DICTIONARY:
		for k in v:
			if k in CHAVES_USO and v[k] == nome:
				saida.append({"caminho": caminho.duplicate(), "chave": k})
			elif typeof(v[k]) == TYPE_ARRAY:
				for item in v[k]:
					if typeof(item) == TYPE_DICTIONARY and item.has("id"):
						_usos_em(item, caminho + [k, String(item.id)], nome, saida)
			elif typeof(v[k]) == TYPE_DICTIONARY:
				_usos_em(v[k], caminho + [k], nome, saida)


static func nome_livre(dados: Dictionary, base: String) -> String:
	var m = dados.get("materiais", {})
	if typeof(m) != TYPE_DICTIONARY or not m.has(base):
		return base
	var n := 2
	while m.has("%s %d" % [base, n]):
		n += 1
	return "%s %d" % [base, n]


static func _garantir(dados: Dictionary) -> Array:
	if typeof(dados.get("materiais")) != TYPE_DICTIONARY:
		return [Operacoes.muda(dados, [], {"materiais": {}})]
	return []


static func _igual(a: Variant, b: Variant) -> bool:
	if typeof(a) in [TYPE_FLOAT, TYPE_INT] and typeof(b) in [TYPE_FLOAT, TYPE_INT]:
		return absf(float(a) - float(b)) < 1e-5
	if typeof(a) == TYPE_ARRAY and typeof(b) == TYPE_ARRAY and a.size() == b.size():
		for i in a.size():
			if not _igual(a[i], b[i]):
				return false
		return true
	return a == b
