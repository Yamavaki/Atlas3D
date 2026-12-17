class_name EstadoMesa
extends RefCounted
## A partida em andamento (separada da receita): portas abertas e onde cada token está.
## Entrada: a receita (para começar) e os pedidos da mesa. Saída: o estado + sinal "mudou".
## Não decide se o movimento vale: quem confere o caminho é Caminho; aqui só se guarda.

signal mudou(o_que: String, id: String)

var portas := {}  ## id da abertura -> aberta (bool)
var tokens := {}  ## id -> {casa: Vector2i, tamanho: int, cota: float}


static func da_receita(dados: Dictionary) -> EstadoMesa:
	var e := EstadoMesa.new()
	e.sincronizar(dados)
	return e


## Acompanha a receita: porta ou token novo entra com o estado inicial; o que sumiu sai.
func sincronizar(dados: Dictionary) -> void:
	var vistas := {}
	for c in dados.get("construcoes", []):
		for a in c.get("andares", []):
			for ab in a.get("aberturas", []):
				if String(ab.get("tipo", "")) != "porta":
					continue
				var id := String(ab.get("id", ""))
				vistas[id] = true
				if not portas.has(id):
					portas[id] = String(ab.get("estado_inicial", "fechada")) == "aberta"
	for id in portas.keys():
		if not vistas.has(id):
			portas.erase(id)
	var vistos := {}
	for t in dados.get("tokens_iniciais", []):
		var id := String(t.get("id", ""))
		vistos[id] = true
		if not tokens.has(id):
			var c: Array = t.get("casa", [0, 0])
			tokens[id] = {"casa": Vector2i(int(c[0]), int(c[1])), "tamanho": int(t.get("tamanho", 1)), "cota": float(t.get("cota_m", 0))}
		else:
			tokens[id].tamanho = int(t.get("tamanho", 1))
	for id in tokens.keys():
		if not vistos.has(id):
			tokens.erase(id)


func porta_aberta(id: String) -> bool:
	return bool(portas.get(id, false))


func abrir_porta(id: String, aberta: bool) -> void:
	if portas.has(id) and portas[id] != aberta:
		portas[id] = aberta
		mudou.emit("porta", id)


func alternar_porta(id: String) -> void:
	abrir_porta(id, not porta_aberta(id))


func casa_do_token(id: String) -> Vector2i:
	return tokens[id].casa if tokens.has(id) else Vector2i.ZERO


## Põe o token na casa. caminho (opcional): as casas por onde ele passou, para a cena animar.
## cota: o andar onde ele chega (NAN = o mesmo); cotas: o andar de cada casa do caminho (escadas).
func por_token(id: String, casa: Vector2i, caminho: Array = [], cota := NAN, cotas: Array = []) -> void:
	if not tokens.has(id):
		return
	var tk: Dictionary = tokens[id]
	var nova_cota := float(tk.cota) if is_nan(cota) else cota
	if tk.casa == casa and is_equal_approx(float(tk.cota), nova_cota):
		return
	tk.casa = casa
	tk.cota = nova_cota
	tk["caminho"] = caminho
	tk["cotas"] = cotas
	mudou.emit("token", id)


## Qual token ocupa a casa (ou ""). Com cota, só os tokens daquele andar.
func token_na_casa(grade: Grade, casa: Vector2i, cota := NAN) -> String:
	for id in tokens:
		if not is_nan(cota) and absf(float(tokens[id].cota) - cota) > 0.5:
			continue
		if casa in grade.casas_ocupadas(tokens[id].casa, tokens[id].tamanho):
			return id
	return ""
