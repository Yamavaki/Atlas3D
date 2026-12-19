class_name Modulares
extends RefCounted
## Assets modulares (Etapa 8, A7): balcão, cerca. Cada peça na receita é um objeto comum (asset = o de entrada,
## ex.: "balcao_mod") numa casa da grade; o jeito dela (reta, ponta, canto, curva, T, cruz, sozinha) e o giro
## saem dos vizinhos do mesmo conjunto (4 lados, mesma altura), como as paredes. O mestre só pinta as casas.
## Catálogo: a entrada tem "modular": {pecas: {jeito: id da peça}, lado: m}; as peças ligam +X (giro 0) e,
## no canto e na curva, +X e +Z.
##
## Entrada: a receita (e a grade). Saída: id do objeto -> {asset (peça), giro (graus)}. Só dados.

## Ângulo (giro do Godot, graus) de cada lado da casa: Basis(UP, giro) * +X aponta para lá.
const LADOS := {Vector2i(1, 0): 0, Vector2i(0, -1): 90, Vector2i(-1, 0): 180, Vector2i(0, 1): 270}


static func de(e: Dictionary) -> Dictionary:
	var m = e.get("modular")
	return m if typeof(m) == TYPE_DICTIONARY else {}


static func e_modular(o: Dictionary) -> bool:
	return not de(Catalogo.padrao().de(Catalogo.asset_de(o))).is_empty()


## Quanto a peça (feita para lado m) estica em x e z para caber na casa da grade.
static func escala(e: Dictionary, g: Grade) -> float:
	return g.lado_m / maxf(0.01, float(de(e).get("lado", 1.0)))


## A peça e o giro de cada objeto modular da receita: {id: {asset, giro, jeito}}.
static func resolver(dados: Dictionary, g: Grade) -> Dictionary:
	var cat := Catalogo.padrao()
	var casas := {}  ## [conjunto, casa, nível] -> id
	var lista: Array = []
	for o in dados.get("objetos", []):
		var asset := Catalogo.asset_de(o)
		var m := de(cat.de(asset))
		if m.is_empty():
			continue
		var pos: Array = o.get("pos", [0, 0, 0])
		var casa := g.casa_de(Vector2(float(pos[0]), float(pos[2])))
		var nivel := roundi(float(pos[1]) * 10.0)
		casas[[asset, casa, nivel]] = String(o.get("id", ""))
		lista.append([o, asset, m, casa, nivel])
	var saida := {}
	for item in lista:
		var o: Dictionary = item[0]
		var lados: Array = []
		for d: Vector2i in LADOS:
			if casas.has([item[1], item[3] + d, item[4]]):
				lados.append(int(LADOS[d]))
		var r := jeito(lados, bool(o.get("curvo", false)))
		var pecas: Dictionary = item[2].get("pecas", {})
		var peca := String(pecas.get(r.jeito, pecas.get("reta", item[1])))
		if r.jeito == "curva" and not pecas.has("curva"):
			peca = String(pecas.get("canto", peca))
		saida[String(o.get("id", ""))] = {"asset": peca, "giro": float(r.giro), "jeito": r.jeito}
	return saida


## O jeito e o giro pelos lados ocupados (ângulos de LADOS). curvo: canto vira curva.
static func jeito(lados: Array, curvo := false) -> Dictionary:
	match lados.size():
		0:
			return {"jeito": "solo", "giro": 0}
		1:
			return {"jeito": "ponta", "giro": lados[0]}
		2:
			var a: int = lados[0]
			var b: int = lados[1]
			if absi(a - b) == 180:
				return {"jeito": "reta", "giro": mini(a, b) % 180}
			# a peça liga g e g - 90 (+X e +Z quando g = 0)
			var g := a if posmod(a - 90, 360) == b else b
			return {"jeito": "curva" if curvo else "canto", "giro": g}
		3:
			var falta := 0
			for x in [0, 90, 180, 270]:
				if not x in lados:
					falta = x
			return {"jeito": "t", "giro": posmod(falta - 90, 360)}
	return {"jeito": "cruz", "giro": 0}
