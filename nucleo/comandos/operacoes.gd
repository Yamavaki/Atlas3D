class_name Operacoes
extends RefCounted
## Operações sobre a receita, em dados puros (podem ser gravadas, mandadas pela rede ou escritas pela IA).
## Cada operação sabe se desfazer. Inspirado nos comandos do Modo Batalha do Atlas (app/batalha/comandos.js).
##
##   {op:"cria",  lista:[caminho], item:{...}, pos:n}      põe um item novo (pos -1 = no fim)
##   {op:"apaga", lista:[caminho], item:{...}, pos:n}      tira um item (guarda a cópia para desfazer)
##   {op:"muda",  alvo:[caminho], de:{...}, para:{...}}    troca campos de um dicionário (null = campo ausente)
##   {op:"move",  lista:[caminho], id:"x", de:n, para:n}   muda o lugar do item na lista
##
## Os construtores abaixo leem a receita para guardar o estado de antes: use-os em vez de montar à mão.


static func cria(lista: Array, item: Dictionary, pos := -1) -> Dictionary:
	return {"op": "cria", "lista": lista.duplicate(), "item": item.duplicate(true), "pos": pos}


static func apaga(dados: Dictionary, lista: Array, id: String) -> Dictionary:
	var L = Receita.resolver(dados, lista)
	if typeof(L) != TYPE_ARRAY:
		return {}
	var i := Receita.indice_do_id(L, id)
	if i < 0:
		return {}
	return {"op": "apaga", "lista": lista.duplicate(), "item": L[i].duplicate(true), "pos": i}


## novos: só os campos que mudam. Um campo com valor null é apagado.
static func muda(dados: Dictionary, alvo: Array, novos: Dictionary) -> Dictionary:
	var d = Receita.resolver(dados, alvo)
	if typeof(d) != TYPE_DICTIONARY:
		return {}
	var de := {}
	for k in novos:
		de[k] = copia(d.get(k))
	return {"op": "muda", "alvo": alvo.duplicate(), "de": de, "para": novos.duplicate(true)}


static func copia(v: Variant) -> Variant:
	if typeof(v) in [TYPE_ARRAY, TYPE_DICTIONARY]:
		return v.duplicate(true)
	return v


static func move(dados: Dictionary, lista: Array, id: String, para: int) -> Dictionary:
	var L = Receita.resolver(dados, lista)
	if typeof(L) != TYPE_ARRAY:
		return {}
	var i := Receita.indice_do_id(L, id)
	if i < 0:
		return {}
	return {"op": "move", "lista": lista.duplicate(), "id": id, "de": i, "para": clampi(para, 0, L.size() - 1)}


## Aplica a operação no sentido 1 (fazer) ou -1 (desfazer). Devolve false se não deu (nada muda nesse caso).
static func aplicar(dados: Dictionary, o: Dictionary, sentido: int) -> bool:
	match String(o.get("op", "")):
		"cria", "apaga":
			var L = Receita.resolver(dados, o.get("lista", []))
			if typeof(L) != TYPE_ARRAY:
				return false
			var item: Dictionary = o.get("item", {})
			var id := String(item.get("id", ""))
			var por: bool = (o["op"] == "cria") == (sentido > 0)
			if por:
				if id != "" and Receita.indice_do_id(L, id) >= 0:
					return false  # id já existe
				var pos := int(o.get("pos", -1))
				if pos < 0 or pos > L.size():
					L.append(item.duplicate(true))
				else:
					L.insert(pos, item.duplicate(true))
			else:
				var i := Receita.indice_do_id(L, id)
				if i < 0:
					return false
				L.remove_at(i)
			return true
		"muda":
			var d = Receita.resolver(dados, o.get("alvo", []))
			if typeof(d) != TYPE_DICTIONARY:
				return false
			var vals: Dictionary = o.get("para", {}) if sentido > 0 else o.get("de", {})
			for k in vals:
				if vals[k] == null:
					d.erase(k)
				else:
					d[k] = copia(vals[k])
			return true
		"move":
			var L = Receita.resolver(dados, o.get("lista", []))
			if typeof(L) != TYPE_ARRAY:
				return false
			var i := Receita.indice_do_id(L, String(o.get("id", "")))
			if i < 0:
				return false
			var item = L[i]
			L.remove_at(i)
			L.insert(clampi(int(o["para"] if sentido > 0 else o["de"]), 0, L.size()), item)
			return true
	return false
