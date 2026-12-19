class_name Historico
extends RefCounted
## Toda mudança na receita passa por aqui, como um lote de operações que sabe ser desfeito.
## Entrada: lotes de operações (ver Operacoes). Saída: a receita mudada + sinal "mudou".
## Não sabe quem pediu (editor, gerador, IA ou rede): só aplica, guarda e avisa.

## lote = {ops, nome, junta, t}; sentido: 1 = fez ou refez, -1 = desfez, 0 = registrou o que já estava feito.
signal mudou(lote: Dictionary, sentido: int)

var dados: Dictionary
var limite := 200
## Ajustes seguidos do mesmo campo com a mesma "junta" em menos deste tempo viram um passo só.
var janela_junta_ms := 900

var _feitos: Array[Dictionary] = []
var _desfeitos: Array[Dictionary] = []


func _init(receita: Dictionary, limite_passos := 200) -> void:
	dados = receita
	limite = limite_passos


## Aplica e guarda. Ou tudo dá certo, ou nada muda (devolve {} e avisa no console).
func exec(ops: Array, nome := "", junta := "") -> Dictionary:
	ops = ops.filter(func(o): return typeof(o) == TYPE_DICTIONARY and not o.is_empty())
	if ops.is_empty():
		return {}
	var lote := {"ops": ops, "nome": nome, "junta": junta, "t": Time.get_ticks_msec()}
	if not _roda(lote, 1):
		push_error("Histórico: lote \"%s\" não pôde ser aplicado; nada mudou." % nome)
		return {}
	_guarda(lote)
	mudou.emit(lote, 1)
	return lote


## Guarda algo que já foi feito ao vivo (por exemplo, durante um arrasto), sem aplicar de novo.
func registra(ops: Array, nome := "") -> Dictionary:
	if ops.is_empty():
		return {}
	var lote := {"ops": ops, "nome": nome, "junta": "", "t": Time.get_ticks_msec()}
	_guarda(lote)
	mudou.emit(lote, 0)
	return lote


## Aplica um lote que veio de fora (outra cópia, pela rede) sem guardar no Desfazer daqui.
## sentido 1 = fazer, -1 = desfazer. Avisa pelo mesmo sinal "mudou". Tudo ou nada, como exec.
func externo(lote: Dictionary, sentido := 1) -> bool:
	if lote.get("ops", []).is_empty() or not _roda(lote, sentido):
		return false
	mudou.emit(lote, sentido)
	return true


func desfazer() -> Dictionary:
	if _feitos.is_empty():
		return {}
	var l: Dictionary = _feitos.pop_back()
	_roda(l, -1)
	_desfeitos.append(l)
	mudou.emit(l, -1)
	return l


func refazer() -> Dictionary:
	if _desfeitos.is_empty():
		return {}
	var l: Dictionary = _desfeitos.pop_back()
	_roda(l, 1)
	_feitos.append(l)
	mudou.emit(l, 1)
	return l


func pode_desfazer() -> bool:
	return not _feitos.is_empty()


func pode_refazer() -> bool:
	return not _desfeitos.is_empty()


func nome_desfazer() -> String:
	return "" if _feitos.is_empty() else String(_feitos[-1].nome)


func nome_refazer() -> String:
	return "" if _desfeitos.is_empty() else String(_desfeitos[-1].nome)


func passos() -> Vector2i:
	return Vector2i(_feitos.size(), _desfeitos.size())


func limpar() -> void:
	_feitos.clear()
	_desfeitos.clear()


# ---------------------------------------------------------------- interno
func _roda(lote: Dictionary, sentido: int) -> bool:
	var ops: Array = lote.ops
	var feitos := 0
	var ordem: Array = range(ops.size()) if sentido > 0 else range(ops.size() - 1, -1, -1)
	for i in ordem:
		if not Operacoes.aplicar(dados, ops[i], sentido):
			# volta o que já tinha aplicado deste lote
			var j: int = i - sentido
			for _k in feitos:
				Operacoes.aplicar(dados, ops[j], -sentido)
				j -= sentido
			return false
		feitos += 1
	return true


## junta que começa com isto: os lotes se somam num passo só enquanto a junta for a mesma, sem prazo e com
## alvos diferentes (pincelada no terreno: cada toque mexe em blocos diferentes). Quem pinta troca a junta
## a cada pincelada nova.
const ACUMULA := "acumula:"


func _guarda(lote: Dictionary) -> void:
	var u: Dictionary = _feitos[-1] if not _feitos.is_empty() else {}
	if String(lote.junta).begins_with(ACUMULA) and not u.is_empty() and u.junta == lote.junta:
		# pincelada: cada toque soma ao mesmo passo (o alvo que já estava fica com o "para" novo; o resto entra)
		var por_alvo := {}
		for i in u.ops.size():
			if u.ops[i].get("op") == "muda":
				por_alvo[str(u.ops[i].get("alvo"))] = i
		for o in lote.ops:
			var k := str(o.get("alvo"))
			if o.get("op") == "muda" and por_alvo.has(k) and (u.ops[por_alvo[k]].get("para", {}) as Dictionary).keys() == (o.get("para", {}) as Dictionary).keys():
				u.ops[por_alvo[k]]["para"] = o["para"]
			else:
				u.ops.append(o)
				if o.get("op") == "muda":
					por_alvo[k] = u.ops.size() - 1
		u.t = lote.t
	elif lote.junta != "" and not u.is_empty() and u.junta == lote.junta and lote.t - int(u.t) < janela_junta_ms and _mesmos_alvos(u.ops, lote.ops):
		for i in u.ops.size():
			u.ops[i]["para"] = lote.ops[i]["para"]
		u.t = lote.t
	else:
		_feitos.append(lote)
		if _feitos.size() > limite:
			_feitos.pop_front()
	_desfeitos.clear()


static func _mesmos_alvos(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if a[i].get("op") != "muda" or b[i].get("op") != "muda" or a[i].get("alvo") != b[i].get("alvo"):
			return false
		if a[i].get("para", {}).keys() != b[i].get("para", {}).keys():
			return false
	return true


## O que um lote mexeu, para cada módulo refazer só a sua parte.
## Devolve {secoes: [chaves da raiz], ids: [ids tocados], tudo: bool}.
static func alcance(lote: Dictionary) -> Dictionary:
	var secoes := {}
	var ids := {}
	var tudo := false
	for o in lote.get("ops", []):
		var cam: Array = o.get("alvo", o.get("lista", []))
		if cam.is_empty():
			# lista da raiz criada (receita antiga sem "espalhados"): só essa seção, não o mapa todo
			var chaves: Array = (o.get("para", {}) as Dictionary).keys() if o.get("op") == "muda" else []
			if chaves.is_empty() or chaves.any(func(k): return not k in Receita.LISTAS_RAIZ):
				tudo = true
				continue
			for k in chaves:
				secoes[String(k)] = true
			continue
		secoes[String(cam[0])] = true
		for i in range(1, cam.size()):
			ids[String(cam[i])] = true
		if o.has("item"):
			ids[String(o.item.get("id", ""))] = true
		if o.has("id"):
			ids[String(o.id)] = true
	return {"secoes": secoes.keys(), "ids": ids.keys(), "tudo": tudo}
